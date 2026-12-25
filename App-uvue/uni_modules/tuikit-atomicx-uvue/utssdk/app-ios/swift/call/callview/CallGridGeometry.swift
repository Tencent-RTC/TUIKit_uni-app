import UIKit

/// 参与者栅格几何（对齐 Android `CallGridGeometry` / `CallGridGeometryCalculator`）。
///
/// 纯计算：根据容器尺寸、屏幕尺寸、人数、聚焦下标，输出每个格子的 frame、行列数、
/// 聚焦模式标记与内容外轮廓。iOS 以 point 为单位计算（density 恒为 1，不做 px 换算）。
struct CallGridGeometry {
    var frames: [CGRect] = []
    var columns: Int = 0
    var rows: Int = 0
    var isFocusMode: Bool = false
    var contentLeft: CGFloat = 0
    var contentTop: CGFloat = 0
    var contentRight: CGFloat = 0
    var contentBottom: CGFloat = 0
    var captionTop: CGFloat = 0
}

enum CallGridGeometryCalculator {

    private static let sideMargin: CGFloat = 24
    private static let designHeight: CGFloat = 852
    private static let topAnchorPt: CGFloat = 114
    private static let captionGap: CGFloat = 12

    static func calculate(
        containerWidth: CGFloat,
        containerHeight: CGFloat,
        screenWidth: CGFloat,
        screenHeight: CGFloat,
        participantCount: Int,
        focusedIndex: Int
    ) -> CallGridGeometry {
        let safeHeight = containerHeight > 0 ? containerHeight : screenHeight
        var geometry = CallGridGeometry()
        geometry.captionTop = 468 * safeHeight / designHeight
        guard participantCount > 0, containerWidth > 0, safeHeight > 0 else { return geometry }

        let focusMode = (0..<participantCount).contains(focusedIndex)
        let mosaic = mosaicFrames(count: participantCount, focusedIndex: focusMode ? focusedIndex : -1)
        guard let mosaicHeight = mosaic.map(\.maxY).max(), mosaicHeight > 0 else { return geometry }

        let topAnchor = topAnchorPt * safeHeight / designHeight
        let baseGridWidth = min(screenWidth, screenHeight) - sideMargin * 2
        let gridWidth = max(0, min(containerWidth, baseGridWidth, (safeHeight - topAnchor) / mosaicHeight))
        let xOffset = (containerWidth - gridWidth) / 2
        let frames = mosaic.map { frame in
            frameFromEdges(
                left: xOffset + frame.minX * gridWidth,
                top: topAnchor + frame.minY * gridWidth,
                right: xOffset + frame.maxX * gridWidth,
                bottom: topAnchor + frame.maxY * gridWidth)
        }

        geometry.frames = frames
        geometry.columns = participantCount == 1 ? 1 : (participantCount > 4 || focusMode ? 3 : 2)
        if participantCount > 4 {
            geometry.rows = (participantCount + 2) / 3 + (focusMode ? 1 : 0)
        } else {
            geometry.rows = participantCount > 2 || (participantCount == 2 && focusMode) ? 2 : 1
        }
        geometry.isFocusMode = focusMode
        geometry.contentLeft = frames.map(\.minX).min() ?? 0
        geometry.contentTop = frames.map(\.minY).min() ?? 0
        geometry.contentRight = frames.map(\.maxX).max() ?? 0
        geometry.contentBottom = frames.map(\.maxY).max() ?? 0
        geometry.captionTop = max(geometry.captionTop, geometry.contentBottom + captionGap)
        return geometry
    }

    private static func mosaicFrames(count: Int, focusedIndex: Int) -> [CGRect] {
        if count == 1 { return [square(0, 0, 1)] }

        let third: CGFloat = 1.0 / 3
        if count <= 4 {
            if focusedIndex >= 0 {
                return (0..<count).map { index in
                    let smallSlot = index < focusedIndex ? index : index - 1
                    return index == focusedIndex ? square(0, 0, 1) : square(CGFloat(smallSlot) * third, 1, third)
                }
            }
            let firstY: CGFloat = count == 2 ? 1.0 / 5 : 0
            return (0..<count).map { index in
                let x: CGFloat = count == 3 && index == 2 ? 0.25 : CGFloat(index % 2) * 0.5
                return square(x, firstY + CGFloat(index / 2) * 0.5, 0.5)
            }
        }

        var frames: [CGRect] = []
        var y: CGFloat = 0
        for start in stride(from: 0, to: count, by: 3) {
            let focusSlot = focusedIndex - start
            let focusedRow = (0..<3).contains(focusSlot)
            for slot in 0..<min(3, count - start) {
                if !focusedRow {
                    frames.append(square(CGFloat(slot) * third, y, third))
                } else if slot == focusSlot {
                    frames.append(square(focusSlot == 0 ? 0 : third, y, 2 * third))
                } else {
                    let smallSlot = slot < focusSlot ? slot : slot - 1
                    frames.append(square(focusSlot == 0 ? 2 * third : 0, y + CGFloat(smallSlot) * third, third))
                }
            }
            y += focusedRow ? 2 * third : third
        }
        return frames
    }

    private static func square(_ x: CGFloat, _ y: CGFloat, _ side: CGFloat) -> CGRect {
        return CGRect(x: x, y: y, width: side, height: side)
    }

    private static func frameFromEdges(left: CGFloat, top: CGFloat, right: CGFloat, bottom: CGFloat) -> CGRect {
        let l = (left + 0.000001).rounded()
        let t = (top + 0.000001).rounded()
        let r = (right + 0.000001).rounded()
        let b = (bottom + 0.000001).rounded()
        return CGRect(x: l, y: t, width: r - l, height: b - t)
    }
}
