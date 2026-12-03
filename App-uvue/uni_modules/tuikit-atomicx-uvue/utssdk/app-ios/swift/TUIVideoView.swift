import UIKit

/// 视频渲染目标 view。
///
/// atomicx-core 的 TUIVideoView 属于内部类，无法直接访问，这里自实现。
/// iOS 引擎以 UIView 指针绑定渲染，因此这里是一个透明、裁剪子内容的 UIView 子类，
/// 与 Android 侧基于 TXCloudVideoView 的 TUIVideoView 对应。
public class TUIVideoView: UIView {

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
        clipsToBounds = true
    }
}
