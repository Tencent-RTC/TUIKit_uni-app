package uts.sdk.modules.atomicx.kotlin

import android.app.Activity
import android.graphics.BitmapFactory
import android.graphics.Color
import android.graphics.Outline
import android.graphics.drawable.GradientDrawable
import android.os.Handler
import android.os.Looper
import android.util.TypedValue
import android.view.Gravity
import android.view.View
import android.view.ViewGroup
import android.view.ViewOutlineProvider
import android.view.animation.AccelerateInterpolator
import android.view.animation.DecelerateInterpolator
import android.widget.FrameLayout
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.TextView
import io.dcloud.uts.UTSAndroid
import org.json.JSONObject
import uts.sdk.modules.atomicx.kotlin.callview.CallImageLoader
import java.io.File
import java.net.HttpURLConnection
import java.net.URL

object FloatBannerManager {

  private const val TAG = "UTS-FloatBannerManager: "
  private const val BANNER_HEIGHT_DP = 84
  private const val BANNER_TOP_MARGIN_DP = 8
  private const val BANNER_SIDE_MARGIN_DP = 12
  private const val BANNER_SLIDE_DISTANCE_DP = 120
  private const val AVATAR_SIZE_DP = 44
  private const val BUTTON_SIZE_DP = 44

  private val mainHandler = Handler(Looper.getMainLooper())

  private var bannerView: View? = null
  private var avatarImageView: ImageView? = null
  private var clickCallback: (() -> Unit)? = null
  private var actionCallback: ((String) -> Unit)? = null
  private var avatarToken = 0

  fun show(options: String) {
    mainHandler.post {
      val activity = UTSAndroid.getUniActivity() ?: return@post
      val decor = activity.window?.decorView as? ViewGroup ?: return@post
      removeImmediately()

      val json = parse(options)
      val density = activity.resources.displayMetrics.density
      val banner = buildBanner(activity, density, json)
      bannerView = banner

      val params = FrameLayout.LayoutParams(
        ViewGroup.LayoutParams.MATCH_PARENT,
        dp(BANNER_HEIGHT_DP, density),
      )
      params.gravity = Gravity.TOP
      params.marginStart = dp(BANNER_SIDE_MARGIN_DP, density)
      params.marginEnd = dp(BANNER_SIDE_MARGIN_DP, density)
      params.topMargin = dp(BANNER_TOP_MARGIN_DP, density) + statusBarHeight(decor)
      decor.addView(banner, params)

      banner.translationY = -dp(BANNER_SLIDE_DISTANCE_DP, density).toFloat()
      banner.animate().translationY(0f).setDuration(300).setInterpolator(DecelerateInterpolator()).start()

      loadAvatar(activity, json.optString("avatar"))
      Logger.i(TAG + "show")
    }
  }

  fun hide() {
    mainHandler.post {
      val banner = bannerView ?: return@post
      bannerView = null
      avatarImageView = null
      avatarToken += 1
      val density = banner.resources.displayMetrics.density
      banner.animate().cancel()
      banner.animate()
        .translationY(-dp(BANNER_SLIDE_DISTANCE_DP, density).toFloat())
        .setDuration(250)
        .setInterpolator(AccelerateInterpolator())
        .withEndAction { (banner.parent as? ViewGroup)?.removeView(banner) }
        .start()
    }
  }

  fun setClickListener(callback: () -> Unit) {
    clickCallback = callback
  }

  fun setActionListener(callback: (String) -> Unit) {
    actionCallback = callback
  }

  fun removeListeners() {
    clickCallback = null
    actionCallback = null
  }

  private fun buildBanner(activity: Activity, density: Float, json: JSONObject): View {
    val banner = FrameLayout(activity)
    val radius = 18f * density
    val bg = GradientDrawable()
    bg.cornerRadius = radius
    bg.setColor(Color.argb((0.98f * 255).toInt(), 30, 33, 42))
    banner.background = bg
    banner.elevation = 12f * density
    banner.clipToOutline = true
    banner.outlineProvider = object : ViewOutlineProvider() {
      override fun getOutline(view: View, outline: Outline) {
        outline.setRoundRect(0, 0, view.width, view.height, radius)
      }
    }
    banner.setOnClickListener { clickCallback?.invoke() }

    val avatar = ImageView(activity)
    avatar.scaleType = ImageView.ScaleType.CENTER_CROP
    avatar.clipToOutline = true
    avatar.outlineProvider = object : ViewOutlineProvider() {
      override fun getOutline(view: View, outline: Outline) {
        outline.setRoundRect(0, 0, view.width, view.height, 12f * density)
      }
    }
    val avatarBg = GradientDrawable()
    avatarBg.cornerRadius = 12f * density
    avatarBg.setColor(Color.argb((0.18f * 255).toInt(), 255, 255, 255))
    avatar.background = avatarBg
    avatarImageView = avatar
    val avatarSize = dp(AVATAR_SIZE_DP, density)
    val avatarParams = FrameLayout.LayoutParams(avatarSize, avatarSize, Gravity.START or Gravity.CENTER_VERTICAL)
    avatarParams.marginStart = dp(16, density)
    banner.addView(avatar, avatarParams)

    val nameLabel = TextView(activity)
    nameLabel.text = json.optString("title")
    nameLabel.setTextSize(TypedValue.COMPLEX_UNIT_SP, 15f)
    nameLabel.setTextColor(Color.WHITE)
    nameLabel.maxLines = 1
    nameLabel.ellipsize = android.text.TextUtils.TruncateAt.END

    val subLabel = TextView(activity)
    subLabel.text = json.optString("subtitle")
    subLabel.setTextSize(TypedValue.COMPLEX_UNIT_SP, 11f)
    subLabel.setTextColor(Color.argb((0.82f * 255).toInt(), 255, 255, 255))
    subLabel.maxLines = 1
    subLabel.ellipsize = android.text.TextUtils.TruncateAt.END

    val textStack = LinearLayout(activity)
    textStack.orientation = LinearLayout.VERTICAL
    textStack.addView(nameLabel)
    textStack.addView(subLabel)
    val textParams = FrameLayout.LayoutParams(
      ViewGroup.LayoutParams.WRAP_CONTENT,
      ViewGroup.LayoutParams.WRAP_CONTENT,
      Gravity.START or Gravity.CENTER_VERTICAL,
    )
    textParams.marginStart = dp(16 + AVATAR_SIZE_DP + 12, density)
    textParams.marginEnd = dp(16 + BUTTON_SIZE_DP + 12 + BUTTON_SIZE_DP + 8, density)
    banner.addView(textStack, textParams)

    val buttonSize = dp(BUTTON_SIZE_DP, density)

    val secondary = buildCircleButton(
      activity,
      json.optString("secondaryIcon"),
      json.optString("secondaryColor", "#ED4651"),
      json.optDouble("secondaryIconScale", 1.0).toFloat(),
    ) { actionCallback?.invoke("secondary") }
    val secondaryParams = FrameLayout.LayoutParams(buttonSize, buttonSize, Gravity.END or Gravity.CENTER_VERTICAL)
    secondaryParams.marginEnd = dp(16 + BUTTON_SIZE_DP + 12, density)
    banner.addView(secondary, secondaryParams)

    val primary = buildCircleButton(
      activity,
      json.optString("primaryIcon"),
      json.optString("primaryColor", "#51C271"),
      json.optDouble("primaryIconScale", 1.0).toFloat(),
    ) { actionCallback?.invoke("primary") }
    val primaryParams = FrameLayout.LayoutParams(buttonSize, buttonSize, Gravity.END or Gravity.CENTER_VERTICAL)
    primaryParams.marginEnd = dp(16, density)
    banner.addView(primary, primaryParams)

    return banner
  }

