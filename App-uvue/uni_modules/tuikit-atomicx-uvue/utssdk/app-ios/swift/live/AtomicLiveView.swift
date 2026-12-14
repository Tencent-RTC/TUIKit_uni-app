import AtomicXCore
import DCloudUTSFoundation
import UIKit

/*
 * 与 atomicx-core 原生 `AtomicLiveView` / `AtomicLiveViewImpl` / `AtomicSeatLayout`（api/view、impl/view/live_view）保持一致的 uniapp 移植，
 * 同时与 Android 侧 `AtomicLiveView.kt` 一一对应：
 *
 *  - 经 AtomicPusher（PUSH_VIEW，engine id 恒为 ""）/ AtomicPlayer（PLAY_VIEW，engine id 为 liveID）模块
 *    通过 queryLayout 拉取布局、bindView / unbindAllView 绑定渲染 view，
 *    订阅 layoutChanged / seatInfoChanged / userVolumeChanged 事件刷新。
 *  - 不再依赖 LiveCoreView（CoreViewModule 那一套）：摄像头 / 远端流的绑定全部由 engine 的 ViewManager 完成。
 *  - 与原生的差异：未移植 AtomicLiveViewChangeAdapter（座位挂件），uniapp 侧用 vue 层叠加 UI。
 *
 * 类名使用 AtomicLiveRenderView，避免与 AtomicXCore 5.x 公开的 `AtomicLiveView` 同名产生歧义；渲染逻辑与其一一对应。
 */

private let atomicLiveViewTag = "UTS-AtomicLiveView: "
private let featuredHostTemplateID = 601
private let featuredHostRightMargin: CGFloat = 12
private let mixStreamSeatIndex = "-1"

enum AtomicLiveRenderType {
    case playView
    case pushView
}

// MARK: - Seat layout model（对应 AtomicSeatLayout.swift）

enum AtomicViewListMode: Int {
    case seatSingle = 0
    case seiMixed = 1
}

struct AtomicLayoutRegion {
    var x: CGFloat = 0
    var y: CGFloat = 0
    var w: CGFloat = 0
    var h: CGFloat = 0
    var zorder: Int = 0
}

struct AtomicLayoutCanvas {
    var w: CGFloat = 0
    var h: CGFloat = 0
    var templateID: Int = 0
}

struct AtomicLayoutSeat {
    var index: Int = 0
    var isLocked = false
    var isFeaturedHost = false
    var userID = ""
    var liveID = ""
    var region = AtomicLayoutRegion()

    var seatKey: String { "\(liveID)_\(index)" }
}

struct AtomicLayout {
    var mode: AtomicViewListMode = .seatSingle
    var canvas = AtomicLayoutCanvas()
    var seatList: [AtomicLayoutSeat] = []
}

enum AtomicLayoutDecoder {

    static func decodeLayout(_ json: [String: Any]) -> AtomicLayout? {
        guard let canvasJSON = json["canvas"] as? [String: Any],
              let seatListJSON = json["seatList"] as? [[String: Any]] else {
            return nil
        }
        var layout = AtomicLayout()
        layout.mode = AtomicViewListMode(rawValue: int(canvasJSON, "mode")) ?? .seiMixed
        layout.canvas = decodeCanvas(canvasJSON)
        layout.seatList = seatListJSON.map(decodeSeat)
        return layout
    }

    static func decodeSeat(_ json: [String: Any]) -> AtomicLayoutSeat {
        var seat = AtomicLayoutSeat()
        seat.index = int(json, "index")
        seat.isLocked = bool(json, "isLocked")
        seat.isFeaturedHost = bool(json, "isFeaturedHost")
        let userJSON = json["userInfo"] as? [String: Any] ?? [:]
        seat.userID = string(userJSON, "userID")
        seat.liveID = string(userJSON, "liveID")
        seat.region = decodeRegion(json["region"] as? [String: Any] ?? [:])
        return seat
    }

