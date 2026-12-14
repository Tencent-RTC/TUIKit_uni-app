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
    private static let singleRowBottomPt: CGFloat = 456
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
        let minimumCaptionTop = 468 * safeHeight / designHeight
        if participantCount <= 0 || containerWidth <= 0 || safeHeight <= 0 {
            var geometry = CallGridGeometry()
            geometry.captionTop = minimumCaptionTop
            return geometry
        }

        let topAnchor = topAnchorPt * safeHeight / designHeight
        let singleRowBottomAnchor = singleRowBottomPt * safeHeight / designHeight
        let focusMode = focusedIndex >= 0 && focusedIndex < participantCount
        let columns = focusMode ? focusColumns(participantCount) : matrixColumns(participantCount)
        let rows = focusMode ? 2 : Int(ceil(CGFloat(participantCount) / CGFloat(columns)))
        let baseGridWidth = min(screenWidth, screenHeight) - sideMargin * 2
        let availableHeight = max(0, safeHeight - topAnchor)
        let heightLimitedWidth: CGFloat = focusMode
            ? availableHeight / (1 + 1 / CGFloat(columns))
            : availableHeight * CGFloat(columns) / CGFloat(rows)
        let gridWidth = max(0, min(baseGridWidth, heightLimitedWidth))
        let xOffset = (containerWidth - gridWidth) / 2

        let frames: [CGRect] = focusMode
            ? focusFrames(count: participantCount, focusedIndex: focusedIndex, gridWidth: gridWidth, xOffset: xOffset, topAnchor: topAnchor)
            : matrixFrames(count: participantCount, gridWidth: gridWidth, xOffset: xOffset, topAnchor: topAnchor, singleRowBottomAnchor: singleRowBottomAnchor, containerHeight: safeHeight)

        let left = frames.map { $0.minX }.min() ?? 0
        let top = frames.map { $0.minY }.min() ?? 0
        let right = frames.map { $0.maxX }.max() ?? 0
        let bottom = frames.map { $0.maxY }.max() ?? 0
        let captionTop = max(minimumCaptionTop, bottom + captionGap)

        var geometry = CallGridGeometry()
        geometry.frames = frames
        geometry.columns = columns
        geometry.rows = rows
        geometry.isFocusMode = focusMode
        geometry.contentLeft = left
        geometry.contentTop = top
        geometry.contentRight = right
        geometry.contentBottom = bottom
        geometry.captionTop = captionTop
        return geometry
    }

    private static func matrixFrames(
        count: Int, gridWidth: CGFloat, xOffset: CGFloat, topAnchor: CGFloat,
        singleRowBottomAnchor: CGFloat, containerHeight: CGFloat
    ) -> [CGRect] {
        let columns = matrixColumns(count)
        let rows = Int(ceil(CGFloat(count) / CGFloat(columns)))
        let cellSide = gridWidth / CGFloat(columns)
        let yStart: CGFloat
        if rows == 1 {
            let centered = (topAnchor + singleRowBottomAnchor - cellSide) / 2
            yStart = max(topAnchor, min(centered, containerHeight - cellSide))
        } else {
            yStart = topAnchor
        }
        return (0..<count).map { index in
            let row = index / columns
            let column = index % columns
            return frameFromEdges(
                left: xOffset + CGFloat(column) * cellSide,
                top: yStart + CGFloat(row) * cellSide,
                right: xOffset + CGFloat(column + 1) * cellSide,
                bottom: yStart + CGFloat(row + 1) * cellSide)
        }
    }

    private static func focusFrames(
        count: Int, focusedIndex: Int, gridWidth: CGFloat, xOffset: CGFloat, topAnchor: CGFloat
    ) -> [CGRect] {
        let smallColumns = focusColumns(count)
        let smallSide = gridWidth / CGFloat(smallColumns)
        var smallPosition = 0
        return (0..<count).map { index in
            if index == focusedIndex {
                return frameFromEdges(
                    left: xOffset, top: topAnchor,
                    right: xOffset + gridWidth, bottom: topAnchor + gridWidth)
            }
            let position = smallPosition
            smallPosition += 1
            return frameFromEdges(
                left: xOffset + CGFloat(position) * smallSide,
                top: topAnchor + gridWidth,
                right: xOffset + CGFloat(position + 1) * smallSide,
                bottom: topAnchor + gridWidth + smallSide)
        }
    }

    private static func frameFromEdges(left: CGFloat, top: CGFloat, right: CGFloat, bottom: CGFloat) -> CGRect {
        let l = left.rounded()
        let t = top.rounded()
        let r = right.rounded()
        let b = bottom.rounded()
        return CGRect(x: l, y: t, width: r - l, height: b - t)
    }

    private static func matrixColumns(_ count: Int) -> Int {
        switch count {
        case 1: return 1
        case 2: return 2
        case 3: return 3
        case 4: return 2
        default: return 3
        }
    }

    private static func focusColumns(_ count: Int) -> Int {
        return count <= 5 ? 4 : count - 1
    }
}