  // reject / accept 图标按整圆尺寸切图（图形仅占画布 43%~49%，自带留白），
  // 图标框需与圆等大（scale = 1）才能还原设计稿；cam 这类铺满画布的图标传更小的 scale。
  private fun buildCircleButton(
    activity: Activity,
    iconPath: String,
    colorHex: String,
    iconScale: Float,
    onClick: () -> Unit,
  ): View {
    val container = FrameLayout(activity)
    val bg = GradientDrawable()
    bg.shape = GradientDrawable.OVAL
    bg.setColor(parseColor(colorHex, Color.GRAY))
    container.background = bg
    container.clipToOutline = true
    container.setOnClickListener { onClick() }

    val icon = ImageView(activity)
    icon.scaleType = ImageView.ScaleType.FIT_CENTER
    val bitmap = decodeLocal(activity, iconPath)
    if (bitmap != null) {
      icon.setImageBitmap(bitmap)
    }
    val density = activity.resources.displayMetrics.density
    val iconSize = (dp(BUTTON_SIZE_DP, density) * iconScale.coerceIn(0.1f, 1f)).toInt()
    container.addView(icon, FrameLayout.LayoutParams(iconSize, iconSize, Gravity.CENTER))
    return container
  }

  private fun loadAvatar(activity: Activity, path: String) {
    if (path.isEmpty()) return
    if (!path.startsWith("http")) {
      val bitmap = decodeLocal(activity, path)
      if (bitmap != null) {
        avatarImageView?.setImageBitmap(bitmap)
      }
      return
    }
    avatarToken += 1
    val token = avatarToken
    Thread {
      try {
        val connection = URL(path).openConnection() as HttpURLConnection
        connection.connectTimeout = 8000
        connection.readTimeout = 8000
        connection.doInput = true
        connection.connect()
        val bitmap = BitmapFactory.decodeStream(connection.inputStream)
        connection.disconnect()
        mainHandler.post {
          if (token == avatarToken && bitmap != null) {
            avatarImageView?.setImageBitmap(bitmap)
          }
        }
      } catch (e: Exception) {
        Logger.w(TAG + "avatar load failed: " + e.message)
      }
    }.start()
  }

  private fun decodeLocal(activity: Activity, path: String): android.graphics.Bitmap? {
    if (path.isEmpty()) return null
    val normalized = CallImageLoader.normalizeLocalPath(path)
    return try {
      if (CallImageLoader.isAssetPath(normalized)) {
        activity.assets.open(CallImageLoader.assetRelativePath(normalized)).use { BitmapFactory.decodeStream(it) }
      } else {
        val file = File(normalized)
        if (file.exists()) BitmapFactory.decodeFile(normalized) else null
      }
    } catch (e: Exception) {
      Logger.w(TAG + "decode local image failed: " + e.message)
      null
    }
  }

  private fun removeImmediately() {
    val banner = bannerView ?: return
    bannerView = null
    avatarImageView = null
    avatarToken += 1
    banner.animate().cancel()
    (banner.parent as? ViewGroup)?.removeView(banner)
  }

  private fun parse(options: String): JSONObject {
    return try {
      if (options.isBlank()) JSONObject() else JSONObject(options)
    } catch (e: Exception) {
      JSONObject()
    }
  }

  private fun parseColor(hex: String, fallback: Int): Int {
    return try {
      if (hex.isEmpty()) fallback else Color.parseColor(hex)
    } catch (e: Exception) {
      fallback
    }
  }

  private fun statusBarHeight(host: View): Int {
    val insets = host.rootWindowInsets ?: return 0
    return insets.systemWindowInsetTop
  }

  private fun dp(value: Int, density: Float): Int {
    return (value * density + 0.5f).toInt()
  }
}