    private static func decodeCanvas(_ json: [String: Any]) -> AtomicLayoutCanvas {
        var canvas = AtomicLayoutCanvas()
        canvas.w = cgFloat(json, "w")
        canvas.h = cgFloat(json, "h")
        canvas.templateID = int(json, "templateID")
        return canvas
    }

    private static func decodeRegion(_ json: [String: Any]) -> AtomicLayoutRegion {
        return AtomicLayoutRegion(
            x: cgFloat(json, "x"),
            y: cgFloat(json, "y"),
            w: cgFloat(json, "w"),
            h: cgFloat(json, "h"),
            zorder: int(json, "zorder")
        )
    }

    private static func int(_ json: [String: Any], _ key: String) -> Int {
        return (json[key] as? NSNumber)?.intValue ?? 0
    }

    private static func cgFloat(_ json: [String: Any], _ key: String) -> CGFloat {
        return CGFloat((json[key] as? NSNumber)?.doubleValue ?? 0)
    }

    private static func bool(_ json: [String: Any], _ key: String) -> Bool {
        return (json[key] as? NSNumber)?.boolValue ?? false
    }

    private static func string(_ json: [String: Any], _ key: String) -> String {
        return json[key] as? String ?? ""
    }
}

// MARK: - Layout math（对应 TemplateCalculator.swift）

private struct AtomicTransform {
    let scale: CGFloat
    let compensateX: CGFloat
    let compensateY: CGFloat
}

private struct AtomicMultiplied {
    let width: CGFloat
    let height: CGFloat
}

private func atomicIsFullCanvas(_ region: AtomicLayoutRegion, _ canvas: AtomicLayoutCanvas) -> Bool {
    return region.x.isZero && region.y.isZero && region.w == canvas.w && region.h == canvas.h
}

/// 计算画布基于容器的比例
private func atomicCalculateCanvasMultiplied(
    container: CGSize,
    canvas: AtomicLayoutCanvas,
    seats: [AtomicLayoutSeat]
) -> AtomicMultiplied {
    let unit = AtomicMultiplied(width: 1, height: 1)
    guard seats.count > 1, container.width > 0, container.height > 0, canvas.w > 0, canvas.h > 0 else {
        return unit
    }
    if seats.contains(where: { atomicIsFullCanvas($0.region, canvas) }) {
        return unit
    }
    let canvasAspect = canvas.w / canvas.h
    let containerAspect = container.width / container.height
    if canvasAspect >= containerAspect {
        return AtomicMultiplied(width: 1, height: container.width / canvasAspect / container.height)
    }
    return AtomicMultiplied(width: container.height * canvasAspect / container.width, height: 1)
}

/// 计算视频的比例及偏移量
private func atomicCalculateVideoTransform(
    container: CGSize,
    canvas: AtomicLayoutCanvas,
    isOnSeat: Bool
) -> AtomicTransform {
    guard container.width > 0, container.height > 0, canvas.w > 0, canvas.h > 0 else {
        return AtomicTransform(scale: 1, compensateX: 0, compensateY: 0)
    }
    let needsCompensation = canvas.templateID == featuredHostTemplateID && !isOnSeat
    let canvasAspect = canvas.w / canvas.h
    let containerAspect = container.width / container.height
    if canvasAspect >= containerAspect {
        let realWidth = canvas.w * container.height / canvas.h
        let compensateX = needsCompensation ? (1 - containerAspect / canvasAspect) * (realWidth * 0.5) : 0
        return AtomicTransform(scale: realWidth / canvas.w, compensateX: compensateX, compensateY: 0)
    }
    let realHeight = canvas.h * container.width / canvas.w
    let compensateY = needsCompensation ? (1 - canvasAspect / containerAspect) * (realHeight * 0.5) : 0
    return AtomicTransform(scale: realHeight / canvas.h, compensateX: 0, compensateY: compensateY)
}

