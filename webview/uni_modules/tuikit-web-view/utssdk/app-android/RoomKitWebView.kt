package uts.sdk.modules.tuikitWebView

import android.Manifest
import android.app.Activity
import android.content.Context
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Color
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.Message
import android.view.View
import android.webkit.ConsoleMessage
import android.webkit.GeolocationPermissions
import android.webkit.JsPromptResult
import android.webkit.JsResult
import android.webkit.PermissionRequest
import android.webkit.ValueCallback
import android.webkit.WebChromeClient
import android.webkit.WebView
import androidx.core.content.ContextCompat
import androidx.core.view.WindowCompat
import androidx.core.view.WindowInsetsCompat
import androidx.core.view.WindowInsetsControllerCompat

object RoomKitWebViewHelper {
  /**
   * [backgroundColor] shows for a frame while the keyboard resizes the web view, before the
   * page repaints at the new size; null keeps the default white.
   */
  fun prepare(webView: WebView, allowedOrigins: List<String>, backgroundColor: String?) {
    if (backgroundColor != null) {
      webView.setBackgroundColor(Color.parseColor(backgroundColor))
    }
    webView.settings.domStorageEnabled = true
    webView.settings.mediaPlaybackRequiresUserGesture = false
    // getWebChromeClient() needs Android 8.0. Below that, keep the framework client untouched.
    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
      return
    }
    val current = webView.webChromeClient
    if (current is RoomKitWebChromeClient) {
      return
    }
    webView.webChromeClient = RoomKitWebChromeClient(webView.context, current, allowedOrigins.toSet())
  }

  /**
   * Unloads the page so the WebView stops its camera and microphone capture. WebView calls belong
   * on the main thread; a post goes to the main looper, not View.post, which never runs on a
   * detached view.
   */
  fun release(webView: WebView) {
    if (Looper.myLooper() == Looper.getMainLooper()) {
      webView.loadUrl("about:blank")
    } else {
      Handler(Looper.getMainLooper()).post { webView.loadUrl("about:blank") }
    }
  }

  /** Landscape runs full screen; a swipe from the edge shows the bars for a moment. */
  fun setSystemBarsHidden(activity: Activity, hidden: Boolean) {
    activity.runOnUiThread {
      val window = activity.window
      val controller = WindowCompat.getInsetsController(window, window.decorView)
      if (hidden) {
        controller.systemBarsBehavior = WindowInsetsControllerCompat.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
        controller.hide(WindowInsetsCompat.Type.systemBars())
      } else {
        controller.show(WindowInsetsCompat.Type.systemBars())
      }
    }
  }
}

/**
 * Grants camera and microphone to pages from [allowedOrigins] (`scheme://host[:port]`) and
 * forwards everything else to the client the framework installed. The shell asks for the system
 * permissions before loading the page, so a missing one denies the request: the page sees
 * NotAllowedError instead of the NotReadableError a granted-but-blocked capture reports, and
 * RoomKit points to settings.
 */
class RoomKitWebChromeClient(
  private val context: Context,
  private val origin: WebChromeClient?,
  private val allowedOrigins: Set<String>,
) : WebChromeClient() {
  override fun onPermissionRequest(request: PermissionRequest) {
    val media = request.resources.filter {
      it == PermissionRequest.RESOURCE_VIDEO_CAPTURE || it == PermissionRequest.RESOURCE_AUDIO_CAPTURE
    }
    if (media.isNotEmpty() && originOf(request.origin) in allowedOrigins) {
      if (media.all { hasSystemPermission(systemPermissionOf(it)) }) {
        request.grant(media.toTypedArray())
      } else {
        request.deny()
      }
      return
    }
    if (origin != null) {
      origin.onPermissionRequest(request)
    } else {
      request.deny()
    }
  }

  private fun originOf(uri: Uri): String {
    val port = if (uri.port == -1) "" else ":${uri.port}"
    return "${uri.scheme}://${uri.host ?: ""}$port"
  }

  private fun systemPermissionOf(resource: String): String {
    return if (resource == PermissionRequest.RESOURCE_VIDEO_CAPTURE) {
      Manifest.permission.CAMERA
    } else {
      Manifest.permission.RECORD_AUDIO
    }
  }

  private fun hasSystemPermission(permission: String): Boolean {
    return ContextCompat.checkSelfPermission(context, permission) == PackageManager.PERMISSION_GRANTED
  }

  override fun onPermissionRequestCanceled(request: PermissionRequest) {
    origin?.onPermissionRequestCanceled(request)
  }

  override fun onProgressChanged(view: WebView, newProgress: Int) {
    origin?.onProgressChanged(view, newProgress)
  }

  override fun onReceivedTitle(view: WebView, title: String?) {
    origin?.onReceivedTitle(view, title)
  }

  override fun onReceivedIcon(view: WebView, icon: Bitmap?) {
    origin?.onReceivedIcon(view, icon)
  }

  override fun onReceivedTouchIconUrl(view: WebView, url: String?, precomposed: Boolean) {
    origin?.onReceivedTouchIconUrl(view, url, precomposed)
  }

  override fun onShowCustomView(view: View?, callback: CustomViewCallback?) {
    origin?.onShowCustomView(view, callback)
  }

  override fun onHideCustomView() {
    origin?.onHideCustomView()
  }

  override fun onCreateWindow(view: WebView, isDialog: Boolean, isUserGesture: Boolean, resultMsg: Message?): Boolean {
    return origin?.onCreateWindow(view, isDialog, isUserGesture, resultMsg) ?: false
  }

  override fun onRequestFocus(view: WebView) {
    origin?.onRequestFocus(view)
  }

  override fun onCloseWindow(window: WebView) {
    origin?.onCloseWindow(window)
  }

  override fun onJsAlert(view: WebView, url: String?, message: String?, result: JsResult): Boolean {
    return origin?.onJsAlert(view, url, message, result) ?: false
  }

  override fun onJsConfirm(view: WebView, url: String?, message: String?, result: JsResult): Boolean {
    return origin?.onJsConfirm(view, url, message, result) ?: false
  }

  override fun onJsPrompt(view: WebView, url: String?, message: String?, defaultValue: String?, result: JsPromptResult): Boolean {
    return origin?.onJsPrompt(view, url, message, defaultValue, result) ?: false
  }

  override fun onJsBeforeUnload(view: WebView, url: String?, message: String?, result: JsResult): Boolean {
    return origin?.onJsBeforeUnload(view, url, message, result) ?: false
  }

  override fun onGeolocationPermissionsShowPrompt(origin: String?, callback: GeolocationPermissions.Callback?) {
    this.origin?.onGeolocationPermissionsShowPrompt(origin, callback)
  }

  override fun onGeolocationPermissionsHidePrompt() {
    origin?.onGeolocationPermissionsHidePrompt()
  }

  override fun onConsoleMessage(consoleMessage: ConsoleMessage?): Boolean {
    return origin?.onConsoleMessage(consoleMessage) ?: false
  }

  override fun getDefaultVideoPoster(): Bitmap? {
    return origin?.defaultVideoPoster
  }

  override fun getVideoLoadingProgressView(): View? {
    return origin?.videoLoadingProgressView
  }

  override fun getVisitedHistory(callback: ValueCallback<Array<String>>?) {
    origin?.getVisitedHistory(callback)
  }

  override fun onShowFileChooser(
    webView: WebView,
    filePathCallback: ValueCallback<Array<Uri>>?,
    fileChooserParams: FileChooserParams?,
  ): Boolean {
    return origin?.onShowFileChooser(webView, filePathCallback, fileChooserParams) ?: false
  }
}
