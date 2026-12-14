import UIKit

/// uniapp 侧自建的通话控制面板原生容器（替换原 nvue `CallControlPanel`，解决 nvue 过渡掉帧）。
///
/// 职责边界：只做「容器 + 渲染 + 原生动画」，不含任何业务逻辑。
/// 由上层（nvue 适配壳）通过 `setPanelData` 下发整块布局数据（模式 / 行 / 按钮图标+文案+状态），
/// 原生据此构建按钮并以原生动画完成：沉浸态进出（滑出淡出）、收起↔展开、单排↔双排、按钮点按反馈。
/// 按钮点击经 `onButtonTap(key)` 回传，空隙点击经 `onSurfaceTap()` 回传，业务动作仍由上层执行。
public class CallControlView: UIView, UIGestureRecognizerDelegate {

    private let contentView = UIView()
    private let backgroundPanel = UIView()

    private var rows: [PanelRow] = []
    private var showBackground = false
    private var mode = "expanded"
    private var cells: [String: ControlCell] = [:]

    private var onButtonTap: ((String) -> Void)?
    private var onSurfaceTap: (() -> Void)?
    private var onInsetChange: ((Double) -> Void)?
    private var lastReportedInset: CGFloat = -1

    private enum Size {
        static let base: CGFloat = 750
    }

    // MARK: - Init

    public override init(frame: CGRect = .zero) {
        super.init(frame: frame)
        setupView()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupView()
    }

    private func setupView() {
        backgroundColor = .clear
        backgroundPanel.backgroundColor = UIColor(white: 1.0, alpha: 0.08)
        backgroundPanel.isHidden = true
        backgroundPanel.isUserInteractionEnabled = false
        addSubview(backgroundPanel)
        addSubview(contentView)
        let tap = UITapGestureRecognizer(target: self, action: #selector(handleSurfaceTap))
        tap.delegate = self
        addGestureRecognizer(tap)
    }

    /// 空隙点击手势不拦截落在按钮 cell 上的触摸，保证按钮自身的点按反馈与回调不受影响。
    public func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        var view = touch.view
        while let current = view {
            if current is ControlCell { return false }
            view = current.superview
        }
        return true
    }

    // MARK: - Public setters（uniapp 组件调用）

    public func setButtonTapListener(_ listener: @escaping (String) -> Void) {
        onButtonTap = listener
    }

    public func setSurfaceTapListener(_ listener: @escaping () -> Void) {
        onSurfaceTap = listener
    }

    /// 原生实际使用的底部安全区（逻辑 pt）。宿主据此给面板容器预留等高，避免字幕等浮层与按钮重叠。
    public func setInsetChangeListener(_ listener: @escaping (Double) -> Void) {
        onInsetChange = listener
        lastReportedInset = -1
        reportBottomInset()
    }

    private func reportBottomInset() {
        guard bounds.width > 0 else { return }
        let inset = safeAreaInsets.bottom
        if abs(inset - lastReportedInset) < 0.5 { return }
        lastReportedInset = inset
        onInsetChange?(Double(inset))
    }

    public override func safeAreaInsetsDidChange() {
        super.safeAreaInsetsDidChange()
        reportBottomInset()
        setNeedsLayout()
    }

    public func setPanelData(_ data: Any) {
        guard let json = data as? String, !json.isEmpty,
              let bytes = json.data(using: .utf8),
              let root = (try? JSONSerialization.jsonObject(with: bytes)) as? [String: Any] else {
            return
        }
        mode = (root["mode"] as? String) ?? "expanded"
        showBackground = (root["background"] as? Bool) ?? false
        rows = parseRows(root["rows"])
        reconcile()
    }

    // MARK: - Interaction

    @objc private func handleSurfaceTap() {
        onSurfaceTap?()
    }

    // MARK: - Reconcile + Animate