/// 混流层需要保留的座位区域；为 nil 表示整层保留（单人 / 有占满画布的座位）
private func atomicCalculateSeatedRects(
    container: CGSize,
    canvas: AtomicLayoutCanvas,
    seats: [AtomicLayoutSeat],
    isOnSeat: Bool
) -> [CGRect]? {
    guard seats.count > 1 else { return nil }
    if seats.contains(where: { atomicIsFullCanvas($0.region, canvas) }) {
        return nil
    }
    let transform = atomicCalculateVideoTransform(container: container, canvas: canvas, isOnSeat: isOnSeat)
    return seats
        .filter { !$0.userID.isEmpty }
        .map { seat in
            CGRect(
                x: seat.region.x * transform.scale - transform.compensateX,
                y: seat.region.y * transform.scale - transform.compensateY,
                width: seat.region.w * transform.scale,
                height: seat.region.h * transform.scale
            )
        }
}

/// 从 base 中挖去 holes 后剩余的矩形集合
private func atomicSubtract(_ base: CGRect, holes: [CGRect]) -> [CGRect] {
    return holes.reduce([base]) { rests, hole in
        rests.flatMap { rect -> [CGRect] in
            let overlap = rect.intersection(hole)
            guard !hole.isEmpty, !overlap.isEmpty else { return [rect] }
            return [
                CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: overlap.minY - rect.minY),
                CGRect(x: rect.minX, y: overlap.maxY, width: rect.width, height: rect.maxY - overlap.maxY),
                CGRect(x: rect.minX, y: overlap.minY, width: overlap.minX - rect.minX, height: overlap.height),
                CGRect(x: overlap.maxX, y: overlap.minY, width: rect.maxX - overlap.maxX, height: overlap.height),
            ].filter { !$0.isEmpty }
        }
    }
}

// MARK: - AtomicLiveView

/// 最小直播渲染容器：PLAY_VIEW 配合 AtomicPlayer，PUSH_VIEW 配合 AtomicPusher。
/// 具体逻辑在 [AtomicLiveViewImpl]，与原生 `AtomicLiveView` 一一对应。
public class AtomicLiveRenderView: UIView {

    private var impl: AtomicLiveViewImpl!

    public override init(frame: CGRect = .zero) {
        super.init(frame: frame)
        commonInit()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        commonInit()
    }

    private func commonInit() {
        backgroundColor = .clear
        impl = AtomicLiveViewImpl(host: self, renderType: .playView)
        impl?.attachStreamLayer()
    }

    deinit {
        impl?.teardown()
    }

    /// 供 UTS 组件调用：仅 "PUSH_VIEW" 切换为推流视图，其余为播放视图。
    public func updateViewType(_ viewType: Any) {
        guard let viewTypeStr = viewType as? String else { return }
        impl?.setViewType(viewTypeStr == "PUSH_VIEW" ? .pushView : .playView)
    }

    public func updatePlayEnabled(_ enabled: Any) {
        guard let enabledValue = enabled as? Bool else { return }
        impl?.setPlayEnabled(enabledValue)
    }

    /// 供 UTS 组件调用：liveID 变化时重置并重新订阅（等价于原生的 setLiveID）。
    public func updateRenderView(_ liveID: Any) {
        guard let liveIDStr = liveID as? String, !liveIDStr.isEmpty else {
            console.error(atomicLiveViewTag, "updateRenderView: invalid liveID:", liveID)
            return
        }
        impl?.setLiveID(liveIDStr)
    }

    public override func layoutSubviews() {
        super.layoutSubviews()
        impl?.relayout()
    }

    public override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil {
            impl?.onAttachedToWindow()
        } else {
            impl?.onDetachedFromWindow()
        }
    }
}

final class AtomicLiveViewImpl {

    private weak var host: AtomicLiveRenderView?
    private var renderType: AtomicLiveRenderType

    private var liveID = ""
    private var playingLiveID = ""
    private var playEnabled = true
    private var mode: AtomicViewListMode = .seatSingle
    private var canvas = AtomicLayoutCanvas()
    private var userVolumes: [String: Int] = [:]
    private var seatViews: [AtomicSeatView] = []
    private var subscriptionIDs: [String] = []

