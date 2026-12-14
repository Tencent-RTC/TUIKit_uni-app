package uts.sdk.modules.atomicx.kotlin.callview

import kotlin.math.ceil
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

internal data class CallGridCellFrame(
    val left: Int,
    val top: Int,
    val right: Int,
    val bottom: Int,
) {
    val width: Int get() = right - left
    val height: Int get() = bottom - top
}

internal data class CallGridGeometry(
    val frames: List<CallGridCellFrame>,
    val columns: Int,
    val rows: Int,
    val isFocusMode: Boolean,
    val contentLeft: Int,
    val contentTop: Int,
    val contentRight: Int,
    val contentBottom: Int,
    val captionTop: Int,
)

internal object CallGridGeometryCalculator {

    fun calculate(
        containerWidth: Int,
        containerHeight: Int,
        screenWidth: Int,
        screenHeight: Int,
        density: Float,
        participantCount: Int,
        focusedIndex: Int,
    ): CallGridGeometry {
        val safeHeight = if (containerHeight > 0) containerHeight else screenHeight
        val minimumCaptionTop = 468f * safeHeight / DESIGN_HEIGHT_PT
        if (participantCount <= 0 || containerWidth <= 0 || safeHeight <= 0) {
            return CallGridGeometry(
                frames = emptyList(),
                columns = 0,
                rows = 0,
                isFocusMode = false,
                contentLeft = 0,
                contentTop = 0,
                contentRight = 0,
                contentBottom = 0,
                captionTop = minimumCaptionTop.roundToInt(),
            )
        }

        val topAnchor = TOP_ANCHOR_PT * safeHeight / DESIGN_HEIGHT_PT
        val singleRowBottomAnchor = SINGLE_ROW_BOTTOM_PT * safeHeight / DESIGN_HEIGHT_PT
        val focusMode = focusedIndex in 0 until participantCount
        val columns = if (focusMode) focusColumns(participantCount) else matrixColumns(participantCount)
        val rows = if (focusMode) 2 else ceil(participantCount.toFloat() / columns).toInt()
        val baseGridWidth = min(screenWidth, screenHeight) - SIDE_MARGIN_DP * 2 * density
        val availableHeight = (safeHeight - topAnchor).coerceAtLeast(0f)
        val heightLimitedWidth = if (focusMode) {
            availableHeight / (1f + 1f / columns)
        } else {
            availableHeight * columns / rows
        }
        // 竖屏保持设计宽度；横屏/矮容器等比缩小，保证大格与小格行均不被裁切。
        val gridWidth = min(baseGridWidth, heightLimitedWidth).coerceAtLeast(0f)
        val xOffset = (containerWidth - gridWidth) / 2f
        val frames = if (focusMode) {
            focusFrames(participantCount, focusedIndex, gridWidth, xOffset, topAnchor)
        } else {
            matrixFrames(participantCount, gridWidth, xOffset, topAnchor, singleRowBottomAnchor, safeHeight)
        }
        val left = frames.minOf { it.left }
        val top = frames.minOf { it.top }
        val right = frames.maxOf { it.right }
        val bottom = frames.maxOf { it.bottom }
        val captionTop = max(minimumCaptionTop, bottom + CAPTION_GAP_DP * density).roundToInt()
        return CallGridGeometry(
            frames = frames,
            columns = columns,
            rows = rows,
            isFocusMode = focusMode,
            contentLeft = left,
            contentTop = top,
            contentRight = right,
            contentBottom = bottom,
            captionTop = captionTop,
        )
    }

    private fun matrixFrames(
        count: Int,
        gridWidth: Float,
        xOffset: Float,
        topAnchor: Float,
        singleRowBottomAnchor: Float,
        containerHeight: Int,
    ): List<CallGridCellFrame> {
        val columns = matrixColumns(count)
        val rows = ceil(count.toFloat() / columns).toInt()
        val cellSide = gridWidth / columns
        val yStart = if (rows == 1) {
            val centered = (topAnchor + singleRowBottomAnchor - cellSide) / 2f
            max(topAnchor, min(centered, containerHeight - cellSide))
        } else {
            topAnchor
        }
        return (0 until count).map { index ->
            val row = index / columns
            val column = index % columns
            frameFromIdealEdges(
                left = xOffset + column * cellSide,
                top = yStart + row * cellSide,
                right = xOffset + (column + 1) * cellSide,
                bottom = yStart + (row + 1) * cellSide,
            )
        }
    }

    private fun focusFrames(
        count: Int,
        focusedIndex: Int,
        gridWidth: Float,
        xOffset: Float,
        topAnchor: Float,
    ): List<CallGridCellFrame> {
        val smallColumns = focusColumns(count)
        val smallSide = gridWidth / smallColumns
        var smallPosition = 0
        return (0 until count).map { index ->
            if (index == focusedIndex) {
                frameFromIdealEdges(
                    left = xOffset,
                    top = topAnchor,
                    right = xOffset + gridWidth,
                    bottom = topAnchor + gridWidth,
                )
            } else {
                val position = smallPosition++
                frameFromIdealEdges(
                    left = xOffset + position * smallSide,
                    top = topAnchor + gridWidth,
                    right = xOffset + (position + 1) * smallSide,
                    bottom = topAnchor + gridWidth + smallSide,
                )
            }
        }
    }

    private fun frameFromIdealEdges(left: Float, top: Float, right: Float, bottom: Float): CallGridCellFrame {
        return CallGridCellFrame(left.roundToInt(), top.roundToInt(), right.roundToInt(), bottom.roundToInt())
    }

    private fun matrixColumns(count: Int): Int {
        return when (count) {
            1 -> 1
            2 -> 2
            3 -> 3
            4 -> 2
            else -> 3
        }
    }

    private fun focusColumns(count: Int): Int = if (count <= 5) 4 else count - 1

    private const val SIDE_MARGIN_DP = 24f
    private const val DESIGN_HEIGHT_PT = 852f
    private const val TOP_ANCHOR_PT = 114f
    private const val SINGLE_ROW_BOTTOM_PT = 456f
    private const val CAPTION_GAP_DP = 12f
}
