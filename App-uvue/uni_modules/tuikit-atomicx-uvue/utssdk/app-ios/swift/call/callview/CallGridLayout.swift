import UIKit

/// 参与者栅格布局（对齐 Android `CallGridLayout`）。
///
/// 格子为正方形、紧密排布，仅内容外轮廓四角做圆角裁剪；聚焦模式下首格放大、其余缩至底部一行。
/// 显示顺序由 `submitOrder` 显式提供，与子视图添加顺序解耦，便于复用视频视图。
final class CallGridLayout: UIView {

    static let defaultIndex = -99
    private static let cornerRadius: CGFloat = 12

    var showLargeViewIndex: Int = CallGridLayout.defaultIndex {
        didSet {
            if oldValue != showLargeViewIndex { setNeedsLayout() }
        }
    }

    var onGeometryChanged: ((CallGridLayout) -> Void)?

    private(set) var contentFrame: CGRect = .zero

    /// 字幕区上沿（逻辑点，相对本布局顶部），随画面下沿动态变化；对齐设计稿 `--cap-top`。
    private(set) var captionTop: CGFloat = 0

    private var orderedChildren: [UIView] = []
    private var hasExplicitOrder = false
    private var geometry = CallGridGeometry()

    func submitOrder(_ ordered: [UIView]) {
        hasExplicitOrder = true
        orderedChildren = ordered
        setNeedsLayout()
    }

    private func orderedViews() -> [UIView] {
        if hasExplicitOrder { return orderedChildren }
        return subviews
    }

    /// 命中测试：点是否落在任一可见参与者格子内（对齐 Android `containsParticipantAt`）。
    func containsParticipant(at point: CGPoint) -> Bool {
        let cells = orderedViews()
        for (index, frame) in geometry.frames.enumerated() where index < cells.count {
            if !cells[index].isHidden && frame.contains(point) {
                return true
            }
        }
        return false
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let cells = orderedViews()
        let screen = UIScreen.main.bounds
        geometry = CallGridGeometryCalculator.calculate(
            containerWidth: bounds.width,
            containerHeight: bounds.height,
            screenWidth: screen.width,
            screenHeight: screen.height,
            participantCount: cells.count,
            focusedIndex: showLargeViewIndex)

        for (index, cell) in cells.enumerated() where index < geometry.frames.count {
            cell.frame = geometry.frames[index]
        }
        contentFrame = CGRect(
            x: geometry.contentLeft, y: geometry.contentTop,
            width: geometry.contentRight - geometry.contentLeft,
            height: geometry.contentBottom - geometry.contentTop)
        captionTop = geometry.captionTop
        applyCornerMasks(cells)
        onGeometryChanged?(self)
    }

    private func applyCornerMasks(_ cells: [UIView]) {
        if contentFrame.isEmpty { return }
        for (index, cell) in cells.enumerated() where index < geometry.frames.count {
            let frame = geometry.frames[index]
            var corners: UIRectCorner = []
            if near(frame.minX, contentFrame.minX) && near(frame.minY, contentFrame.minY) {
                corners.insert(.topLeft)
            }
            if near(frame.maxX, contentFrame.maxX) && near(frame.minY, contentFrame.minY) {
                corners.insert(.topRight)
            }
            if near(frame.minX, contentFrame.minX) && near(frame.maxY, contentFrame.maxY) {
                corners.insert(.bottomLeft)
            }
            if near(frame.maxX, contentFrame.maxX) && near(frame.maxY, contentFrame.maxY) {
                corners.insert(.bottomRight)
            }
            applyCorner(cell, corners: corners)
        }
    }

    private func applyCorner(_ cell: UIView, corners: UIRectCorner) {
        if corners.isEmpty {
            cell.layer.mask = nil
            return
        }
        let path = UIBezierPath(
            roundedRect: cell.bounds,
            byRoundingCorners: corners,
            cornerRadii: CGSize(width: Self.cornerRadius, height: Self.cornerRadius))
        let mask = CAShapeLayer()
        mask.path = path.cgPath
        cell.layer.mask = mask
    }

    private func near(_ a: CGFloat, _ b: CGFloat) -> Bool {
        return abs(a - b) < 1
    }
}