    private let canvasView = UIView()
    private let mixStreamView = TUIVideoView()
    private let mixMaskLayer = CAShapeLayer()

    private var moduleName: String {
        return renderType == .pushView ? "AtomicPusher" : "AtomicPlayer"
    }

    // AtomicPusher 是全局单例模块，engine id 恒为 ""；AtomicPlayer 以 liveID 为作用域
    private var engineID: String {
        return renderType == .pushView ? "" : liveID
    }

    private var hasEngineInstance: Bool {
        return renderType == .pushView || !liveID.isEmpty
    }

    init(host: AtomicLiveRenderView, renderType: AtomicLiveRenderType) {
        self.host = host
        self.renderType = renderType
    }

    func attachStreamLayer() {
        guard let host = host else { return }
        host.addSubview(canvasView)
        canvasView.addSubview(mixStreamView)
        canvasView.frame = host.bounds
    }

    // MARK: Public

    func setViewType(_ newType: AtomicLiveRenderType) {
        atomicRunOnMain { [self] in
            if newType == renderType { return }
            console.log(atomicLiveViewTag, "setViewType \(renderType) -> \(newType), liveID:\(liveID)")
            let wasSubscribed = !subscriptionIDs.isEmpty
            if wasSubscribed {
                unsubscribeEvents()
                unbindAll()
            }
            stopPlayIfNeeded()
            renderType = newType
            if wasSubscribed {
                subscribeEvents()
                startPlayIfNeeded()
                fetchLayout()
            }
        }
    }

    func setLiveID(_ newLiveID: String) {
        atomicRunOnMain { [self] in
            if newLiveID.isEmpty || newLiveID == liveID { return }
            console.log(atomicLiveViewTag, "setLiveID \(liveID) -> \(newLiveID), viewType:\(renderType)")
            if !liveID.isEmpty { reset() }
            liveID = newLiveID
            subscribeEvents()
            startPlayIfNeeded()
            fetchLayout()
        }
    }

    func onAttachedToWindow() {
        atomicRunOnMain { [self] in
            subscribeEvents()
            startPlayIfNeeded()
            fetchLayout()
        }
    }

    func setPlayEnabled(_ enabled: Bool) {
        atomicRunOnMain { [self] in
            if enabled == playEnabled { return }
            playEnabled = enabled
            if enabled {
                startPlayIfNeeded()
            } else {
                stopPlayIfNeeded()
            }
        }
    }

    func onDetachedFromWindow() {
        atomicRunOnMain { [self] in
            unsubscribeEvents()
            unbindAll()
            stopPlayIfNeeded()
        }
    }

    /// view 被释放时的兜底清理（未经历 window 变化时）。
    func teardown() {
        unsubscribeEvents()
        unbindAll()
        stopPlayIfNeeded()
    }

    // MARK: Play

    /// 观众端（PLAY_VIEW）拉流：对应原生 `AtomicPlayer.setView + startPlay("livekit://liveid=xxx")`。
    /// 渲染 view 绑定走 AtomicPlayer 模块的 ViewManager，若不 startPlay，其 stream player 为空闲，
    /// 即使进了房（AtomicPlayer.joinChannel）也没有画面和声音。
    /// 推流端（PUSH_VIEW）由 AtomicPusher 驱动，无需此步。
    private func startPlayIfNeeded() {
        guard renderType == .playView, playEnabled, !liveID.isEmpty, playingLiveID != liveID else { return }
        let targetLiveID = liveID
        playingLiveID = targetLiveID
        console.log(atomicLiveViewTag, "startPlay liveID:\(targetLiveID)")
        EngineBridge.invoke(
            api: "AtomicPlayer.startPlay",
            params: ["url": "livekit://liveid=\(targetLiveID)"],
            id: targetLiveID
        ) { [weak self] code, message, _ in
            console.log(atomicLiveViewTag, "startPlay result liveID:\(targetLiveID), code:\(code), message:\(message)")
            if code != 0, self?.playingLiveID == targetLiveID {
                // 失败（如无权限 / 参数错误）时允许下次 attach / setLiveID 重试
                self?.playingLiveID = ""
            }
        }
    }

