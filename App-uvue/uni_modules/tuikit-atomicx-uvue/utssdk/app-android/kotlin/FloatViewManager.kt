package uts.sdk.modules.atomicx.kotlin

import android.app.ActivityManager
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import android.view.ViewGroup.LayoutParams
import com.tencent.qcloud.tuicore.permission.PermissionRequester
import com.trtc.tuikit.common.ui.floatwindow.FloatWindowManager
import com.trtc.tuikit.common.ui.floatwindow.FloatWindowObserver
import io.dcloud.uts.console
import org.json.JSONObject

object FloatViewManager {
  private const val TAG = "UTS-FloatViewManager: "

  private var floatClickCallback: (() -> Unit)? = null
  private var floatCallRenderView: CallRenderView? = null
  private val clickObserver =
    object : FloatWindowObserver() {
      override fun onFloatWindowClick() {
        Logger.i(TAG + "onFloatWindowClick")
        floatClickCallback?.invoke()
      }
    }

  fun addFloatViewListener(callback: () -> Unit) {
    floatClickCallback = callback
    FloatWindowManager.sharedInstance().addObserver(clickObserver)
  }

  fun removeFloatViewListener() {
    FloatWindowManager.sharedInstance().removeObserver(clickObserver)
    floatClickCallback = null
  }

  fun startFloatView(
    context: Context,
    options: String,
    callback: (Int, String) -> Unit,
  ) {
    Logger.i(TAG + "startFloatView invoked")
    if (FloatWindowManager.sharedInstance().isShowing) {
      Logger.w(TAG + "There is already a floatWindow on display, reuse it.")
      callback(0, "FloatWindow already shown")
      return
    }

    if (PermissionRequester.newInstance(PermissionRequester.FLOAT_PERMISSION).has()) {
      console.log(TAG, "Float window started, options: ", options)
      Logger.i(TAG + "Float window started, options: $options")
      CallRenderView.markAllParticipantViewsReparenting()
      val callRenderView = CallRenderView(context)
      callRenderView.setLayoutTemplate("Pip")
      applyOptions(callRenderView, options)
      floatCallRenderView = callRenderView

      val floatWidth = dip2px(context, 120f)
      val floatHeight = dip2px(context, 180f)

      val lp = LayoutParams(floatWidth, floatHeight)
      callRenderView.layoutParams = lp
      try {
        FloatWindowManager.sharedInstance().show(callRenderView)
        callback(0, "show FloatWindow success")
      } catch (e: Exception) {
        Logger.e(TAG + "show FloatWindow failed: ${e.message}")
        callback(-1, "show FloatWindow failed: ${e.message}")
      }
    } else {
      val foreground = isAppInForeground(context)
      val message = if (foreground) {
        "Float window permission not granted, requesting permission"
      } else {
        "Float window permission not granted"
      }
      Logger.w(TAG + message)
      callback(-1, message)
      if (foreground) requestFloatPermission(context)
    }
  }

  fun stopFloatView(context: Context, callback: (() -> Unit)? = null) {
    floatCallRenderView?.markParticipantViewsReparenting()
    floatCallRenderView = null
    FloatWindowManager.sharedInstance().dismiss()
    Logger.i(TAG + "Call float window stopped")
    if (!isAppInForeground(context)) {
      bringUniAppToForeground(context)
    }
    callback?.invoke()
  }

  private fun applyOptions(callRenderView: CallRenderView, options: String) {
    if (options.isBlank()) return
    try {
      val json = JSONObject(options)
      if (json.has("waitingAnimation")) {
        callRenderView.setWaitingAnimation(json.optString("waitingAnimation"))
      }
      if (json.has("waitingText")) {
        callRenderView.setWaitingText(json.optString("waitingText"))
      }
      if (json.has("avatars")) {
        callRenderView.setParticipantAvatars(json.get("avatars").toString())
      }
      if (json.has("volumeLevelIcons")) {
        callRenderView.setVolumeLevelIcons(json.get("volumeLevelIcons").toString())
      }
      if (json.has("networkQualityIcons")) {
        callRenderView.setNetworkQualityIcons(json.get("networkQualityIcons").toString())
      }
    } catch (e: Exception) {
      Logger.w(TAG + "applyOptions failed: ${e.message}")
    }
  }

  private fun requestFloatPermission(context: Context) {
    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return
    try {
      val intent = Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION, Uri.parse("package:" + context.packageName))
      intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
      context.startActivity(intent)
    } catch (e: ActivityNotFoundException) {
      try {
        val intent = Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION)
        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        context.startActivity(intent)
      } catch (ignored: Exception) {
        Logger.e(TAG + "open overlay settings failed: ${ignored.message}")
      }
    }
  }

  private fun isAppInForeground(context: Context): Boolean {
    val activityManager = context.getSystemService(Context.ACTIVITY_SERVICE) as? ActivityManager
    val runningAppProcessInfos = activityManager?.runningAppProcesses ?: return false
    val packageName = context.packageName
    for (appProcessInfo in runningAppProcessInfos) {
      if (appProcessInfo.importance == ActivityManager.RunningAppProcessInfo.IMPORTANCE_FOREGROUND &&
        appProcessInfo.processName == packageName
      ) {
        return true
      }
    }
    return false
  }

  private fun bringUniAppToForeground(context: Context) {
    try {
      val activityManager = context.getSystemService(Context.ACTIVITY_SERVICE) as? ActivityManager
      val appTasks = activityManager?.appTasks
      val task = appTasks?.firstOrNull {
        it.taskInfo.baseIntent?.component?.packageName == context.packageName
      } ?: appTasks?.firstOrNull()
      if (task != null) {
        task.moveToFront()
        Logger.i(TAG + "Wake up UNI app to foreground")
        return
      }
      Logger.w(TAG + "No app task found to bring to foreground")
    } catch (e: Exception) {
      Logger.e(TAG + "Failed to wake up UNI app: ${e.message}")
    }
  }

  private fun dip2px(
    context: Context,
    dpValue: Float,
  ): Int {
    val scale = context.resources?.displayMetrics?.density ?: 1.0f
    return (dpValue * scale + 0.5f).toInt()
  }
}
