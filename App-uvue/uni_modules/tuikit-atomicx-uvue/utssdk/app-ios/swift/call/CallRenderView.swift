import DCloudUTSFoundation
import UIKit

/// uniapp 侧自建的通话渲染核心视图（对齐 Android `CallRenderView` + 原生 `CallCoreViewImpl`）。
///
/// 不再内嵌 `AtomicXCore.CallCoreView`，而是自行构建 Float / Grid / Pip 三套渲染容器，订阅
/// `CallStateStore`（基于 `EngineBridge` 的引擎事件）做自动模板切换，并把 uniapp 组件传入的配置
/// （布局模板 / 等待动画 / 音量图标 / 网络图标 / 参与者头像）下发到当前布局。
/// 入参兼容 JSON string（uniapp 侧 `JSON.stringify` 后传入）与原生 `[String: String]`。
public class CallRenderView: UIView {

    private let logger = CallViewLogger.getLogger("CallRenderView")
    private let store = CallStateStore.shared

    private var callFloatView: CallFloatView?
    private var callGridView: CallGridView?
    private var callPipView: CallPipView?
    private var currentLayoutMode: CallLayoutMode?
    private var requestedTemplate: CallLayoutMode?
    private var isViewInitialized = false

    private var templateToken: UUID?
    private var templateObservedCallId = ""
    private var templateWasOneToOne: Bool?

    private var viewTapHandler: (() -> Void)?
    private var captionTopHandler: ((CGFloat) -> Void)?

    private var avatarsPath: [String: String] = [:]
    private var waitingAnimationPath = ""
    private var waitingText = ""
    private var volumeLevelIconPath: [CallMicVolumeLevel: String] = [:]
    private var networkQualityIconPath: [CallNetQuality: String] = [:]
    private static let activeViews = NSHashTable<AnyObject>.weakObjects()

    // MARK: - Init

    public override init(frame: CGRect = .zero) {
        super.init(frame: frame)
        backgroundColor = .clear
        store.ensureStarted()
        Self.activeViews.add(self)
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        backgroundColor = .clear
        store.ensureStarted()
        Self.activeViews.add(self)
    }

    deinit {
        Self.activeViews.remove(self)
    }

    // MARK: - Lifecycle

