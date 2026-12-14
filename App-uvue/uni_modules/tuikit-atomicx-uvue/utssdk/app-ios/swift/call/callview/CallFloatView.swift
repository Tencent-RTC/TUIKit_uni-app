import UIKit

/// 1v1 悬浮布局容器（对齐 Android `CallFloatView`）。
///
/// 视频通话大小窗切换 + 可拖拽小窗；语音通话展示头像+昵称+模糊背景。
/// 大窗/空白点击触发 `onViewTap`（驱动宿主切换控制栏显隐），小窗点击仅切换大小窗。
final class CallFloatView: UIView {

    private let bigVideoContainer = UIView()
    private let smallVideoContainer = UIView()
    private let backgroundImageView = UIImageView()
    private let avatarView = CallAvatarView()
    private let userNameLabel = UILabel()

    private var remoteVideoView: CallParticipantView?
    private var localVideoView: CallParticipantView?
    static var viewReversed = false

    private var isViewReversed: Bool {
        get { CallFloatView.viewReversed }
        set { CallFloatView.viewReversed = newValue }
    }
    private var avatarPath: [String: String] = [:]
    private var lastAvatarLayoutWidth: CGFloat = 0

    var onViewTap: (() -> Void)?

    private var cancellables: [() -> Void] = []
    private var isObserving = false
    private let store = CallStateStore.shared

    private enum Const {
        static let smallWidth: CGFloat = 120
        static let smallHeight: CGFloat = 180
        static let smallMarginTop: CGFloat = 100
        static let smallMarginEnd: CGFloat = 20
        static let avatarRound: CGFloat = 12
        static let avatarSize: CGFloat = 100
        static let smallCornerRadius: CGFloat = 12
        static let largeAvatarWidthRatio: CGFloat = 0.3
        static let smallAvatarWidthRatio: CGFloat = 0.64
    }

    override init(frame: CGRect = .zero) {
        super.init(frame: frame)
        store.ensureStarted()
        initView()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        initView()
    }

