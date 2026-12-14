package uts.sdk.modules.atomicx.kotlin.callview

import android.graphics.drawable.Drawable

/**
 * callview 共享资源持有者，替换原生 `CallCoreView.defaultAvatarImage`（aar 的 api 视图静态属性）。
 * 宿主可在渲染前注入默认头像占位图；为空时头像/背景按空处理（背景退化为纯色遮罩）。
 */
object CallViewAssets {
    @JvmStatic
    var defaultAvatarImage: Drawable? = null
}