    private func reconcile() {
        // 沉浸态隐藏：保留当前按钮，靠 contentView 整体滑出 + 淡出（见 layoutContent），不销毁以便返回时淡入
        let building = mode != "hidden"
        if building {
            for row in rows {
                for item in row.items {
                    let cell = cells[item.key] ?? makeCell(item)
                    if cells[item.key] == nil {
                        cell.alpha = 0
                        contentView.addSubview(cell)
                        cells[item.key] = cell
                    }
                    cell.configure(item)
                    cell.onTap = { [weak self] key in self?.onButtonTap?(key) }
                }
            }
        }

        let desiredKeys: Set<String> = building
            ? Set(rows.flatMap { $0.items.map { $0.key } })
            : Set(cells.keys)
        let removedKeys = cells.keys.filter { !desiredKeys.contains($0) }

        backgroundPanel.isHidden = !showBackground || mode == "hidden"

        setNeedsLayout()
        UIView.animate(withDuration: 0.26, delay: 0, options: [.curveEaseInOut], animations: {
            self.layoutIfNeeded()
            self.layoutContent()
            for key in desiredKeys { self.cells[key]?.alpha = 1 }
            for key in removedKeys { self.cells[key]?.alpha = 0 }
        }, completion: { _ in
            for key in removedKeys {
                self.cells[key]?.removeFromSuperview()
                self.cells.removeValue(forKey: key)
            }
        })
    }

    // MARK: - Layout

    public override func layoutSubviews() {
        super.layoutSubviews()
        layoutContent()
        reportBottomInset()
    }

    private func rpx(_ value: CGFloat) -> CGFloat {
        guard bounds.width > 0 else { return value }
        return bounds.width / Size.base * value
    }

    private func layoutContent() {
        guard bounds.width > 0 else { return }
        // contentView 用 bounds + center 定位（与 transform 不冲突），覆盖整个容器，cell 坐标即容器坐标
        contentView.bounds = CGRect(origin: .zero, size: bounds.size)
        contentView.center = CGPoint(x: bounds.midX, y: bounds.midY)

        let safeBottom = safeAreaInsets.bottom
        let paddingBottom = rpx(48) + safeBottom
        let paddingTop = rpx(28)

        let visibleRows = mode == "hidden" ? [] : rows
        var rowHeights: [CGFloat] = []
        for row in visibleRows {
            rowHeights.append(rowHeight(row))
        }
        let gap = rpx(52)
        var blockHeight: CGFloat = 0
        for (index, height) in rowHeights.enumerated() {
            blockHeight += height
            if index < rowHeights.count - 1 { blockHeight += gap }
        }

        let translateY: CGFloat = mode == "hidden" ? rpx(60) : 0
        contentView.transform = CGAffineTransform(translationX: 0, y: translateY)
        contentView.alpha = mode == "hidden" ? 0 : 1

        let blockTop = bounds.height - paddingBottom - blockHeight
        var yTop = blockTop
        for (index, row) in visibleRows.enumerated() {
            layoutRow(row, yTop: yTop)
            yTop += rowHeights[index] + gap
        }

        if visibleRows.isEmpty {
            backgroundPanel.frame = .zero
        } else {
            let bgTop = max(0, blockTop - paddingTop)
            backgroundPanel.frame = CGRect(x: 0, y: bgTop, width: bounds.width, height: bounds.height - bgTop)
            backgroundPanel.layer.cornerRadius = rpx(44)
            backgroundPanel.layer.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner]
        }
    }

    private func rowHeight(_ row: PanelRow) -> CGFloat {
        switch row.kind {
        case "primary":
            let hasLabel = row.items.contains { $0.showLabel }
            return rpx(116) + (hasLabel ? rpx(20) + rpx(34) : 0)
        case "secondary":
            return rpx(104)
        default:
            return rpx(92)
        }
    }

    private func layoutRow(_ row: PanelRow, yTop: CGFloat) {
        let items = row.items
        guard !items.isEmpty else { return }
        let diameter = buttonDiameter(row.kind)
        let height = rowHeight(row)

        if row.kind == "mini", let first = items.first, first.arrow {
            let sidePad = rpx(20)
            let arrowSlot = rpx(56)
            cells[first.key]?.frame = CGRect(x: sidePad, y: yTop, width: arrowSlot, height: height)
            let rest = Array(items.dropFirst())
            let startX = sidePad + arrowSlot
            let usable = bounds.width - startX - sidePad
            let slot = rest.isEmpty ? usable : usable / CGFloat(rest.count)
            for (index, item) in rest.enumerated() {
                let centerX = startX + slot * (CGFloat(index) + 0.5)
                cells[item.key]?.frame = CGRect(x: centerX - diameter / 2, y: yTop, width: diameter, height: height)
            }
            return
        }

        let slot = bounds.width / CGFloat(items.count)
        for (index, item) in items.enumerated() {
            let centerX = slot * (CGFloat(index) + 0.5)
            let cellWidth = max(diameter, rpx(144))
            cells[item.key]?.frame = CGRect(x: centerX - cellWidth / 2, y: yTop, width: cellWidth, height: height)
        }
    }

    private func buttonDiameter(_ kind: String) -> CGFloat {
        switch kind {
        case "primary": return rpx(116)
        case "secondary": return rpx(104)
        default: return rpx(92)
        }
    }

    // MARK: - Cell factory

    private func makeCell(_ item: PanelItem) -> ControlCell {
        let cell = ControlCell()
        cell.rpxProvider = { [weak self] value in self?.rpx(value) ?? value }
        return cell
    }

    // MARK: - Parse

    private func parseRows(_ raw: Any?) -> [PanelRow] {
        guard let list = raw as? [[String: Any]] else { return [] }
        return list.map { dict in
            let kind = (dict["kind"] as? String) ?? "primary"
            let items = (dict["items"] as? [[String: Any]]) ?? []
            return PanelRow(kind: kind, items: items.map { parseItem($0) })
        }
    }

    private func parseItem(_ dict: [String: Any]) -> PanelItem {
        PanelItem(
            key: (dict["key"] as? String) ?? "",
            icon: (dict["icon"] as? String) ?? "",
            label: (dict["label"] as? String) ?? "",
            state: (dict["state"] as? String) ?? "off",
            showLabel: (dict["showLabel"] as? Bool) ?? false,
            arrow: (dict["arrow"] as? Bool) ?? false
        )
    }
}