    private func stopPlayIfNeeded() {
        guard !playingLiveID.isEmpty else { return }
        let targetLiveID = playingLiveID
        playingLiveID = ""
        console.log(atomicLiveViewTag, "stopPlay liveID:\(targetLiveID)")
        EngineBridge.invoke(api: "AtomicPlayer.stopPlay", params: [:], id: targetLiveID, completion: nil)
    }

    // MARK: Events

    private func subscribeEvents() {
        guard subscriptionIDs.isEmpty else { return }

        let onLayoutChanged = EngineBridge.subscribe(apiName("layoutChanged")) { [weak self] eventLiveID, _ in
            guard let self = self, self.isEventForThisView(eventLiveID) else { return }
            self.fetchLayout()
        }
        let onSeatChanged = EngineBridge.subscribe(apiName("seatInfoChanged")) { [weak self] eventLiveID, json in
            guard let self = self, self.isEventForThisView(eventLiveID) else { return }
            guard let payload = EngineBridge.parseJSON(json),
                  let seatJSON = payload["seat"] as? [String: Any] else {
                return
            }
            self.updateSeat(AtomicLayoutDecoder.decodeSeat(seatJSON))
        }
        let onVolumeChanged = EngineBridge.subscribe(apiName("userVolumeChanged")) { [weak self] eventLiveID, json in
            guard let self = self, self.isEventForThisView(eventLiveID) else { return }
            guard let payload = EngineBridge.parseJSON(json),
                  let volumeMap = payload["volumeMap"] as? [String: Any] else {
                return
            }
            self.handleVolumeChanged(volumeMap)
        }
        subscriptionIDs = [onLayoutChanged, onSeatChanged, onVolumeChanged]
    }

    private func unsubscribeEvents() {
        subscriptionIDs.forEach { EngineBridge.unsubscribe($0) }
        subscriptionIDs.removeAll()
    }

    /// PUSH_VIEW 对应全局单例 AtomicPusher：预览阶段事件 id 为 ""，开播后为 liveID，而 view 的 liveID 可能晚于 startPush 设置，
    /// 因此推流视图不按 liveID 过滤；PLAY_VIEW 以 liveID 为作用域，只处理本直播间的事件。
    private func isEventForThisView(_ eventLiveID: String) -> Bool {
        return renderType == .pushView || eventLiveID == liveID
    }

    private func handleVolumeChanged(_ volumeMap: [String: Any]) {
        var latestVolumes: [String: Int] = [:]
        for (userID, value) in volumeMap {
            guard let volume = (value as? NSNumber)?.intValue else { continue }
            latestVolumes[userID] = volume
        }
        userVolumes = latestVolumes
    }

    // MARK: Layout data

    private func fetchLayout() {
        guard hasEngineInstance else { return }
        let api = apiName("queryLayout")
        guard let result = EngineBridge.query(api: api, params: [:], id: engineID) else {
            console.warn(atomicLiveViewTag, "fetchLayout: queryLayout returned empty, api:\(api), engineID:\(engineID)")
            return
        }
        guard let json = EngineBridge.parseJSON(result),
              let layout = AtomicLayoutDecoder.decodeLayout(json) else {
            console.warn(atomicLiveViewTag, "fetchLayout: queryLayout result invalid: \(result)")
            return
        }
        applyLayout(layout)
    }

    private func applyLayout(_ layout: AtomicLayout) {
        console.log(
            atomicLiveViewTag,
            "applyLayout mode:\(layout.mode) canvas:\(layout.canvas.w)x\(layout.canvas.h) "
                + "seatCount:\(layout.seatList.count) engineID:\(engineID)")
        mode = layout.mode
        canvas = layout.canvas
        rebuildSeatViews(layout.seatList)
        relayout()
        rebindVideoViews()
    }

