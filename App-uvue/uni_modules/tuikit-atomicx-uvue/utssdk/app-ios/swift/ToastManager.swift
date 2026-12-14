import DCloudUTSFoundation
import UIKit

/**
 * 原生轻提示（Toast）。
 *
 * 浮层直接加在 keyWindow 上，而非任何 uni 页面/组件的视图上，因此完全独立于业务页面生命周期——
 * 页面切换、页面销毁（如通话结束返回）期间都能正常显示，解决「宿主 view 销毁后 toast 跟着销毁」的问题。
 *
 * 视觉对齐设计稿 theme.css .toast：深色圆角胶囊、白字 13pt、画面居中、淡入淡出、停留 1.8s。
 * 新提示会打断并替换上一条（与 Demo toast.js 的互相打断语义一致）。
 */
class ToastManager: NSObject {

    private static let TAG = "UTS-ToastManager: "
    private static let DURATION = 1.8
    private static let FADE = 0.22

    private static var currentView: UIView?
    private static var dismissWorkItem: DispatchWorkItem?

    public static func show(_ message: String) {
        DispatchQueue.main.async {
            // 打断上一条
            removeCurrent()

            guard let window = keyWindow() else {
                console.log(TAG, "no keyWindow, skip")
                return
            }

            let label = UILabel()
            label.text = message
            label.textColor = .white
            label.font = UIFont.systemFont(ofSize: 13)
            label.numberOfLines = 3
            label.textAlignment = .center
            label.translatesAutoresizingMaskIntoConstraints = false

            let container = UIView()
            container.backgroundColor = UIColor(red: 20.0/255.0, green: 22.0/255.0, blue: 28.0/255.0, alpha: 0.88)
            container.layer.cornerRadius = 10
            container.layer.masksToBounds = true
            container.isUserInteractionEnabled = false
            container.translatesAutoresizingMaskIntoConstraints = false

            container.addSubview(label)
            window.addSubview(container)
            currentView = container

            NSLayoutConstraint.activate([
                label.topAnchor.constraint(equalTo: container.topAnchor, constant: 10),
                label.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -10),
                label.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 16),
                label.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -16),
                container.centerXAnchor.constraint(equalTo: window.centerXAnchor),
                container.centerYAnchor.constraint(equalTo: window.centerYAnchor),
                container.widthAnchor.constraint(lessThanOrEqualTo: window.widthAnchor, multiplier: 0.7)
            ])

            // 淡入
            container.alpha = 0
            UIView.animate(withDuration: FADE) {
                container.alpha = 1
            }

            let work = DispatchWorkItem { removeCurrent() }
            dismissWorkItem = work
            DispatchQueue.main.asyncAfter(deadline: .now() + DURATION, execute: work)
        }
    }

    private static func removeCurrent() {
        dismissWorkItem?.cancel()
        dismissWorkItem = nil
        guard let v = currentView else { return }
        currentView = nil
        UIView.animate(withDuration: FADE, animations: {
            v.alpha = 0
        }, completion: { _ in
            v.removeFromSuperview()
        })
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
            // 兜底：取第一个可用 window
            for scene in UIApplication.shared.connectedScenes {
                if let ws = scene as? UIWindowScene, let w = ws.windows.first {
                    return w
                }
            }
        }
        return UIApplication.shared.keyWindow
    }
}
