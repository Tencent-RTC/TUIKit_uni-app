package uts.sdk.modules.atomicx.kotlin.callview

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.PorterDuff
import android.graphics.drawable.Drawable
import android.os.Handler
import android.os.Looper
import android.util.LruCache
import android.widget.ImageView
import java.io.File
import java.util.WeakHashMap
import java.util.concurrent.Executors

/**
 * 通话背景高斯模糊（对齐原生 impl.view.call.CallBackgroundBlur，纯 android 实现、无内部依赖）。
 * 将头像 Drawable / 本地文件缩放后做盒式模糊，再叠加半透明深色遮罩作为通话背景。
 *
 * 路径入口的解码与模糊全部在后台线程完成：背景本身是强模糊，缩到 [BLUR_TARGET_SIZE] 后再模糊与大图视觉等价，
 * 但开销下降两个数量级；结果按路径缓存，同一头像重复请求（状态流反复触发刷新）直接命中；
 * 同一个 ImageView 只认最后一次请求，过期结果丢弃。
 */
object CallBackgroundBlur {

    private const val COLOR_BLUR_MASK = 0x8022262E.toInt()
    private const val BLUR_TARGET_SIZE = 96
    private const val MAX_BLUR_RADIUS = 16
    private const val RADIUS_DIVISOR = 4
    private const val CACHE_SIZE = 4

    private val mainHandler = Handler(Looper.getMainLooper())
    private val executor = Executors.newSingleThreadExecutor { runnable ->
        Thread(runnable, "CallBackgroundBlur").apply { isDaemon = true }
    }
    private val cache = LruCache<String, Bitmap>(CACHE_SIZE)
    private val latestRequest = WeakHashMap<ImageView, String>()
    private val pending = HashMap<String, MutableList<ImageView>>()

    fun loadBackgroundWithBlur(
        imageView: ImageView,
        drawable: Drawable?,
        blurRadius: Int = 25,
    ) {
        latestRequest.remove(imageView)
        if (drawable == null) {
            imageView.setColorFilter(COLOR_BLUR_MASK)
            return
        }
        try {
            val bitmap = drawableToBitmap(drawable)
            if (bitmap != null) {
                imageView.setImageBitmap(blurScaled(bitmap, blurRadius))
                imageView.setColorFilter(COLOR_BLUR_MASK, PorterDuff.Mode.OVERLAY)
            } else {
                imageView.setColorFilter(COLOR_BLUR_MASK)
            }
        } catch (e: Exception) {
            imageView.setColorFilter(COLOR_BLUR_MASK)
        }
    }

    fun loadBackgroundWithBlur(
        imageView: ImageView,
        avatarPath: String,
        blurRadius: Int = 25,
    ) {
        val normalizedPath = CallImageLoader.normalizeLocalPath(avatarPath)
        if (!normalizedPath.startsWith("/") && !CallImageLoader.isAssetPath(normalizedPath)) {
            latestRequest.remove(imageView)
            imageView.setColorFilter(COLOR_BLUR_MASK)
            return
        }

        if (latestRequest[imageView] == normalizedPath && imageView.drawable != null) return
        latestRequest[imageView] = normalizedPath

        val cached = cache.get(normalizedPath)
        if (cached != null) {
            applyBlurred(imageView, cached)
            return
        }

        val waiting = pending[normalizedPath]
        if (waiting != null) {
            if (!waiting.contains(imageView)) waiting.add(imageView)
            return
        }
        pending[normalizedPath] = mutableListOf(imageView)

        executor.execute {
            val blurred = try {
                decodeAndBlur(imageView.context, normalizedPath, blurRadius)
            } catch (t: Throwable) {
                null
            }
            mainHandler.post {
                val targets = pending.remove(normalizedPath).orEmpty()
                if (blurred != null) cache.put(normalizedPath, blurred)
                targets.forEach { target ->
                    if (latestRequest[target] != normalizedPath) return@forEach
                    if (blurred != null) {
                        applyBlurred(target, blurred)
                    } else {
                        target.setColorFilter(COLOR_BLUR_MASK)
                    }
                }
            }
        }
    }

    private fun applyBlurred(imageView: ImageView, blurred: Bitmap) {
        imageView.setImageBitmap(blurred)
        imageView.setColorFilter(COLOR_BLUR_MASK, PorterDuff.Mode.OVERLAY)
    }

