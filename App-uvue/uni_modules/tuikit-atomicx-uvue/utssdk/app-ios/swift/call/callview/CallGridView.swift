import UIKit

/// 多人栅格容器（对齐 Android `CallGridView`）。
///
/// - 背景两层兜底（对齐设计稿 §6.46「没有画面时背景 = 头像放大模糊」，与 Android `CallGridView` 对齐）：
///   · 头像高斯模糊底（backgroundImageView）：取本人头像（设计稿 --blur-self）模糊 + 深色遮罩，
///     与 `CallFloatView` 同套；格子铺满时被盖住，仅在空隙/等待/无画面时露出。
///   · 深蓝灰渐变底（--bg-dark：#1D222A → #0E0F13）：模糊图未就绪/无头像时的二级兜底；
///     uniapp nvue 宿主不提供页面渐变，留透明会透出纯黑。
/// - self 占首格，聚焦格保持首位
/// - 点击规则：2..4 人点非首格移动置顶并聚焦，点首格切换聚焦；其余点击切换该格聚焦
/// - 新聚焦格 zoom-pop 反馈；成员增删 fade/scale 过渡
/// - 点击格子空隙触发 `onViewTap`（驱动宿主切换控制栏显隐）
final class CallGridView: UIView {

    private let logger = CallViewLogger.getLogger("CallGridView")
    private let gradientLayer = CAGradientLayer()
    private let backgroundImageView = UIImageView()
    private let gridLayout = CallGridLayout()

    private enum Const {
        // 对齐设计稿 general/theme.css：无画面底色 #1D222A → --bg-dark #0E0F13（180deg 渐变）
        static let bgTop = UIColor(red: 0x1D / 255.0, green: 0x22 / 255.0, blue: 0x2A / 255.0, alpha: 1)
        static let bgBottom = UIColor(red: 0x0E / 255.0, green: 0x0F / 255.0, blue: 0x13 / 255.0, alpha: 1)
    }

    private var participants: [CallParticipantView] = []
    private var firstSlotUserId = ""
    private var focusedUserId = ""

    var onViewTap: (() -> Void)?

    /// 字幕区上沿变化回调（逻辑点）：由 `CallGridLayout` 几何更新驱动，上抛给宿主让字幕区高度跟随画面。
    var onCaptionTopChanged: ((CGFloat) -> Void)?
    private var lastCaptionTop: CGFloat = -1

    private var avatarPath: [String: String] = [:]
    private var networkQualityIconPath: [CallNetQuality: String] = [:]
    private var waitingAnimationPath = ""
    private var volumeLevelIconPath: [CallMicVolumeLevel: String] = [:]

    private var participantsToken: UUID?
    private let store = CallStateStore.shared

