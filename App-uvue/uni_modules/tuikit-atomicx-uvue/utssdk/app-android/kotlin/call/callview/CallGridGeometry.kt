package uts.sdk.modules.atomicx.kotlin.callview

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

        val focusMode = focusedIndex in 0 until participantCount
        val mosaic = mosaicFrames(participantCount, if (focusMode) focusedIndex else -1)
        val mosaicHeight = mosaic.maxOf { it.bottom }
        val topAnchor = TOP_ANCHOR_PT * safeHeight / DESIGN_HEIGHT_PT
        val baseGridWidth = min(screenWidth, screenHeight) - SIDE_MARGIN_DP * 2 * density
        val gridWidth = minOf(containerWidth.toDouble(), baseGridWidth.toDouble(), (safeHeight - topAnchor) / mosaicHeight)
            .coerceAtLeast(0.0)
        val xOffset = (containerWidth - gridWidth) / 2
        val frames = mosaic.map { frame ->
            frameFromIdealEdges(
                left = xOffset + frame.left * gridWidth,
                top = topAnchor + frame.top * gridWidth,
                right = xOffset + frame.right * gridWidth,
                bottom = topAnchor + frame.bottom * gridWidth,
            )
        }

        val columns = when {
            participantCount == 1 -> 1
            participantCount > 4 || focusMode -> 3
            else -> 2
        }
        val rows = when {
            participantCount > 4 -> (participantCount + 2) / 3 + if (focusMode) 1 else 0
            participantCount > 2 || (participantCount == 2 && focusMode) -> 2
            else -> 1
        }
        val bottom = frames.maxOf { it.bottom }
        return CallGridGeometry(
            frames = frames,
            columns = columns,
            rows = rows,
            isFocusMode = focusMode,
            contentLeft = frames.minOf { it.left },
            contentTop = frames.minOf { it.top },
            contentRight = frames.maxOf { it.right },
            contentBottom = bottom,
            captionTop = max(minimumCaptionTop, bottom + CAPTION_GAP_DP * density).roundToInt(),
        )
    }

    private data class MosaicFrame(val left: Double, val top: Double, val right: Double, val bottom: Double)

    private fun mosaicFrames(count: Int, focusedIndex: Int): List<MosaicFrame> {
        if (count == 1) return listOf(square(0.0, 0.0, 1.0))

        val third = 1.0 / 3
        if (count <= 4) {
            if (focusedIndex >= 0) {
                return List(count) { index ->
                    val smallSlot = if (index < focusedIndex) index else index - 1
                    if (index == focusedIndex) square(0.0, 0.0, 1.0) else square(smallSlot * third, 1.0, third)
                }
            }
            val firstY = if (count == 2) 1.0 / 5 else 0.0
            return List(count) { index ->
                val x = if (count == 3 && index == 2) 0.25 else (index % 2) * 0.5
                square(x, firstY + (index / 2) * 0.5, 0.5)
            }
        }

        val frames = ArrayList<MosaicFrame>(count)
        var y = 0.0
        for (start in 0 until count step 3) {
            val focusSlot = focusedIndex - start
            val focusedRow = focusSlot in 0 until 3
            for (slot in 0 until min(3, count - start)) {
                frames += when {
                    !focusedRow -> square(slot * third, y, third)
                    slot == focusSlot -> square(if (focusSlot == 0) 0.0 else third, y, 2 * third)
                    else -> {
                        val smallSlot = if (slot < focusSlot) slot else slot - 1
                        square(if (focusSlot == 0) 2 * third else 0.0, y + smallSlot * third, third)
                    }
                }
            }
            y += if (focusedRow) 2 * third else third
        }
        return frames
    }

    private fun square(x: Double, y: Double, side: Double): MosaicFrame = MosaicFrame(x, y, x + side, y + side)

    private fun frameFromIdealEdges(left: Double, top: Double, right: Double, bottom: Double): CallGridCellFrame {
        return CallGridCellFrame(
            (left + 0.000001).roundToInt(),
            (top + 0.000001).roundToInt(),
            (right + 0.000001).roundToInt(),
            (bottom + 0.000001).roundToInt(),
        )
    }

    private const val SIDE_MARGIN_DP = 24f
    private const val DESIGN_HEIGHT_PT = 852f
    private const val TOP_ANCHOR_PT = 114f
    private const val CAPTION_GAP_DP = 12f
}