// MARK: - Models

private struct PanelRow {
    let kind: String
    let items: [PanelItem]
}

private struct PanelItem {
    let key: String
    let icon: String
    let label: String
    let state: String
    let showLabel: Bool
    let arrow: Bool
}

// MARK: - ControlCell

/// 单个控制按钮：圆形底 + 图标（或 chevron）+ 可选文案，自带原生点按反馈。
private final class ControlCell: UIView {

    private let circle = UIView()
    private let iconView = UIImageView()
    private let arrowLayer = CAShapeLayer()
    private let titleLabel = UILabel()

    private var item: PanelItem?
    var onTap: ((String) -> Void)?
    var rpxProvider: ((CGFloat) -> CGFloat)?

    override init(frame: CGRect = .zero) {
        super.init(frame: frame)
        backgroundColor = .clear
        isUserInteractionEnabled = true
        circle.clipsToBounds = true
        circle.isUserInteractionEnabled = false
        addSubview(circle)

        iconView.contentMode = .scaleAspectFit
        circle.addSubview(iconView)

        let tap = UITapGestureRecognizer(target: self, action: #selector(handleTap))
        addGestureRecognizer(tap)

        // 收起态「展开」手柄：用矢量 chevron（朝上）替代文字字形，线帽/拐角 round，透明底、白色，
        // 对齐设计稿 `chev` path（m1 1 3 3.5L1 8 旋转 -90°），避免字形在两端渲染方向/粗细不一致。
        arrowLayer.fillColor = UIColor.clear.cgColor
        arrowLayer.strokeColor = UIColor(white: 1.0, alpha: 0.9).cgColor
        arrowLayer.lineCap = .round
        arrowLayer.lineJoin = .round
        arrowLayer.isHidden = true
        layer.addSublayer(arrowLayer)

        titleLabel.textColor = UIColor(white: 1.0, alpha: 0.9)
        titleLabel.textAlignment = .center
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.numberOfLines = 1
        addSubview(titleLabel)
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
    }

    private func rpx(_ value: CGFloat) -> CGFloat {
        rpxProvider?(value) ?? value
    }

    func configure(_ item: PanelItem) {
        self.item = item
        if item.arrow {
            circle.isHidden = true
            iconView.isHidden = true
            titleLabel.isHidden = true
            arrowLayer.isHidden = false
            setNeedsLayout()
            return
        }
        arrowLayer.isHidden = true
        // spacer：只占一个等宽格子保持其余按钮的位置，不画底、不画图标、不可点
        let isSpacer = item.state == "spacer"
        isUserInteractionEnabled = !isSpacer
        circle.isHidden = isSpacer
        iconView.isHidden = isSpacer
        titleLabel.isHidden = true
        if isSpacer {
            setNeedsLayout()
            return
        }

        let newColor = backgroundColor(for: item.state)
        if circle.backgroundColor != newColor {
            UIView.transition(with: circle, duration: 0.2, options: [.transitionCrossDissolve], animations: {
                self.circle.backgroundColor = newColor
            })
        }

        if let image = CallImageLoader.loadLocalFile(item.icon) {
            UIView.transition(with: iconView, duration: 0.2, options: [.transitionCrossDissolve], animations: {
                self.iconView.image = image
            })
        } else {
            iconView.image = nil
        }

        titleLabel.isHidden = !item.showLabel
        titleLabel.text = item.showLabel ? item.label : ""
        titleLabel.font = .systemFont(ofSize: rpx(26))
        setNeedsLayout()
    }

    private func backgroundColor(for state: String) -> UIColor {
        switch state {
        case "on": return UIColor.white
        case "hangup": return UIColor(red: 0xED / 255.0, green: 0x46 / 255.0, blue: 0x51 / 255.0, alpha: 1.0)
        default: return UIColor(white: 1.0, alpha: 0.2)
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard let item = item else { return }
        if item.arrow {
            // 朝上 chevron：两条等长斜线在顶点相交（∧）。半宽/半高按 rpx 缩放，居中于 cell。
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            arrowLayer.frame = bounds
            let cx = bounds.midX
            let cy = bounds.midY
            // 对齐设计稿：箭头外框约 29×15rpx（半宽 11.5 / 半高 4.5 / 线宽 6），比圆按钮(92rpx)小得多、偏扁
            let halfW = rpx(11.5)
            let halfH = rpx(4.5)
            let path = UIBezierPath()
            path.move(to: CGPoint(x: cx - halfW, y: cy + halfH))
            path.addLine(to: CGPoint(x: cx, y: cy - halfH))
            path.addLine(to: CGPoint(x: cx + halfW, y: cy + halfH))
            arrowLayer.path = path.cgPath
            arrowLayer.lineWidth = rpx(6)
            CATransaction.commit()
            return
        }
        let diameter = item.showLabel ? circleDiameterPrimary() : circleDiameterCompact()
        let circleX = (bounds.width - diameter) / 2
        circle.frame = CGRect(x: circleX, y: 0, width: diameter, height: diameter)
        circle.layer.cornerRadius = diameter / 2

        let iconSize = iconSizeFor(item, diameter: diameter)
        iconView.frame = CGRect(
            x: (diameter - iconSize) / 2,
            y: (diameter - iconSize) / 2,
            width: iconSize, height: iconSize)

        if item.showLabel {
            titleLabel.frame = CGRect(
                x: 0, y: circle.frame.maxY + rpx(20),
                width: bounds.width, height: rpx(34))
        }
    }

    private func circleDiameterPrimary() -> CGFloat { rpx(116) }

    private func circleDiameterCompact() -> CGFloat {
        bounds.height >= rpx(104) ? rpx(104) : rpx(92)
    }

    private func iconSizeFor(_ item: PanelItem, diameter: CGFloat) -> CGFloat {
        if item.state == "hangup" {
            return diameter >= rpx(116) ? rpx(100) : rpx(92)
        }
        return diameter >= rpx(116) ? rpx(52) : rpx(44)
    }

    // MARK: - Press feedback

    @objc private func handleTap() {
        guard let key = item?.key, !key.isEmpty else { return }
        playPressFeedback()
        onTap?(key)
    }

    private func playPressFeedback() {
        layer.removeAllAnimations()
        alpha = 0.6
        transform = CGAffineTransform(scaleX: 0.92, y: 0.92)
        UIView.animate(withDuration: 0.16, delay: 0, options: [.allowUserInteraction, .beginFromCurrentState], animations: {
            self.alpha = 1.0
            self.transform = .identity
        })
    }
}