    override init(frame: CGRect = .zero) {
        super.init(frame: frame)
        backgroundColor = .clear
        store.ensureStarted()
        gradientLayer.colors = [Const.bgTop.cgColor, Const.bgBottom.cgColor]
        gradientLayer.startPoint = CGPoint(x: 0.5, y: 0)
        gradientLayer.endPoint = CGPoint(x: 0.5, y: 1)
        layer.insertSublayer(gradientLayer, at: 0)
        backgroundImageView.contentMode = .scaleAspectFill
        backgroundImageView.clipsToBounds = true
        addSubview(backgroundImageView)
        addSubview(gridLayout)
        gridLayout.onGeometryChanged = { [weak self] layout in
            guard let self = self else { return }
            let top = layout.captionTop
            if abs(top - self.lastCaptionTop) < 0.5 { return }
            self.lastCaptionTop = top
            self.onCaptionTopChanged?(top)
        }
        let tap = UITapGestureRecognizer(target: self, action: #selector(handleTap(_:)))
        addGestureRecognizer(tap)
        seedParticipants()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
    }

    func markParticipantViewsReparenting() {
        participants.forEach { $0.isReparenting = true }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        gradientLayer.frame = bounds
        CATransaction.commit()
        backgroundImageView.frame = bounds
        gridLayout.frame = bounds
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil {
            setBackgroundBlur()
            participantsToken = store.allParticipants.observe { [weak self] participants in
                guard let self = self else { return }
                let ordered = self.buildOrderedIds(participants.map { ($0.id, $0.status) })
                self.applyParticipantOrder(ordered)
            }
        } else {
            store.allParticipants.remove(participantsToken)
            participantsToken = nil
        }
    }

    // MARK: - Tap routing

    @objc private func handleTap(_ gesture: UITapGestureRecognizer) {
        let point = gesture.location(in: gridLayout)
        if gridLayout.containsParticipant(at: point) {
            for participant in participants where !participant.isHidden {
                if participant.frame.contains(point) {
                    handleTapOnParticipant(participant.getParticipantId())
                    return
                }
            }
        }
        onViewTap?()
    }

    // MARK: - Ordering

    private func seedParticipants() {
        let pairs = store.allParticipants.value.map { ($0.id, $0.status) }
        let seed: [(String, CallMemberStatus)]
        if !pairs.isEmpty {
            seed = pairs
        } else {
            let call = store.activeCall.value
            seed = ([call.inviterId] + call.inviteeIds)
                .filter { !$0.isEmpty }
                .map { ($0, CallMemberStatus.waiting) }
        }
        applyParticipantOrder(buildOrderedIds(seed))
    }

    private func buildOrderedIds(_ idStatusPairs: [(String, CallMemberStatus)]) -> [String] {
        let selfId = store.selfInfo.value.id
        let active = idStatusPairs.filter { $0.1 != .none }.map { $0.0 }
        if active.isEmpty {
            firstSlotUserId = ""
            focusedUserId = ""
            return []
        }
        if !firstSlotUserId.isEmpty && !active.contains(firstSlotUserId) {
            firstSlotUserId = ""
        }
        if !focusedUserId.isEmpty && !active.contains(focusedUserId) {
            focusedUserId = ""
        }
        if !firstSlotUserId.isEmpty {
            return [firstSlotUserId] + active.filter { $0 != firstSlotUserId }
        }
        let ordered: [String]
        if !selfId.isEmpty && active.contains(selfId) {
            ordered = [selfId] + active.filter { $0 != selfId }
        } else {
            ordered = active
        }
        firstSlotUserId = ordered.first ?? ""
        return ordered
    }

    private func applyParticipantOrder(_ orderedIds: [String]) {
        let currentIds = participants.map { $0.getParticipantId() }
        if currentIds == orderedIds { return }

        let leaving = participants.filter { !orderedIds.contains($0.getParticipantId()) }
        var reordered: [CallParticipantView] = []
        for id in orderedIds {
            if let existing = participants.first(where: { $0.getParticipantId() == id }) {
                reordered.append(existing)
            } else {
                logger.info("add new participant=\(id)")
                let created = createParticipantView(id)
                reordered.append(created)
                gridLayout.addSubview(created)
                animateIn(created)
            }
        }
        participants = reordered

        for view in leaving {
            logger.info("remove participant=\(view.getParticipantId())")
            animateOutAndRemove(view)
        }

        gridLayout.submitOrder(participants)
        syncFocusIndex(animated: false, previousFocused: focusedUserId)
        beginGridTransition()
    }

    private func createParticipantView(_ id: String) -> CallParticipantView {
        let view = CallParticipantView(participantId: id)
        view.setGridCell(true)
        view.setParticipantsAvatarLayoutParams(isShow: true, width: -1, height: -1, round: 0)
        view.setParticipantsAvatar(avatarPath)
        view.setVolumeLevelIcons(volumeLevelIconPath)
        view.setNetworkQualityIcons(networkQualityIconPath)
        view.setWaitingAnimation(waitingAnimationPath)
        return view
    }

    private func handleTapOnParticipant(_ id: String) {
        guard let index = participants.firstIndex(where: { $0.getParticipantId() == id }) else { return }
        let count = participants.count
        let previousFocused = focusedUserId
        if count >= 2 && count <= 4 {
            if index == 0 {
                focusedUserId = previousFocused == id ? "" : id
            } else {
                firstSlotUserId = id
                focusedUserId = id
                let mover = participants.remove(at: index)
                participants.insert(mover, at: 0)
                gridLayout.submitOrder(participants)
            }
        } else {
            focusedUserId = previousFocused == id ? "" : id
        }
        syncFocusIndex(animated: true, previousFocused: previousFocused)
    }

    private func syncFocusIndex(animated: Bool, previousFocused: String?) {
        let targetIndex = participants.firstIndex(where: { $0.getParticipantId() == focusedUserId }) ?? -1
        let newIndex = targetIndex >= 0 ? targetIndex : CallGridLayout.defaultIndex
        let changed = gridLayout.showLargeViewIndex != newIndex
        gridLayout.showLargeViewIndex = newIndex
        if animated && changed {
            beginGridTransition()
        }
        if targetIndex >= 0, let previous = previousFocused, previous != focusedUserId {
            playZoomPop(targetIndex)
        }
    }

    private func playZoomPop(_ cellIndex: Int) {
        guard cellIndex < participants.count else { return }
        let targetUserId = participants[cellIndex].getParticipantId()
        DispatchQueue.main.async {
            guard let cell = self.participants.first(where: { $0.getParticipantId() == targetUserId }) else { return }
            cell.layer.removeAllAnimations()
            cell.transform = CGAffineTransform(scaleX: 0.88, y: 0.88)
            cell.alpha = 0.6
            UIView.animate(withDuration: 0.18, delay: 0, options: [.curveEaseOut], animations: {
                cell.transform = .identity
                cell.alpha = 1
            })
        }
    }

    private func animateIn(_ view: UIView) {
        view.alpha = 0
        view.transform = CGAffineTransform(scaleX: 0.5, y: 0.5)
        UIView.animate(withDuration: 0.25) {
            view.alpha = 1
            view.transform = .identity
        }
    }

    private func animateOutAndRemove(_ view: UIView) {
        UIView.animate(withDuration: 0.25, animations: {
            view.alpha = 0
            view.transform = CGAffineTransform(scaleX: 0.5, y: 0.5)
        }, completion: { _ in
            view.removeFromSuperview()
            view.transform = .identity
            view.alpha = 1
        })
    }

    private func beginGridTransition() {
        gridLayout.setNeedsLayout()
        UIView.animate(withDuration: 0.25) {
            self.gridLayout.layoutIfNeeded()
        }
    }

    // MARK: - Background

    /// 宿主把被控制面板遮挡区域的点击坐标转发进来（见 `CallRenderView.dispatchTapAt`），
    /// 复用与 `handleTap` 相同的命中逻辑：命中参与者格子→聚焦切换，命中空隙→`onViewTap`。
    func dispatchTap(at point: CGPoint) {
        let p = convert(point, to: gridLayout)
        if gridLayout.containsParticipant(at: p) {
            for participant in participants where !participant.isHidden {
                if participant.frame.contains(p) {
                    handleTapOnParticipant(participant.getParticipantId())
                    return
                }
            }
        }
        onViewTap?()
    }

    /// 多人场景背景底：取本人头像（设计稿 --blur-self）做高斯模糊 + 深色遮罩，与 `CallFloatView` 同套。
    /// 无 avatarURL 时回退默认头像；`CallBackgroundBlur` 内部再失败只打遮罩，此时自然露出渐变兜底。
    private func setBackgroundBlur() {
        let selfInfo = store.selfInfo.value
        let faceUrl = selfInfo.avatarURL
        if selfInfo.id.isEmpty || faceUrl.isEmpty {
            CallBackgroundBlur.loadBackgroundWithBlur(backgroundImageView, image: CallViewAssets.defaultAvatarImage)
            return
        }
        CallImageLoader.loadToFile(faceUrl) { [weak self] path in
            guard let self = self else { return }
            CallBackgroundBlur.loadBackgroundWithBlur(self.backgroundImageView, avatarPath: path)
        }
    }

    // MARK: - Public setters

    func setParticipantsAvatar(_ avatars: [String: String]) {
        avatarPath = avatars
        participants.forEach { $0.setParticipantsAvatar(avatars) }
    }

    func setWaitingAnimation(_ path: String) {
        waitingAnimationPath = path
        participants.forEach { $0.setWaitingAnimation(path) }
    }

    func setVolumeLevelIcons(_ icons: [CallMicVolumeLevel: String]) {
        volumeLevelIconPath = icons
        participants.forEach { $0.setVolumeLevelIcons(icons) }
    }

    func setNetworkQualityIcons(_ icons: [CallNetQuality: String]) {
        networkQualityIconPath = icons
        participants.forEach { $0.setNetworkQualityIcons(icons) }
    }
}
