import UIKit

/// callview 共享资源持有者（对齐 Android `CallViewAssets`）。
///
/// 宿主可在渲染前注入默认头像占位图；为空时头像/背景按空处理（背景退化为纯色遮罩）。
/// 当前 uniapp 侧未显式下发默认头像，故默认 nil，与 Android 的 `defaultAvatarImage == null` 行为一致。
enum CallViewAssets {
    static var defaultAvatarImage: UIImage?
}
