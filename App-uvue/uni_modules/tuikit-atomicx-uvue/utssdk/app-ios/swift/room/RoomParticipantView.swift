import AtomicXCore
import Combine
import DCloudUTSFoundation
import UIKit

private let roomParticipantViewTag = "UTS-RoomParticipantView: "

/// 屏幕共享画面单击回调，与 Android 的 `RoomParticipantTapListener` 同名同义：
/// UTS 组件实现它，在回调里持有组件实例并 `$emit`。
public protocol RoomParticipantTapListener: AnyObject {
    func onTap()
}

/// 单个参会者的视频渲染 view，与 Android 的 `RoomParticipantView` 一一对应：
/// 同样的两层结构（外壳负责圆角裁剪，内层 [RoomParticipantSurface] 负责绑定与手势）、
/// 同样的 `RoomModule.bindView / unbindView / updateViewSize` 参数、同样的屏幕共享单击 / 双指缩放（1~5 倍）。
///
/// 不再包 AtomicXCore 的 `RoomParticipantView`：它内部只认 `RoomStore.state.currentRoom`，
/// uniapp 由 JS 直接驱动进房，该状态可能为空而永远不绑定；并且它的尺寸靠自己的 layoutSubviews，
/// 嵌在 nvue 里首次绑定时 bounds 为 0。这里直接用 JS 传入的 roomID 下发引擎，并等有尺寸后再绑定。
public class RoomParticipantView: UIView {

    private let surface = RoomParticipantSurface()

    override init(frame: CGRect = .zero) {
        super.init(frame: frame)
        commonInit()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        commonInit()
    }

    private func commonInit() {
        backgroundColor = .clear
        // nvue 的 CSS 不会裁剪原生 view，圆角只能在原生侧做
        clipsToBounds = true
        addSubview(surface)
        RoomViewReleaser.register(surface)
    }

    public override func layoutSubviews() {
        super.layoutSubviews()
        // 内层放大时带 transform，此时直接设 frame 行为未定义，用 bounds + center
        surface.bounds = CGRect(origin: .zero, size: bounds.size)
        surface.center = CGPoint(x: bounds.midX, y: bounds.midY)
    }

    public override func didMoveToSuperview() {
        super.didMoveToSuperview()
        surface.updateGestureRecognizers()
    }

    public func setRoomID(_ value: Any) { surface.setRoomID(value as? String ?? "") }

    public func setUserID(_ value: Any) { surface.setUserID(value as? String ?? "") }

    /// 0 = CAMERA，1 = SCREEN
    public func setStreamType(_ value: Any) { surface.setStreamType((value as? NSNumber)?.intValue ?? 0) }

    /// 0 = FILL，1 = FIT
    public func setFillMode(_ value: Any) { surface.setFillMode((value as? NSNumber)?.intValue ?? 0) }

    /// false 时停止渲染（如分页时屏幕外的 item），省资源。
    /// nvue 传来的可能是 Bool / NSNumber / 字符串，逐一兼容，解析不了按 false。
    public func setActive(_ value: Any) {
        let isActive: Bool
        switch value {
        case let flag as Bool: isActive = flag
        case let number as NSNumber: isActive = number.boolValue
        case let text as String: isActive = text == "true" || text == "1"
        default: isActive = false
        }
        surface.setActive(isActive)
    }

    /// 圆角（pt）
    public func setCornerRadius(_ value: Any) {
        layer.cornerRadius = CGFloat((value as? NSNumber)?.doubleValue ?? 0)
    }

    /// 屏幕共享画面被单击时回调；UTS 组件把它转成 `onTap` 事件抛给 nvue。
    public func setOnTapListener(_ listener: RoomParticipantTapListener?) {
        surface.tapListener = listener
    }
}

private let engineStreamCamera = 0
private let engineStreamScreen = 2
private let scaleMax: CGFloat = 5.0
private let scaleMin: CGFloat = 1.0

private final class RoomParticipantSurface: UIView, UIGestureRecognizerDelegate {

    private struct ViewBinding: Equatable {
        let roomID: String
        let userID: String
        let streamType: Int
        let fillMode: Int
    }

    weak var tapListener: RoomParticipantTapListener?

    private let videoView = TUIVideoView()

    private var roomID = ""
    private var userID = ""
    private var streamType = 0
    private var fillMode = 0
    private var isActive = false

    private var binding: ViewBinding?
    private var reportedSize: CGSize = .zero
    private var currentRoomCancellable: AnyCancellable?

