package uts.sdk.modules.atomicx.kotlin.callview

import android.content.Context
import android.graphics.Outline
import android.graphics.Rect
import android.transition.ChangeBounds
import android.transition.TransitionManager
import android.util.AttributeSet
import android.view.View
import android.view.ViewGroup
import android.view.ViewOutlineProvider

/**
 * 参与者栅格布局（对齐原生 impl.view.call.grid.CallGridLayout / iOS CallGridFlowLayout / HTML grid）。
 * 格子为正方形、紧密排布，仅外轮廓四角做圆角裁剪。
 */
open class CallGridLayout(context: Context, attrs: AttributeSet?) : ViewGroup(context, attrs) {

    init {
        // 整块外轮廓圆角：格子紧贴拼成一整块，统一把 GridLayout 内容裁成 contentFrame 的圆角矩形。
        // 用 setRoundRect（Outline.canClip()==true）而非 setConvexPath（canClip()==false，clipToOutline 对其不生效），
        // 这样 TRTC 默认 TextureView 渲染的画面格也能真正被裁出圆角。
        outlineProvider = object : ViewOutlineProvider() {
            override fun getOutline(view: View, outline: Outline) {
                if (contentFrame.isEmpty) {
                    outline.setRect(0, 0, view.width, view.height)
                } else {
                    outline.setRoundRect(
                        contentFrame.left,
                        contentFrame.top,
                        contentFrame.right,
                        contentFrame.bottom,
                        dp(CORNER_RADIUS_DP).toFloat(),
                    )
                }
            }
        }
        clipToOutline = true
    }

    var showLargeViewIndex = DEFAULT_INDEX
        set(value) {
            if (field != value) {
                field = value
                requestLayout()
            }
        }

    /** Union of all cell frames in layout coordinates, updated on every layout pass. */
    val contentFrame = Rect()

    var rows: Int = 0
        private set
    var columns: Int = 0
        private set
    var isFocusMode: Boolean = false
        private set
    var captionTopPx: Int = 0
        private set

    /** Called after geometry and the content frame have been committed to the view hierarchy. */
    var onGeometryChanged: ((CallGridLayout) -> Unit)? = null

    /** Display order is independent from attachment order so existing video views can be reused. */
    private var orderedChildren: List<View> = emptyList()
    private var hasExplicitOrder = false
    private var hasCompletedLayout = false
    private var geometry = CallGridGeometryCalculator.calculate(0, 0, 0, 0, 1f, 0, DEFAULT_INDEX)

    fun submitOrder(ordered: List<View>) {
        hasExplicitOrder = true
        orderedChildren = ArrayList(ordered)
        requestLayout()
    }

    private fun orderedViews(): List<View> {
        if (hasExplicitOrder) {
            return orderedChildren
        }
        return (0 until childCount).map { getChildAt(it) }
    }

    /** 使用当前实际 cell frame 命中，避免 View 类型遍历遗漏或旧视图遮挡。 */
    fun containsParticipantAt(x: Float, y: Float): Boolean {
        val cells = orderedViews()
        return geometry.frames.indices.any { index ->
            val frame = geometry.frames.getOrNull(index) ?: return@any false
            val cell = cells.getOrNull(index) ?: return@any false
            cell.visibility == View.VISIBLE
                && x >= frame.left && x < frame.right
                && y >= frame.top && y < frame.bottom
        }
    }

    override fun onMeasure(widthMeasureSpec: Int, heightMeasureSpec: Int) {
        val width = MeasureSpec.getSize(widthMeasureSpec)
        val targetHeight = MeasureSpec.getSize(heightMeasureSpec)
        val metrics = resources.displayMetrics
        val cells = orderedViews()
        val geometryWidth = if (width > 0) width else metrics.widthPixels
        geometry = CallGridGeometryCalculator.calculate(
            containerWidth = geometryWidth,
            containerHeight = if (targetHeight > 0) targetHeight else metrics.heightPixels,
            screenWidth = metrics.widthPixels,
            screenHeight = metrics.heightPixels,
            density = metrics.density,
            participantCount = cells.size,
            focusedIndex = showLargeViewIndex,
        )
        cells.forEachIndexed { index, cell ->
            val frame = geometry.frames.getOrNull(index) ?: return@forEachIndexed
            cell.measure(
                MeasureSpec.makeMeasureSpec(frame.width, MeasureSpec.EXACTLY),
                MeasureSpec.makeMeasureSpec(frame.height, MeasureSpec.EXACTLY),
            )
        }
        val height = if (MeasureSpec.getMode(heightMeasureSpec) == MeasureSpec.UNSPECIFIED) {
            geometry.contentBottom
        } else {
            targetHeight
        }
        setMeasuredDimension(width, height.coerceAtLeast(1))
    }

    override fun onSizeChanged(w: Int, h: Int, oldw: Int, oldh: Int) {
        super.onSizeChanged(w, h, oldw, oldh)
        if (hasCompletedLayout && (w != oldw || h != oldh)) {
            TransitionManager.beginDelayedTransition(this, ChangeBounds().setDuration(SIZE_TRANSITION_DURATION_MS))
        }
    }

    override fun onLayout(changed: Boolean, l: Int, t: Int, r: Int, b: Int) {
        orderedViews().forEachIndexed { index, cell ->
            val frame = geometry.frames.getOrNull(index) ?: return@forEachIndexed
            cell.layout(frame.left, frame.top, frame.right, frame.bottom)
        }
        contentFrame.set(
            geometry.contentLeft,
            geometry.contentTop,
            geometry.contentRight,
            geometry.contentBottom,
        )
        rows = geometry.rows
        columns = geometry.columns
        isFocusMode = geometry.isFocusMode
        captionTopPx = geometry.captionTop
        invalidateOutline()
        hasCompletedLayout = true
        onGeometryChanged?.invoke(this)
    }

    private fun dp(value: Float): Int = (value * resources.displayMetrics.density + 0.5f).toInt()

    companion object {
        const val DEFAULT_INDEX: Int = -99

        private const val CORNER_RADIUS_DP = 12f
        private const val SIZE_TRANSITION_DURATION_MS = 250L
    }
}