    private func updateSeat(_ seat: AtomicLayoutSeat) {
        guard let seatView = seatViews.first(where: { $0.seat.seatKey == seat.seatKey }) else { return }
        seatView.seat = seat
        relayout()
    }

    private func rebuildSeatViews(_ seatList: [AtomicLayoutSeat]) {
        clearSeatViews()
        for seat in seatList {
            let seatView = AtomicSeatView(seat: seat)
            canvasView.addSubview(seatView)
            seatViews.append(seatView)
        }
    }

    private func clearSeatViews() {
        seatViews.forEach { $0.removeFromSuperview() }
        seatViews.removeAll()
    }

    // MARK: Layout

    func relayout() {
        layoutCanvas()
        layoutSeatViews()
        layoutMixStreamView()
        layoutSeatHoles()
    }

    private func currentSeats() -> [AtomicLayoutSeat] {
        return seatViews.map { $0.seat }
    }

    private func layoutCanvas() {
        guard let host = host else { return }
        let bounds = host.bounds
        guard canvas.w > 0, canvas.h > 0, bounds.width > 0, bounds.height > 0 else {
            canvasView.frame = bounds
            return
        }
        let multiplied = atomicCalculateCanvasMultiplied(container: bounds.size, canvas: canvas, seats: currentSeats())
        let canvasWidth = bounds.width * multiplied.width
        let canvasHeight = bounds.height * multiplied.height
        canvasView.frame = CGRect(x: (bounds.width - canvasWidth) / 2, y: 0, width: canvasWidth, height: canvasHeight)
    }

    private func layoutSeatViews() {
        guard seatViews.count > 1, canvas.w > 0, canvas.h > 0 else {
            seatViews.forEach { $0.frame = canvasView.bounds }
            return
        }
        let onSeat = isOnSeat()
        let transform = atomicCalculateVideoTransform(container: canvasView.bounds.size, canvas: canvas, isOnSeat: onSeat)
        for seatView in seatViewsFromBottomToTop() {
            seatView.frame = seatFrame(for: seatView.seat.region, transform: transform, isOnSeat: onSeat)
            canvasView.bringSubviewToFront(seatView)
        }
    }

    private func layoutMixStreamView() {
        mixStreamView.frame = canvasView.bounds
        canvasView.sendSubviewToBack(mixStreamView)
        guard mode == .seiMixed,
              let keepRects = atomicCalculateSeatedRects(
                  container: canvasView.bounds.size, canvas: canvas, seats: currentSeats(), isOnSeat: isOnSeat()),
              !keepRects.isEmpty else {
            mixStreamView.layer.mask = nil
            return
        }
        let keepPath = UIBezierPath()
        for keepRect in keepRects {
            keepPath.append(UIBezierPath(rect: keepRect))
        }
        mixMaskLayer.frame = mixStreamView.bounds
        mixMaskLayer.path = keepPath.cgPath
        mixMaskLayer.fillRule = .nonZero
        mixStreamView.layer.mask = mixMaskLayer
    }

    private func layoutSeatHoles() {
        let cutOut = mode == .seiMixed && seatViews.count > 1 && canvas.w > 0 && canvas.h > 0
        for seatView in seatViews {
            var holes: [CGRect] = []
            if cutOut {
                holes = seatViews
                    .filter { !$0.seat.userID.isEmpty && isAbove($0.seat.region, seatView.seat.region) }
                    .map { $0.frame.offsetBy(dx: -seatView.frame.minX, dy: -seatView.frame.minY) }
            }
            seatView.setHoles(holes)
        }
    }

    private func seatViewsFromBottomToTop() -> [AtomicSeatView] {
        return seatViews.sorted { lhs, rhs in
            let lhsFull = isFullCanvas(lhs.seat.region)
            let rhsFull = isFullCanvas(rhs.seat.region)
            if lhsFull != rhsFull { return lhsFull }
            return lhs.seat.region.zorder < rhs.seat.region.zorder
        }
    }