    private var tapGesture: UITapGestureRecognizer?
    private var pinchGesture: UIPinchGestureRecognizer?
    private var panGesture: UIPanGestureRecognizer?
    private var scaleAtPinchBegin: CGFloat = 1.0

    override init(frame: CGRect) {
        super.init(frame: frame)
        addSubview(videoView)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        [tapGesture, pinchGesture, panGesture].compactMap { $0 }.forEach { $0.view?.removeGestureRecognizer($0) }
        // 视图被销毁时 window 已为 nil，走不到 didMoveToWindow，这里兜底解绑
        releaseBinding()
    }

    // MARK: - setters（与 Android 的 RoomParticipantSurface 一致）

    func setRoomID(_ value: String) { roomID = value; updateBinding() }
    func setUserID(_ value: String) { userID = value; updateBinding() }
    func setFillMode(_ value: Int) { fillMode = value; updateBinding() }
    func setActive(_ value: Bool) { isActive = value; updateBinding() }

    func setStreamType(_ value: Int) {
        streamType = value
        updateGestureRecognizers()
        updateBinding()
    }

    // MARK: - 生命周期

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil {
            // 对应 Android onAttachedToWindow 里订阅 currentRoom：roomID 由 JS 给时不依赖它，兜底用
            currentRoomCancellable = RoomStore.shared.state
                .subscribe(StatePublisherSelector(keyPath: \RoomState.currentRoom?.roomID))
                .sink { [weak self] _ in self?.updateBinding() }
        } else {
            currentRoomCancellable = nil
        }
        updateBinding()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        videoView.frame = bounds
        // 绑定要求有尺寸：bounds 之前为 0 时被拦下，布局完成后在这里补绑；已绑定则只补尺寸
        updateBinding()
        reportSizeIfNeeded()
    }

    // MARK: - 绑定

    fileprivate func updateBinding() {
        let target = makeTargetBinding()
        if target == binding { return }
        // 同一个 view 换绑到另一个用户 / 流类型前，先解绑旧的
        releaseBinding()
        if let target = target { bind(target) }
    }

    private func makeTargetBinding() -> ViewBinding? {
        let targetRoomID = roomID.isEmpty ? (RoomStore.shared.state.value.currentRoom?.roomID ?? "") : roomID
        // 比 Android 多一个 bounds 判断：iOS 的 nvue 原生 view 首次创建 frame 为 .zero，
        // 此时 bindView 会带 0 尺寸，引擎可能不出画面，等 layoutSubviews 有尺寸后再绑
        guard !userID.isEmpty, isActive, window != nil, bounds.width > 0, bounds.height > 0 else { return nil }
        guard !targetRoomID.isEmpty, !RoomViewReleaser.isLeaving(targetRoomID) else { return nil }
        return ViewBinding(roomID: targetRoomID, userID: userID, streamType: streamType, fillMode: fillMode)
    }

    private func releaseBinding() {
        guard let current = binding else { return }
        binding = nil
        // 房间已退出 / 正在退出时不再下发 unbindView，否则引擎会把已销毁的房间模块重新创建出来
        guard !RoomViewReleaser.isLeaving(current.roomID) else { return }
        EngineBridge.invoke(
            api: "RoomModule.unbindView",
            params: ["view": EngineBridge.nativeViewToPointer(videoView)],
            id: current.roomID,
            completion: nil
        )
    }

    private func bind(_ target: ViewBinding) {
        binding = target
        reportedSize = bounds.size
        let pointer = EngineBridge.nativeViewToPointer(videoView)
        console.log(roomParticipantViewTag, "bindView user=\(target.userID) room=\(target.roomID) ptr=\(pointer) "
            + "size=\(Int(bounds.width))x\(Int(bounds.height))")
        EngineBridge.invoke(
            api: "RoomModule.bindView",
            params: [
                "userId": target.userID,
                "streamType": target.streamType == 1 ? engineStreamScreen : engineStreamCamera,
                "fillMode": target.fillMode,
                "view": pointer,
                "viewWidth": Int(bounds.width),
                "viewHeight": Int(bounds.height),
            ],
            id: target.roomID,
            completion: { code, message, _ in
                console.log(roomParticipantViewTag, "bindView result code=\(code) message=\(message)")
            }
        )
    }

    private func reportSizeIfNeeded() {
        guard let current = binding, bounds.size != reportedSize else { return }
        reportedSize = bounds.size
        EngineBridge.invoke(
            api: "RoomModule.updateViewSize",
            params: [
                "view": EngineBridge.nativeViewToPointer(videoView),
                "viewWidth": Int(bounds.width),
                "viewHeight": Int(bounds.height),
            ],
            id: current.roomID,
            completion: nil
        )
    }

    // MARK: - 手势（仅屏幕共享流；摄像头流不拦截触摸，交给上层翻页 / 点击舞台）

    /// 手势挂在父级格子（RoomParticipantView 的 superview）上而不是自己身上：
    /// nvue 的叠层 view（昵称 / 说话边框等）与本 view 同级且盖在上面，iOS 命中测试会把触摸给到叠层，
    /// 挂在自己身上的手势收不到（Android 的非点击 view 不拦截触摸，所以不受影响）。
    fileprivate func updateGestureRecognizers() {
        [tapGesture, pinchGesture, panGesture].compactMap { $0 }.forEach { $0.view?.removeGestureRecognizer($0) }
        tapGesture = nil
        pinchGesture = nil
        panGesture = nil
        resetZoom()
        // 摄像头流不处理触摸，避免吞掉上层的点击 / 翻页
        isUserInteractionEnabled = streamType == 1
        guard streamType == 1, let host = superview?.superview else { return }

        let tap = UITapGestureRecognizer(target: self, action: #selector(handleTap))
        tap.delegate = self
        host.addGestureRecognizer(tap)
        tapGesture = tap

        let pinch = UIPinchGestureRecognizer(target: self, action: #selector(handlePinch(_:)))
        pinch.delegate = self
        host.addGestureRecognizer(pinch)
        pinchGesture = pinch

        let pan = UIPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
        pan.minimumNumberOfTouches = 1
        pan.maximumNumberOfTouches = 1
        pan.delegate = self
        host.addGestureRecognizer(pan)
        panGesture = pan
    }

    private func resetZoom() {
        transform = .identity
        scaleAtPinchBegin = 1.0
    }

    @objc private func handleTap() {
        tapListener?.onTap()
    }

    @objc private func handlePinch(_ gesture: UIPinchGestureRecognizer) {
        if gesture.state == .began { scaleAtPinchBegin = transform.a }
        let scale = min(max(scaleAtPinchBegin * gesture.scale, scaleMin), scaleMax)
        transform = CGAffineTransform(translationX: transform.tx, y: transform.ty).scaledBy(x: scale, y: scale)
        if scale <= scaleMin { resetZoom() }
    }

    @objc private func handlePan(_ gesture: UIPanGestureRecognizer) {
        let scale = transform.a
        guard scale > 1 else { return }
        let delta = gesture.translation(in: superview)
        gesture.setTranslation(.zero, in: superview)
        // 放大后允许拖动，范围限制在放大多出来的那部分内，不拖出空白
        let maxTx = (scale - 1) * bounds.width / 2
        let maxTy = (scale - 1) * bounds.height / 2
        let tx = min(max(transform.tx + delta.x, -maxTx), maxTx)
        let ty = min(max(transform.ty + delta.y, -maxTy), maxTy)
        transform = CGAffineTransform(translationX: tx, y: ty).scaledBy(x: scale, y: scale)
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                           shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
        return false
    }

    override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard streamType == 1 else { return false }
        // 未放大时单指拖动不处理，让上层翻页
        if gestureRecognizer == panGesture { return transform.a > 1 }
        return true
    }
}

/// 退房请求发出前先释放该房间的渲染器。引擎 leaveRoom 成功后会销毁房间模块，此后再对该房间下发
/// `RoomModule.unbindView`，会把旧模块重新创建出来且无人销毁（对应 Android 的 `RoomModuleGuard`）。
/// 仅主线程使用。
public final class RoomViewReleaser {
    private static var leavingRoomIDs = Set<String>()
    private static let surfaces = NSHashTable<AnyObject>.weakObjects()

    fileprivate static func register(_ surface: RoomParticipantSurface) {
        surfaces.add(surface)
    }

    fileprivate static func isLeaving(_ roomID: String) -> Bool {
        leavingRoomIDs.contains(roomID)
    }

    /// 退房 / 结束房间请求下发前调用
    public static func markLeaving(_ roomID: String) {
        leavingRoomIDs.insert(roomID)
        refresh()
    }

    /// 进房前，或退房失败时调用
    public static func clearLeaving(_ roomID: String) {
        leavingRoomIDs.remove(roomID)
        refresh()
    }

    private static func refresh() {
        surfaces.allObjects.forEach { ($0 as? RoomParticipantSurface)?.updateBinding() }
    }
}