    // MARK: - Lifecycle

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil {
            setParticipantViews()
            setParticipantViewContainerByMediaType()
            setBackground()
            registerObserver()
        } else {
            teardown()
        }
    }

    private func registerObserver() {
        if isObserving { return }
        isObserving = true
        observeState(store.selfInfo) { [weak self] selfInfo in
            guard let self = self else { return }
            if self.store.activeCall.value.mediaType == .audio { return }
            if selfInfo.status == .accept && self.smallVideoContainer.isHidden {
                self.updateUserInfoView(show: false)
                self.setupSmallVideoView(self.localVideoView)
                self.setupBigVideoView(self.remoteVideoView)
                self.backgroundImageView.isHidden = true
            }
        }
        observeState(store.cameraStatus) { [weak self] status in
            guard let self = self else { return }
            if self.store.selfInfo.value.status == .accept { return }
            self.backgroundImageView.isHidden = status != .off
        }
        observeState(store.allParticipants) { [weak self] participants in
            guard let self = self else { return }
            let remoteId = self.remoteVideoView?.getParticipantId()
            for p in participants where p.id == remoteId {
                self.userNameLabel.text = p.name
                self.setNeedsLayout()
            }
        }
    }

    private func teardown() {
        if !isObserving { return }
        isObserving = false
        cancellables.forEach { $0() }
        cancellables.removeAll()
        remoteVideoView?.removeFromSuperview()
        localVideoView?.removeFromSuperview()
    }

    private func observeState<T: Equatable>(_ observable: CallObservable<T>, _ handler: @escaping (T) -> Void) {
        let token = observable.observe(handler)
        cancellables.append { [weak observable] in observable?.remove(token) }
    }

    // MARK: - Setup UI

    private func initView() {
        backgroundColor = .clear

        bigVideoContainer.isHidden = true
        addSubview(bigVideoContainer)

        backgroundImageView.contentMode = .scaleAspectFill
        backgroundImageView.clipsToBounds = true
        backgroundImageView.isHidden = true
        addSubview(backgroundImageView)

        avatarView.isHidden = true
        avatarView.round = Const.avatarRound
        addSubview(avatarView)

        userNameLabel.isHidden = true
        userNameLabel.textColor = .white
        userNameLabel.font = .systemFont(ofSize: 18)
        userNameLabel.textAlignment = .center
        userNameLabel.lineBreakMode = .byTruncatingTail
        userNameLabel.numberOfLines = 1
        addSubview(userNameLabel)

        smallVideoContainer.isHidden = true
        smallVideoContainer.layer.cornerRadius = Const.smallCornerRadius
        smallVideoContainer.layer.masksToBounds = true
        addSubview(smallVideoContainer)
        let tap = UITapGestureRecognizer(target: self, action: #selector(handleSmallTap))
        smallVideoContainer.addGestureRecognizer(tap)

        let rootTap = UITapGestureRecognizer(target: self, action: #selector(handleRootTap))
        addGestureRecognizer(rootTap)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        bigVideoContainer.frame = bounds
        backgroundImageView.frame = bounds

        let guidelineY = bounds.height * 0.3
        avatarView.frame = CGRect(
            x: (bounds.width - Const.avatarSize) / 2,
            y: guidelineY,
            width: Const.avatarSize, height: Const.avatarSize)

        let nameHeight: CGFloat = 24
        userNameLabel.frame = CGRect(
            x: 0, y: avatarView.frame.maxY + 8, width: bounds.width, height: nameHeight)

        smallVideoContainer.frame = CGRect(
            x: bounds.width - Const.smallWidth - Const.smallMarginEnd,
            y: Const.smallMarginTop,
            width: Const.smallWidth, height: Const.smallHeight)
        remoteVideoView?.frame = (remoteVideoView?.superview?.bounds) ?? .zero
        localVideoView?.frame = (localVideoView?.superview?.bounds) ?? .zero

        if bounds.width > 0 && abs(bounds.width - lastAvatarLayoutWidth) > 0.5 {
            lastAvatarLayoutWidth = bounds.width
            updateParticipantAvatarLayoutParams()
        }
    }

    // MARK: - Participant views

    private func setParticipantViews() {
        let selfId = store.selfInfo.value.id
        let activeCall = store.activeCall.value
        let inviteeId = activeCall.inviteeIds.first
        let remoteParticipantId = store.allParticipants.value.first(where: { $0.id != selfId })?.id
            ?? (selfId == inviteeId ? activeCall.inviterId : (inviteeId ?? activeCall.inviterId))

        let local = CallParticipantView(participantId: selfId)
        local.setParticipantsAvatar(avatarPath)
        local.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        localVideoView = local

        let remote = CallParticipantView(participantId: remoteParticipantId)
        remote.setParticipantsAvatar(avatarPath)
        remote.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        remoteVideoView = remote
    }

    private func setParticipantViewContainerByMediaType() {
        let mediaType = store.activeCall.value.mediaType
        let selfStatus = store.selfInfo.value.status

        if mediaType == .audio {
            updateUserInfoView(show: true)
            bigVideoContainer.isHidden = true
            smallVideoContainer.isHidden = true
            return
        }

        bigVideoContainer.isHidden = false
        switch selfStatus {
        case .waiting:
            updateUserInfoView(show: true)
            smallVideoContainer.isHidden = true
            setupBigVideoView(localVideoView)
        case .accept:
            updateUserInfoView(show: false)
            smallVideoContainer.isHidden = false
            setupBigVideoView(remoteVideoView)
            setupSmallVideoView(localVideoView)
        case .none:
            break
        }
    }

    private func setupBigVideoView(_ view: CallParticipantView?) {
        guard let view = view else { return }
        view.removeFromSuperview()
        bigVideoContainer.subviews.forEach { $0.removeFromSuperview() }
        view.frame = bigVideoContainer.bounds
        bigVideoContainer.addSubview(view)
        updateParticipantAvatarLayoutParams()
    }

    private func setupSmallVideoView(_ view: CallParticipantView?) {
        guard let view = view else { return }
        view.removeFromSuperview()
        smallVideoContainer.subviews.forEach { $0.removeFromSuperview() }
        view.frame = smallVideoContainer.bounds
        smallVideoContainer.addSubview(view)
        smallVideoContainer.isHidden = false
        updateParticipantAvatarLayoutParams()
    }

    private func updateParticipantAvatarLayoutParams() {
        let selfStatus = store.selfInfo.value.status
        guard store.activeCall.value.mediaType == .video, selfStatus != .none else { return }
        let selfIsLarge = selfStatus == .waiting || isViewReversed
        let availableWidth = bounds.width > 0 ? bounds.width : UIScreen.main.bounds.width
        let largeSize = (availableWidth * Const.largeAvatarWidthRatio).rounded()
        let smallSize = (Const.smallWidth * Const.smallAvatarWidthRatio).rounded()
        let localSize = selfIsLarge ? largeSize : smallSize
        let remoteSize = selfIsLarge ? smallSize : largeSize
        localVideoView?.setParticipantsAvatarLayoutParams(
            isShow: true, width: localSize, height: localSize, round: localSize / 2)
        remoteVideoView?.setParticipantsAvatarLayoutParams(
            isShow: true, width: remoteSize, height: remoteSize, round: remoteSize / 2)
    }

    // MARK: - Interaction

    @objc private func handleRootTap() {
        onViewTap?()
    }

    @objc private func handleSmallTap() {
        switchVideoContainer()
    }

    /// 宿主把被控制面板遮挡区域的点击坐标转发进来（见 `CallRenderView.dispatchTapAt`）：
    /// 命中小窗→大小窗切换，其余→`onViewTap`（上抛切控制栏），与原生直接点击一致。
    func dispatchTap(at point: CGPoint) {
        if !smallVideoContainer.isHidden && smallVideoContainer.frame.contains(point) {
            switchVideoContainer()
        } else {
            onViewTap?()
        }
    }

    func markParticipantViewsReparenting() {
        localVideoView?.isReparenting = true
        remoteVideoView?.isReparenting = true
    }

    private func switchVideoContainer() {
        guard store.selfInfo.value.status == .accept else { return }
        // 先翻转再重挂：setup*VideoView 里会按 isViewReversed 重算大 / 小窗头像尺寸，
        // 顺序反了会拿到翻转前的值，小窗头像被算成大窗尺寸（约 120 宽的小窗里撑满），对齐 Android。
        isViewReversed.toggle()
        // removeFromSuperview / addSubview 触发的 didMoveToWindow 是同步的，标志位只需包住这一段。
        localVideoView?.isReparenting = true
        remoteVideoView?.isReparenting = true
        defer {
            localVideoView?.isReparenting = false
            remoteVideoView?.isReparenting = false
        }
        if isViewReversed {
            setupSmallVideoView(remoteVideoView)
            setupBigVideoView(localVideoView)
        } else {
            setupSmallVideoView(localVideoView)
            setupBigVideoView(remoteVideoView)
        }
    }

    // MARK: - User info / background

    private func updateUserInfoView(show: Bool) {
        let isVideoWaiting = show
            && store.activeCall.value.mediaType == .video
            && store.selfInfo.value.status == .waiting
        avatarView.isHidden = isVideoWaiting ? true : !show
        userNameLabel.isHidden = isVideoWaiting ? true : !show
        let remoteId = remoteVideoView?.getParticipantId() ?? ""
        if show && !isVideoWaiting && !remoteId.isEmpty {
            let remoteMember = store.allParticipants.value.first(where: { $0.id == remoteId })
            avatarView.setUser(userID: remoteId, avatarURL: remoteMember?.avatarURL ?? "")
            userNameLabel.text = remoteMember?.name ?? remoteId
        }
    }

    private func setBackground() {
        let selfStatus = store.selfInfo.value.status
        let isCameraClose = store.cameraStatus.value == .off
        let mediaType = store.activeCall.value.mediaType
        if mediaType == .video {
            backgroundImageView.isHidden = !(selfStatus == .waiting && isCameraClose)
        } else {
            backgroundImageView.isHidden = false
        }
        let remoteId = remoteVideoView?.getParticipantId() ?? ""
        guard !remoteId.isEmpty else { return }
        let remoteMember = store.allParticipants.value.first(where: { $0.id == remoteId })
        let faceUrl = remoteMember?.avatarURL ?? ""
        if faceUrl.isEmpty {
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
        remoteVideoView?.setParticipantsAvatar(avatars)
        localVideoView?.setParticipantsAvatar(avatars)
        setBackground()
        let selfStatus = store.selfInfo.value.status
        let mediaType = store.activeCall.value.mediaType
        if selfStatus == .waiting {
            updateUserInfoView(show: true)
            return
        }
        if selfStatus == .accept && mediaType == .audio {
            updateUserInfoView(show: true)
        }
    }
}
