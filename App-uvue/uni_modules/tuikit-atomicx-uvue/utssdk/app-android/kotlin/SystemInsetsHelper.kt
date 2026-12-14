package uts.sdk.modules.atomicx.kotlin

import android.app.Activity
import android.os.Build
import android.view.WindowInsets

object SystemInsetsHelper {

    @JvmStatic
    fun navigationBarBottomPx(insets: WindowInsets?): Int {
        if (insets == null) return 0
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            insets.getInsetsIgnoringVisibility(WindowInsets.Type.navigationBars()).bottom
        } else {
            @Suppress("DEPRECATION")
            insets.stableInsetBottom
        }
    }

    /** 同步查询当前窗口的底部导航栏高度（逻辑 px）；窗口尚未就绪时返回 -1。 */
    @JvmStatic
    fun navigationBarBottomLogical(activity: Activity?): Double {
        val act = activity ?: return -1.0
        val insets = act.window?.decorView?.rootWindowInsets ?: return -1.0
        val density = act.resources.displayMetrics.density
        return navigationBarBottomPx(insets) / density.toDouble()
    }
}