    private func isAbove(_ region: AtomicLayoutRegion, _ other: AtomicLayoutRegion) -> Bool {
        if isFullCanvas(region) != isFullCanvas(other) { return isFullCanvas(other) }
        return region.zorder > other.zorder
    }

    private func isFullCanvas(_ region: AtomicLayoutRegion) -> Bool {
        return atomicIsFullCanvas(region, canvas)
    }

    private func seatFrame(for region: AtomicLayoutRegion, transform: AtomicTransform, isOnSeat: Bool) -> CGRect {
        if isFullCanvas(region) {
            return canvasView.bounds
        }
        let width = region.w * transform.scale
        let height = region.h * transform.scale
        let x: CGFloat
        if canvas.templateID == featuredHostTemplateID && isOnSeat {
            x = canvasView.bounds.width - width - featuredHostRightMargin
        } else {
            x = region.x * transform.scale - transform.compensateX
        }
        let y = region.y * transform.scale - transform.compensateY
        return CGRect(x: x, y: y, width: width, height: height)
    }

    private func isOnSeat() -> Bool {
        let userID = LoginStore.shared.state.value.loginUserInfo?.userID ?? ""
        guard !userID.isEmpty else { return false }
        return seatViews.contains { $0.seat.userID == userID }
    }

    // MARK: Bind

    private func rebindVideoViews() {
        unbindAll()
        switch mode {
        case .seiMixed:
            bind(seatIndex: mixStreamSeatIndex, view: mixStreamView)
        case .seatSingle:
            for seatView in seatViews {
                bind(seatIndex: seatView.seat.seatKey, view: seatView.videoView)
            }
        }
    }

    private func bind(seatIndex: String, view: UIView) {
        guard hasEngineInstance else { return }
        let viewPointer = EngineBridge.nativeViewToPointer(view)
        console.log(atomicLiveViewTag, "bindView seatIndex:\(seatIndex), ptr:\(viewPointer), engineID:\(engineID)")
        EngineBridge.invoke(
            api: apiName("bindView"),
            params: ["seatIndex": seatIndex, "view": viewPointer],
            id: engineID,
            completion: nil
        )
    }

    private func unbindAll() {
        guard hasEngineInstance else { return }
        EngineBridge.invoke(api: apiName("unbindAllView"), params: [:], id: engineID, completion: nil)
    }

    private func reset() {
        unsubscribeEvents()
        unbindAll()
        stopPlayIfNeeded()
        clearSeatViews()
        canvas = AtomicLayoutCanvas()
        userVolumes = [:]
        mode = .seiMixed
    }

    private func apiName(_ method: String) -> String {
        return "\(moduleName).\(method)"
    }
}

// MARK: - 麦位视图（对应 AtomicSeatView）

final class AtomicSeatView: UIView {

    var seat: AtomicLayoutSeat

    let videoView = TUIVideoView()

    private var visibleRects: [CGRect]?
    private let visibleMaskLayer = CAShapeLayer()

    init(seat: AtomicLayoutSeat) {
        self.seat = seat
        super.init(frame: .zero)
        clipsToBounds = true
        videoView.frame = bounds
        videoView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        addSubview(videoView)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func setHoles(_ holes: [CGRect]) {
        var rects: [CGRect]? = holes.isEmpty ? nil : atomicSubtract(bounds, holes: holes)
        if let current = rects, current == [bounds] {
            rects = nil
        }
        if rects == visibleRects { return }
        visibleRects = rects
        guard let rects = rects else {
            layer.mask = nil
            return
        }
        let path = UIBezierPath()
        rects.forEach { path.append(UIBezierPath(rect: $0)) }
        visibleMaskLayer.frame = bounds
        visibleMaskLayer.path = path.cgPath
        layer.mask = visibleMaskLayer
    }

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        guard super.point(inside: point, with: event) else { return false }
        guard let visibleRects = visibleRects else { return true }
        return visibleRects.contains { $0.contains(point) }
    }
}
