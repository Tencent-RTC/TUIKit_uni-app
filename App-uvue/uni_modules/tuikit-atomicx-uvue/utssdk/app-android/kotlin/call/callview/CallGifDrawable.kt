package uts.sdk.modules.atomicx.kotlin.callview

import android.graphics.Canvas
import android.graphics.ColorFilter
import android.graphics.Movie
import android.graphics.PixelFormat
import android.graphics.drawable.Drawable
import android.os.SystemClock
import android.view.View
import kotlin.math.min

/**
 * callview 包内自带的 GIF 可绘制对象，替换原生 impl.extension.GifDrawable（内部类，aar 外不可访问）。
 * 基于 [Movie] 解码本地 gif，按帧时序自绘；等比缩放并在 bounds 内居中（fit-center），不拉伸变形；
 * 每帧结束触发宿主 view 重绘。
 */
class CallGifDrawable(
    private val movie: Movie,
    private val host: View,
) : Drawable() {

    private var startTime = 0L

    override fun getIntrinsicWidth(): Int = if (movie.width() > 0) movie.width() else -1

    override fun getIntrinsicHeight(): Int = if (movie.height() > 0) movie.height() else -1

    override fun draw(canvas: Canvas) {
        val now = SystemClock.uptimeMillis()
        if (startTime == 0L) startTime = now
        val duration = if (movie.duration() <= 0) 1000 else movie.duration()
        movie.setTime(((now - startTime) % duration).toInt())

        val b = bounds
        val movieWidth = if (movie.width() > 0) movie.width() else b.width()
        val movieHeight = if (movie.height() > 0) movie.height() else b.height()
        val save = canvas.save()
        if (movieWidth > 0 && movieHeight > 0 && b.width() > 0 && b.height() > 0) {
            val scale = min(b.width().toFloat() / movieWidth, b.height().toFloat() / movieHeight)
            val dx = b.left + (b.width() - movieWidth * scale) / 2f
            val dy = b.top + (b.height() - movieHeight * scale) / 2f
            canvas.translate(dx, dy)
            canvas.scale(scale, scale)
        }
        movie.draw(canvas, 0f, 0f)
        canvas.restoreToCount(save)

        host.postInvalidateOnAnimation()
    }

    override fun setAlpha(alpha: Int) {}

    override fun setColorFilter(colorFilter: ColorFilter?) {}

    @Deprecated("Deprecated in Java")
    override fun getOpacity(): Int = PixelFormat.TRANSLUCENT
}