    private fun decodeAndBlur(context: Context, path: String, blurRadius: Int): Bitmap? {
        val isAsset = CallImageLoader.isAssetPath(path)
        val assetPath = if (isAsset) CallImageLoader.assetRelativePath(path) else ""
        if (!isAsset) {
            val file = File(path)
            if (!file.exists() || !file.isFile) return null
        }

        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        if (isAsset) {
            context.assets.open(assetPath).use { BitmapFactory.decodeStream(it, null, bounds) }
        } else {
            BitmapFactory.decodeFile(path, bounds)
        }
        if (bounds.outWidth <= 0 || bounds.outHeight <= 0) return null

        var sample = 1
        while (bounds.outWidth / (sample * 2) >= BLUR_TARGET_SIZE && bounds.outHeight / (sample * 2) >= BLUR_TARGET_SIZE) {
            sample *= 2
        }
        val options = BitmapFactory.Options().apply { inSampleSize = sample }
        val decoded = if (isAsset) {
            context.assets.open(assetPath).use { BitmapFactory.decodeStream(it, null, options) }
        } else {
            BitmapFactory.decodeFile(path, options)
        } ?: return null
        return blurScaled(decoded, blurRadius)
    }

    private fun drawableToBitmap(drawable: Drawable): Bitmap? {
        if (drawable is android.graphics.drawable.BitmapDrawable) {
            return drawable.bitmap
        }
        val w = drawable.intrinsicWidth.takeIf { it > 0 } ?: 128
        val h = drawable.intrinsicHeight.takeIf { it > 0 } ?: 128
        return try {
            val bitmap = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
            val canvas = android.graphics.Canvas(bitmap)
            drawable.setBounds(0, 0, canvas.width, canvas.height)
            drawable.draw(canvas)
            bitmap
        } catch (t: Throwable) {
            null
        }
    }

    private fun blurScaled(bitmap: Bitmap, radius: Int): Bitmap {
        val scaled = Bitmap.createScaledBitmap(bitmap, BLUR_TARGET_SIZE, BLUR_TARGET_SIZE, true)
        val effectiveRadius = (radius.coerceIn(1, MAX_BLUR_RADIUS) / RADIUS_DIVISOR).coerceAtLeast(1)
        val blurred = fastBlur(scaled, effectiveRadius)
        if (scaled !== bitmap && scaled !== blurred) scaled.recycle()
        return blurred
    }

    private fun fastBlur(bitmap: Bitmap, radius: Int): Bitmap {
        if (radius <= 0) return bitmap

        val width = bitmap.width
        val height = bitmap.height
        val source = IntArray(width * height)
        bitmap.getPixels(source, 0, width, 0, 0, width, height)
        val horizontal = IntArray(width * height)
        val window = radius * 2 + 1

        for (y in 0 until height) {
            val row = y * width
            for (x in 0 until width) {
                var rSum = 0
                var gSum = 0
                var bSum = 0
                for (dx in -radius..radius) {
                    val pixel = source[row + (x + dx).coerceIn(0, width - 1)]
                    rSum += (pixel shr 16) and 0xFF
                    gSum += (pixel shr 8) and 0xFF
                    bSum += pixel and 0xFF
                }
                horizontal[row + x] = (0xFF shl 24) or
                    ((rSum / window) shl 16) or
                    ((gSum / window) shl 8) or
                    (bSum / window)
            }
        }

        val vertical = IntArray(width * height)
        for (x in 0 until width) {
            for (y in 0 until height) {
                var rSum = 0
                var gSum = 0
                var bSum = 0
                for (dy in -radius..radius) {
                    val pixel = horizontal[(y + dy).coerceIn(0, height - 1) * width + x]
                    rSum += (pixel shr 16) and 0xFF
                    gSum += (pixel shr 8) and 0xFF
                    bSum += pixel and 0xFF
                }
                vertical[y * width + x] = (0xFF shl 24) or
                    ((rSum / window) shl 16) or
                    ((gSum / window) shl 8) or
                    (bSum / window)
            }
        }

        val output = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
        output.setPixels(vertical, 0, width, 0, 0, width, height)
        return output
    }
}
