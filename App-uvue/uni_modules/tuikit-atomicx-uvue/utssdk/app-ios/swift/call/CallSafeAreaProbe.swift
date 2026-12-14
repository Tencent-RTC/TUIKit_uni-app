import UIKit

/// 底部安全区缓存，供 `getNavigationBarInset()` 同步读取（对齐 Android 同名接口的首屏同步取值）。
///
/// 为什么是缓存而不是现读：UTS 同步函数在哪个线程执行没有官方说明，而 `safeAreaInsets` 属于 UIKit，
/// 只能在主线程读。现读要么在非主线程违规读 UIKit，要么 `DispatchQueue.main.sync` 阻塞等主线程——
/// 一旦主线程恰好也在等本线程就是死锁。这里改成「主线程提前算好、同步函数只读缓存」，不依赖线程模型，
/// 也不会阻塞：读不到就返回 -1，调用方（controlPanelMetrics.ts）回退到 uni 的值，原生挂载后再由
/// `insetchange` 事件纠正。
final class CallSafeAreaProbe {

    static let shared = CallSafeAreaProbe()

    private let lock = NSLock()
    private var cachedBottom: Double = -1

    private init() {}

    /// 缓存的底部安全区（逻辑 pt）。未就绪返回 -1，可在任意线程调用，不阻塞等待主线程。
    var bottomInset: Double {
        lock.lock()
        defer { lock.unlock() }
        return cachedBottom
    }

    /// 在主线程读一次窗口的安全区并写入缓存。可在任意线程调用，内部切主线程且不等待。
    /// 窗口还没就绪时不写：此时 `safeAreaInsets` 恒为 0，不是真实值，写进去会把缓存误判成「无安全区」。
    func refresh() {
        atomicRunOnMain {
            guard let window = Self.keyWindow() else { return }
            self.update(Double(window.safeAreaInsets.bottom))
        }
    }

    /// 由已挂载的 `CallControlView` 回写它实际使用的值（比 keyWindow 更准，包含容器自身的安全区）。
    func update(_ bottom: Double) {
        lock.lock()
        cachedBottom = bottom
        lock.unlock()
    }

    private static func keyWindow() -> UIWindow? {
        if #available(iOS 13.0, *) {
            for scene in UIApplication.shared.connectedScenes {
                if let ws = scene as? UIWindowScene {
                    for w in ws.windows where w.isKeyWindow {
                        return w
                    }
                }
            }
            for scene in UIApplication.shared.connectedScenes {
                if let ws = scene as? UIWindowScene, let w = ws.windows.first {
                    return w
                }
            }
        }
        return UIApplication.shared.keyWindow
    }
}