    public override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil {
            logger.info("didMoveToWindow - attached")
            if !isViewInitialized {
                initView()
                isViewInitialized = true
            }
            subscribeTemplateSwitch()
        } else {
            logger.info("didMoveToWindow - detached")
            store.activeCall.remove(templateToken)
            templateToken = nil
        }
    }

    public override func layoutSubviews() {
        super.layoutSubviews()
        callFloatView?.frame = bounds
        callGridView?.frame = bounds
        callPipView?.frame = bounds
    }

    // MARK: - Public setters（uniapp 组件调用）

    public func setLayoutTemplate(_ layoutTemplate: Any) {
        guard let template = parseLayoutTemplate(layoutTemplate) else {
            logger.error("setLayoutTemplate: invalid value")
            return
        }
        logger.info("setLayoutTemplate: \(template)")
        requestedTemplate = template
        if isViewInitialized {
            setLayoutTemplateInternal(template)
        } else if template == .pip {
            initView()
            isViewInitialized = true
        } else {
            currentLayoutMode = template
        }
    }

    public func setWaitingAnimation(_ animationPath: Any) {
        guard let path = animationPath as? String else { return }
        waitingAnimationPath = path
        callGridView?.setWaitingAnimation(path)
    }

    public func setWaitingText(_ text: Any) {
        guard let value = text as? String else { return }
        waitingText = value
        callPipView?.setWaitingText(value)
    }

    public func setVolumeLevelIcons(_ icons: Any) {
        let map = parseVolumeLevelIcons(icons)
        volumeLevelIconPath = map
        callPipView?.setVolumeLevelIcons(map)
        callGridView?.setVolumeLevelIcons(map)
    }

    public func setNetworkQualityIcons(_ icons: Any) {
        let map = parseNetworkQualityIcons(icons)
        networkQualityIconPath = map
        callPipView?.setNetworkQualityIcons(map)
        callGridView?.setNetworkQualityIcons(map)
    }

    public func setParticipantAvatars(_ avatars: Any) {
        let map = parseStringMap(avatars)
        avatarsPath = map
        callFloatView?.setParticipantsAvatar(map)
        callGridView?.setParticipantsAvatar(map)
        callPipView?.setParticipantsAvatar(map)
    }

    static func markAllParticipantViewsReparenting() {
        for object in activeViews.allObjects {
            (object as? CallRenderView)?.markParticipantViewsReparenting()
        }
    }

    func markParticipantViewsReparenting() {
        callFloatView?.markParticipantViewsReparenting()
        callGridView?.markParticipantViewsReparenting()
        callPipView?.markParticipantViewsReparenting()
    }

    /// 注册渲染区点击回调（方案 C）：由 callcoreview.vue 注入，用于把 Grid 空隙 / Float 大窗点击
    /// 转成 viewtap 事件上抛，驱动 uniapp 宿主切换控制栏显隐。
    public func setViewTapListener(_ listener: @escaping () -> Void) {
        viewTapHandler = listener
    }

    /// 注册字幕区上沿回调：Grid 几何变化（大小窗切换 / 人数变化）时上抛逻辑点坐标，
    /// 由 callcoreview.vue 转成 captiontopchange 事件，宿主据此让字幕区高度跟随画面下沿。
    public func setCaptionTopListener(_ listener: @escaping (NSNumber) -> Void) {
        captionTopHandler = { top in listener(NSNumber(value: Double(top))) }
        callGridView?.onCaptionTopChanged = { [weak self] top in self?.captionTopHandler?(top) }
    }

    /// nvue 的 JS 层控制面板盖在本原生 view 之上，weex 不支持触摸穿透到 z-order 下方的原生兄弟 view，
    /// 导致点击「被面板压住的画面」无法到达原生做格子聚焦/大小窗切换。宿主在面板空隙点击时把坐标
    /// （pageX/pageY，逻辑点）转发到这里，按坐标 hitTest 当前渲染子 view 并复用其点击逻辑：
    /// 命中格子→聚焦/大小窗切换，命中空隙→onViewTap（上抛切控制栏），等价于直接点在原生画面上。
    public func dispatchTapAt(_ x: Any, _ y: Any) {
        guard let px = (x as? NSNumber)?.doubleValue,
              let py = (y as? NSNumber)?.doubleValue else { return }
        // pageX/pageY 相对页面(全屏通话页≈window)，转成相对本 view 的坐标
        let local = convert(CGPoint(x: px, y: py), from: nil)
        guard bounds.contains(local) else {
            logger.warn("dispatchTapAt out of bounds: \(local)")
            return
        }
        if let grid = callGridView {
            grid.dispatchTap(at: convert(local, to: grid))
        } else if let float = callFloatView {
            float.dispatchTap(at: convert(local, to: float))
        }
    }

    // MARK: - Core logic（对齐 CallCoreViewImpl）

    private func initView() {
        let activeCall = store.activeCall.value
        logger.info("initView inviterId=\(activeCall.inviterId), inviteeIds=\(activeCall.inviteeIds), mediaType=\(activeCall.mediaType)")

        removeAllRenderViews()

        if requestedTemplate == .pip {
            let pip = CallPipView()
            pip.setParticipantsAvatar(avatarsPath)
            pip.setWaitingText(waitingText)
            pip.setVolumeLevelIcons(volumeLevelIconPath)
            pip.setNetworkQualityIcons(networkQualityIconPath)
            attach(pip)
            callPipView = pip
            currentLayoutMode = .pip
            return
        }

        if !activeCall.chatGroupId.isEmpty || activeCall.inviteeIds.count > 1 {
            let grid = CallGridView()
            grid.setWaitingAnimation(waitingAnimationPath)
            grid.setParticipantsAvatar(avatarsPath)
            grid.setVolumeLevelIcons(volumeLevelIconPath)
            grid.setNetworkQualityIcons(networkQualityIconPath)
            grid.onViewTap = { [weak self] in self?.viewTapHandler?() }
            grid.onCaptionTopChanged = { [weak self] top in self?.captionTopHandler?(top) }
            attach(grid)
            callGridView = grid
            currentLayoutMode = .grid
        } else {
            let float = CallFloatView()
            float.setParticipantsAvatar(avatarsPath)
            float.onViewTap = { [weak self] in self?.viewTapHandler?() }
            attach(float)
            callFloatView = float
            currentLayoutMode = .float
        }
    }

    private func subscribeTemplateSwitch() {
        store.activeCall.remove(templateToken)
        templateToken = store.activeCall.observe { [weak self] call in
            guard let self = self else { return }
            if call.callId.isEmpty {
                CallFloatView.viewReversed = false
                self.templateObservedCallId = ""
                self.templateWasOneToOne = nil
                return
            }
            if self.templateObservedCallId != call.callId {
                self.templateObservedCallId = call.callId
                self.templateWasOneToOne = nil
            }
            let isOneToOne = call.chatGroupId.isEmpty && call.inviteeIds.count <= 1
            let previous = self.templateWasOneToOne
            self.templateWasOneToOne = isOneToOne
            if previous == nil {
                if isOneToOne && self.currentLayoutMode == .grid {
                    self.setLayoutTemplateInternal(.float)
                } else if !isOneToOne && self.currentLayoutMode == .float
                    && self.store.selfInfo.value.status == .accept {
                    self.setLayoutTemplateInternal(.grid)
                }
                return
            }
            if previous != isOneToOne {
                if self.currentLayoutMode == .pip { return }
                if isOneToOne && self.currentLayoutMode == .grid { return }
                self.setLayoutTemplateInternal(isOneToOne ? .float : .grid)
            }
        }
    }

    private func setLayoutTemplateInternal(_ template: CallLayoutMode) {
        logger.info("setLayoutTemplateInternal layout=\(template)")
        let activeCall = store.activeCall.value
        let isMultiCall = !activeCall.chatGroupId.isEmpty || activeCall.inviteeIds.count > 1
        let isRinging = store.selfInfo.value.status == .waiting
        if template == .float && isMultiCall && !isRinging {
            logger.error("setLayoutTemplate fail. The Float layout type only supports a single invited participant.")
            return
        }
        if currentLayoutMode == template {
            logger.warn("setLayoutTemplate ignored, layout=\(template) already attached")
            return
        }

        removeAllRenderViews()
        switch template {
        case .float:
            let float = CallFloatView()
            float.setParticipantsAvatar(avatarsPath)
            float.onViewTap = { [weak self] in self?.viewTapHandler?() }
            attach(float)
            callFloatView = float
            currentLayoutMode = .float
        case .grid:
            let grid = CallGridView()
            grid.setWaitingAnimation(waitingAnimationPath)
            grid.setParticipantsAvatar(avatarsPath)
            grid.setVolumeLevelIcons(volumeLevelIconPath)
            grid.setNetworkQualityIcons(networkQualityIconPath)
            grid.onViewTap = { [weak self] in self?.viewTapHandler?() }
            grid.onCaptionTopChanged = { [weak self] top in self?.captionTopHandler?(top) }
            attach(grid)
            callGridView = grid
            currentLayoutMode = .grid
        case .pip:
            let pip = CallPipView()
            pip.setParticipantsAvatar(avatarsPath)
            pip.setWaitingText(waitingText)
            pip.setVolumeLevelIcons(volumeLevelIconPath)
            pip.setNetworkQualityIcons(networkQualityIconPath)
            attach(pip)
            callPipView = pip
            currentLayoutMode = .pip
        }
    }

    private func attach(_ view: UIView) {
        view.frame = bounds
        view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        addSubview(view)
    }

    private func removeAllRenderViews() {
        // 模板切换 / 整层重建时保持远端订阅：旧格子不发 stop，新格子由绑定表走 updateRemoteView 接管渲染，
        // 避免全员 stop → start 等首个关键帧的黑帧。
        markParticipantViewsReparenting()
        subviews.forEach { $0.removeFromSuperview() }
        callFloatView = nil
        callGridView = nil
        callPipView = nil
    }

    // MARK: - Param parsing

    private func parseLayoutTemplate(_ value: Any) -> CallLayoutMode? {
        guard let str = value as? String else { return nil }
        switch str {
        case "Float", "float": return .float
        case "Grid", "grid": return .grid
        case "Pip", "pip": return .pip
        default: return .grid
        }
    }

    private func parseStringMap(_ value: Any) -> [String: String] {
        if let map = value as? [String: String] {
            return map
        }
        guard let str = value as? String, !str.isEmpty,
              let data = str.data(using: .utf8),
              let raw = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            return [:]
        }
        var result: [String: String] = [:]
        for (key, item) in raw {
            if let stringValue = item as? String {
                result[key] = stringValue
            }
        }
        return result
    }

    private func parseVolumeLevelIcons(_ value: Any) -> [CallMicVolumeLevel: String] {
        var result: [CallMicVolumeLevel: String] = [:]
        for (key, path) in parseStringMap(value) {
            switch key {
            case "Mute", "mute": result[.mute] = path
            case "Low", "low": result[.low] = path
            case "Medium", "medium": result[.medium] = path
            case "High", "high": result[.high] = path
            case "Peak", "peak": result[.peak] = path
            default: break
            }
        }
        return result
    }

    private func parseNetworkQualityIcons(_ value: Any) -> [CallNetQuality: String] {
        var result: [CallNetQuality: String] = [:]
        for (key, path) in parseStringMap(value) {
            switch key {
            case "UNKNOWN", "unknown": result[.unknown] = path
            case "EXCELLENT", "excellent": result[.excellent] = path
            case "GOOD", "good": result[.good] = path
            case "POOR", "poor": result[.poor] = path
            case "BAD", "bad": result[.bad] = path
            case "VERY_BAD", "veryBad", "very_bad": result[.veryBad] = path
            case "DOWN", "down": result[.down] = path
            default: break
            }
        }
        return result
    }
}
