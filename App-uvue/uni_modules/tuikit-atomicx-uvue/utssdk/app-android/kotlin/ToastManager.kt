package uts.sdk.modules.atomicx.kotlin

import android.app.Activity
import android.graphics.Color
import android.graphics.drawable.GradientDrawable
import android.os.Handler
import android.os.Looper
import android.util.TypedValue
import android.view.Gravity
import android.view.View
import android.view.ViewGroup
import android.widget.FrameLayout
import android.widget.TextView

/**
 * 原生轻提示（Toast）。
 *
 * 浮层直接挂在当前 Activity 的 decorView 顶层，而非任何 uni 页面/组件的 <view> 上，
 * 因此完全独立于业务页面生命周期——页面切换、页面销毁（如通话结束返回）期间都能正常显示，
 * 解决「宿主 view 销毁后 toast 跟着销毁」的问题。
 *
 * 视觉对齐设计稿 theme.css .toast：深色圆角胶囊、白字 13sp、画面居中、淡入淡出、停留 1800ms。
 * 新提示会打断并替换上一条（与 Demo toast.js 的互相打断语义一致）。
 */
class ToastManager {
  companion object {
    private const val DURATION_MS = 1800L
    private const val FADE_MS = 220L

    private val mainHandler = Handler(Looper.getMainLooper())
    private var currentView: View? = null
    private var dismissRunnable: Runnable? = null

    fun show(activity: Activity, message: String) {
      mainHandler.post {
        // 打断上一条
        removeCurrent()

        val decor = activity.window.decorView as? ViewGroup ?: return@post
        val density = activity.resources.displayMetrics.density

        val text = TextView(activity)
        text.text = message
        text.setTextColor(Color.WHITE)
        text.setTextSize(TypedValue.COMPLEX_UNIT_SP, 13f)
        text.gravity = Gravity.CENTER
        text.maxLines = 3
        val padH = (16 * density).toInt()
        val padV = (10 * density).toInt()
        text.setPadding(padH, padV, padH, padV)

        val bg = GradientDrawable()
        bg.cornerRadius = 10 * density
        bg.setColor(Color.argb((0.88f * 255).toInt(), 20, 22, 28))
        text.background = bg

        // WRAP_CONTENT + 居中：只占中间胶囊大小，不铺满全屏，不拦截其它区域触摸
        val lp = FrameLayout.LayoutParams(
          ViewGroup.LayoutParams.WRAP_CONTENT,
          ViewGroup.LayoutParams.WRAP_CONTENT
        )
        lp.gravity = Gravity.CENTER
        val maxWidth = (activity.resources.displayMetrics.widthPixels * 0.7f).toInt()
        text.maxWidth = maxWidth
        text.isClickable = false

        decor.addView(text, lp)
        currentView = text

        // 淡入
        text.alpha = 0f
        text.animate().alpha(1f).setDuration(FADE_MS).start()

        val r = Runnable { removeCurrent() }
        dismissRunnable = r
        mainHandler.postDelayed(r, DURATION_MS)
      }
    }

    private fun removeCurrent() {
      dismissRunnable?.let { mainHandler.removeCallbacks(it) }
      dismissRunnable = null
      val v = currentView ?: return
      currentView = null
      // 淡出后从父容器移除
      v.animate().alpha(0f).setDuration(FADE_MS).withEndAction {
        (v.parent as? ViewGroup)?.removeView(v)
      }.start()
    }
  }
}
