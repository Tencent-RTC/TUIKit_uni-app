import UIKit

/// `viewID` -> 预览 view 注册表。
///
/// atomicx-core 的 `DeviceModule.startCameraTest` 只接收预览视图的 native 指针（params.view），
/// 不再内置按 `viewID` 查找视图的 CameraTestViewManager。JS 侧仍传 `viewID`，
/// 由 `AtomicCoreBridge.parseParams` 在调用前通过 `resolvePointer` 换成指针（与 Android 的 `AtomicCoreBridge.parseParamsMap` 对应）。
final class CameraTestViewRegistry {

    static let shared = CameraTestViewRegistry()

    private let lock = NSLock()
    private var views: [String: WeakViewBox] = [:]

    private final class WeakViewBox {
        weak var view: UIView?
        init(_ view: UIView) { self.view = view }
    }

    private init() {}

    func register(viewID: String, view: UIView) {
        lock.lock()
        defer { lock.unlock() }
        views[viewID] = WeakViewBox(view)
    }

    func unregister(viewID: String) {
        lock.lock()
        defer { lock.unlock() }
        views.removeValue(forKey: viewID)
    }

    /// 返回 viewID 对应视图的 native 指针字符串；未注册返回 nil
    func resolvePointer(viewID: String) -> String? {
        lock.lock()
        let view = views[viewID]?.view
        lock.unlock()
        guard let view = view else { return nil }
        return EngineBridge.nativeViewToPointer(view)
    }
}

/// Camera test preview view (native).
///
/// This view itself serves as the camera preview surface. When it moves into a window it registers
/// itself into `CameraTestViewRegistry` keyed by `viewID`, so the `startCameraTest` API can
/// resolve the real `UIView` from the string identifier passed by JS. On detach it unregisters to
/// avoid leaking a stale view reference.
public class CameraTestRenderView: UIView {

    private var cachedViewID: String = ""
    private var isAttached = false

    override init(frame: CGRect = .zero) {
        super.init(frame: frame)
        backgroundColor = .clear
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        backgroundColor = .clear
    }

    public override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil {
            isAttached = true
            tryRegisterView()
        } else {
            isAttached = false
            unregisterView()
        }
    }

    // MARK: - vue -> native bridge
    public func setViewID(_ viewID: Any) {
        guard let viewIDStr = viewID as? String else { return }
        if cachedViewID == viewIDStr { return }
        // Unregister the previous identifier before switching to the new one.
        unregisterView()
        cachedViewID = viewIDStr
        tryRegisterView()
    }

    /// Set corner radius (in pt) for the preview view. A native view is NOT clipped by the
    /// parent's CSS `overflow:hidden` + `border-radius` in nvue, so the rounding must be applied
    /// on the native layer itself.
    public func setCornerRadius(_ radius: Any) {
        var value: CGFloat = 0
        if let num = radius as? NSNumber {
            value = CGFloat(num.doubleValue)
        } else if let str = radius as? String, let d = Double(str) {
            value = CGFloat(d)
        }
        layer.cornerRadius = value
        layer.masksToBounds = value > 0
    }

    private func tryRegisterView() {
        guard isAttached else { return }
        guard !cachedViewID.isEmpty else { return }
        CameraTestViewRegistry.shared.register(viewID: cachedViewID, view: self)
    }

    private func unregisterView() {
        guard !cachedViewID.isEmpty else { return }
        CameraTestViewRegistry.shared.unregister(viewID: cachedViewID)
    }
}
