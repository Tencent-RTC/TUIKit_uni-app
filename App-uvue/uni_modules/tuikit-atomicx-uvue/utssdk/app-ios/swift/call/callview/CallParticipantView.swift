import AtomicXCore
import UIKit

/// 单个通话参与者视图（对齐 Android `CallParticipantView`）。
///
/// 负责视频渲染（本地预览 `DeviceModule.openLocalCamera`；远端流经 `CallRemoteViewBindings` 走
/// `CallModule.startRemoteView` / `updateRemoteView` / `stopRemoteView`）、头像/背景模糊、昵称、
/// 麦克风音量与网络质量角标，并按 userId 订阅 `CallStateStore` 的成员快照做实时刷新。
final class CallParticipantView: UIView {

    private let logger = CallViewLogger.getLogger("CallParticipantView")

    private let videoView = TUIVideoView()
    private let backgroundImageView = UIImageView()
    private let avatarView = CallAvatarView()
    private let loadingView = UIImageView()
    private let nameLabel = UILabel()
    private let micImageView = UIImageView()
    private let networkImageView = UIImageView()

    private var participant = CallMember()
    private var isShowAvatar = true
    private var isGridCellValue = false

    private var avatarWidth: CGFloat = -1
    private var avatarHeight: CGFloat = -1
    private var avatarRound: CGFloat = 0

    private var localViewPointer = ""
    private var waitingAnimationPath = ""
    private var volumeLevelIcons: [CallMicVolumeLevel: String] = [:]
    private var networkQualityIcons: [CallNetQuality: String] = [:]
    private var injectedAvatarPath = ""
    private var currentVolume = 0
    private var currentNetworkQuality: CallNetQuality = .unknown
    /// UI 幂等缓存：只有输入真正变化时才动渲染面 / 背景 / 头像 / 角标，避免整表状态广播时全员重绘。
    private var lastVideoHidden: Bool?
    private var lastBackgroundKey = ""
    private var lastAvatarKey = ""
    private var lastLoadingPath = ""
    private var lastMicIconKey = ""
    private var lastNetworkIconKey = ""
    /// 上一次按宽度判定昵称显隐时的宽度（对齐 Android `onSizeChanged` 里重算 `updateNameVisibility`）。
    private var lastNameVisibilityWidth: CGFloat = -1
    /// 宿主（`CallFloatView` 大小窗互切）正在把本 view 搬到另一个容器。
    /// 搬家会触发 `didMoveToWindow(nil)` → `didMoveToWindow(window)`，期间不能停远端订阅：
    /// 停掉再重订要等首个关键帧，画面就黑一下，且 stop / start 是异步的，stop 晚到还会把刚绑好的渲染一并停掉。
    var isReparenting = false

    private var cancellables: [() -> Void] = []
    private var isObserving = false
    private var memberObservable: CallObservable<CallMember>?

    private let store = CallStateStore.shared

    init(participantId: String) {
        super.init(frame: .zero)
        participant.id = participantId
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
            setVideoView()
            refreshNameText()
            registerObserver()
        } else {
            teardown()
        }
    }

    private func teardown() {
        if !isObserving { return }
        isObserving = false
        cancellables.forEach { $0() }
        cancellables.removeAll()
        memberObservable = nil
        CallImageLoader.cancel(backgroundImageView)
        CallImageLoader.cancel(avatarView)

        if !isLoginUser() {
            // 换位期间保持订阅：随后 attach 时绑定表发现还是同一个 videoView，不再发任何 start/stop。
            if !isReparenting {
                CallRemoteViewBindings.stop(
                    userId: participant.id,
                    ownerViewPointer: EngineBridge.nativeViewToPointer(videoView))
            }
        } else if !isReparenting {
            localViewPointer = ""
        }
    }

    // MARK: - Observers

    private func registerObserver() {
        if isObserving { return }
        isObserving = true

        if isLoginUser() {
            observeState(store.selfInfo) { [weak self] selfInfo in
                guard let self = self else { return }
                self.participant.status = selfInfo.status
                self.participant.remark = selfInfo.remark
                self.participant.name = selfInfo.name
                self.participant.avatarURL = selfInfo.avatarURL
                self.refreshNameText()
                self.updateVideoView()
            }
            observeState(store.cameraStatus) { [weak self] status in
                guard let self = self else { return }
                self.participant.isCameraOpened = status == .on
                self.updateVideoView()
                if status == .on && !self.localViewPointer.isEmpty
                    && self.participant.id == self.store.selfInfo.value.id {
                    EngineBridge.invoke(
                        api: "DeviceModule.openLocalCamera",
                        params: ["isFront": true, "view": self.localViewPointer],
                        completion: nil)
                }
            }
            observeState(store.microphoneStatus) { [weak self] status in
                guard let self = self else { return }
                self.participant.isMicrophoneOpened = status == .on
                self.updateAudioInputIcon(self.currentVolume)
            }
        } else {
            let observable = store.observeMember(participant.id)
            memberObservable = observable
            observeState(observable) { [weak self] info in
                guard let self = self, info.id == self.participant.id else { return }
                self.updateParticipantInfo(info)
                self.refreshNameText()
                self.updateVideoView()
                self.updateAudioInputIcon(self.currentVolume)
            }
        }

        observeState(store.selfInfo) { [weak self] _ in
            self?.updateNameVisibility()
        }
        observeState(store.activeCall) { [weak self] _ in
            self?.updateNameVisibility()
        }
        observeState(store.speakerVolumes) { [weak self] volumes in
            guard let self = self else { return }
            self.currentVolume = volumes[self.participant.id] ?? 0
            self.updateAudioInputIcon(self.currentVolume)
        }
        observeState(store.networkQualities) { [weak self] qualities in
            guard let self = self else { return }
            self.currentNetworkQuality = qualities[self.participant.id] ?? .unknown
            self.updateNetworkQualityIcon(self.currentNetworkQuality)
        }
    }

    private func observeState<T: Equatable>(_ observable: CallObservable<T>, _ handler: @escaping (T) -> Void) {
        let token = observable.observe(handler)
        cancellables.append { [weak observable] in observable?.remove(token) }
    }

    private func updateParticipantInfo(_ info: CallMember) {
        participant.status = info.status
        participant.remark = info.remark
        participant.name = info.name
        participant.avatarURL = info.avatarURL
        participant.isCameraOpened = info.isCameraOpened
        participant.isMicrophoneOpened = info.isMicrophoneOpened
    }

    // MARK: - Setup UI

    private func initView() {
        logger.info("init view, participantId=\(participant.id)")

        backgroundImageView.contentMode = .scaleAspectFill
        backgroundImageView.clipsToBounds = true
        backgroundImageView.isHidden = true
        addSubview(backgroundImageView)

        videoView.isHidden = true
        addSubview(videoView)

        avatarView.contentMode = .scaleToFill
        avatarView.isHidden = true
        addSubview(avatarView)

        loadingView.isHidden = true
        loadingView.contentMode = .scaleAspectFit
        addSubview(loadingView)

        nameLabel.isHidden = true
        nameLabel.textColor = .white
        nameLabel.font = .systemFont(ofSize: 11)
        nameLabel.lineBreakMode = .byTruncatingTail
        nameLabel.numberOfLines = 1
        nameLabel.layer.shadowColor = UIColor.black.cgColor
        nameLabel.layer.shadowOpacity = 0.65
        nameLabel.layer.shadowOffset = CGSize(width: 0, height: 1)
        nameLabel.layer.shadowRadius = 3
        addSubview(nameLabel)

        micImageView.isHidden = true
        micImageView.contentMode = .scaleAspectFit
        addSubview(micImageView)

        networkImageView.isHidden = true
        networkImageView.contentMode = .scaleAspectFit
        addSubview(networkImageView)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        backgroundImageView.frame = bounds
        videoView.frame = bounds

        // 昵称显隐按格子宽度判定（小格视频态隐藏、放大格保留）。格子被放大 / 缩小 / 重排后宽度会变，
        // 只在状态变化时算会沿用旧宽度，所以宽度变了要重算一次。
        if bounds.width != lastNameVisibilityWidth {
            lastNameVisibilityWidth = bounds.width
            updateNameVisibility()
        }

        if avatarWidth <= 0 || avatarHeight <= 0 {
            avatarView.frame = bounds
            avatarView.round = avatarRound
        } else {
            avatarView.frame = CGRect(
                x: (bounds.width - avatarWidth) / 2,
                y: (bounds.height - avatarHeight) / 2,
                width: avatarWidth, height: avatarHeight)
            avatarView.round = avatarRound
        }

        // waiting_dots.gif 画布 200x80，有效内容 152x32 居中、四周各留 24px 透明边。
        // 内容宽度 50pt（对齐 Android LOADING_CONTENT_WIDTH_DP），框按画布比例放大，否则内容会被透明边挤小。
        let loadingContentWidth: CGFloat = 50
        let loadingWidth = loadingContentWidth * 200 / 152
        let loadingHeight = loadingWidth * 80 / 200
        loadingView.frame = CGRect(
            x: (bounds.width - loadingWidth) / 2, y: (bounds.height - loadingHeight) / 2,
            width: loadingWidth, height: loadingHeight)

        layoutBottomRow()
    }

    private func layoutBottomRow() {
        let margin: CGFloat = 8
        let micSize: CGFloat = 13
        let iconGap: CGFloat = 5
        let networkSize: CGFloat = 24
        let bottom = bounds.height - margin

        let reservedIcon: CGFloat = micImageView.isHidden ? 0 : (micSize + iconGap)
        let maxNameWidth = max(0, bounds.width - margin * 2 - reservedIcon)
        let fitting = nameLabel.sizeThatFits(CGSize(width: maxNameWidth, height: .greatestFiniteMagnitude))
        // 昵称被隐藏时不占位：图标回到最左（设计稿「昵称隐藏时回 left 8」），
        // 否则会按隐藏昵称的文字宽度被推到格子中间。
        let nameVisible = !nameLabel.isHidden
        let nameWidth = nameVisible ? min(fitting.width, maxNameWidth) : 0
        let nameHeight = min(fitting.height, 20)
        nameLabel.frame = CGRect(x: margin, y: bottom - nameHeight, width: nameWidth, height: nameHeight)

        let iconStartX = nameVisible ? nameLabel.frame.maxX + iconGap : margin
        micImageView.frame = CGRect(x: iconStartX, y: bottom - micSize, width: micSize, height: micSize)

        let networkX = (micImageView.isHidden ? iconStartX : micImageView.frame.maxX + 4)
        networkImageView.frame = CGRect(x: networkX, y: bottom - networkSize, width: networkSize, height: networkSize)
    }

    // MARK: - Video binding

    private func setVideoView() {
        let selfId = store.selfInfo.value.id
        if selfId.isEmpty {
            logger.error("Invalid login userId")
            return
        }
        if selfId == participant.id {
            participant.isCameraOpened = store.cameraStatus.value == .on
            participant.isMicrophoneOpened = store.microphoneStatus.value == .on
            localViewPointer = EngineBridge.nativeViewToPointer(videoView)
            if store.cameraStatus.value == .on {
                EngineBridge.invoke(
                    api: "DeviceModule.openLocalCamera",
                    params: ["isFront": true, "view": localViewPointer],
                    completion: nil)
            }
            updateVideoView()
        } else {
            startRemoteView()
        }
    }

    private func startRemoteView() {
        CallRemoteViewBindings.start(
            userId: participant.id,
            viewPointer: EngineBridge.nativeViewToPointer(videoView))
    }

    // MARK: - State render

    private func isLoginUser() -> Bool {
        return store.selfInfo.value.id == participant.id
    }

    private func isVideoVisible() -> Bool {
        let isSelf = isLoginUser()
        let cameraOn = isSelf ? (store.cameraStatus.value == .on) : participant.isCameraOpened
        return cameraOn && (isSelf || participant.status == .accept)
    }

    private func updateVideoView() {
        let hidden = !isVideoVisible()
        if lastVideoHidden != hidden {
            lastVideoHidden = hidden
            videoView.isHidden = hidden
        }
        updateUserAvatarView()
        updateBackground()
        updateLoadingView()
        updateNameVisibility()
    }

    private func updateUserAvatarView() {
        let hidden = isVideoVisible() || !isShowAvatar
        let key = hidden ? "#hidden" : (injectedAvatarPath.isEmpty
            ? "url|\(participant.id)|\(participant.avatarURL)" : "local|\(injectedAvatarPath)")
        if key == lastAvatarKey {
            if avatarView.isHidden != hidden { avatarView.isHidden = hidden }
            return
        }
        lastAvatarKey = key
        if hidden {
            avatarView.isHidden = true
            return
        }
        if !injectedAvatarPath.isEmpty {
            avatarView.setLocalImage(path: injectedAvatarPath)
        } else {
            avatarView.setUser(userID: participant.id, avatarURL: participant.avatarURL)
        }
        avatarView.isHidden = false
    }

    private func updateBackground() {
        let videoVisible = isVideoVisible()
        let key = videoVisible ? "#video"
            : (injectedAvatarPath.isEmpty ? "url|\(participant.avatarURL)" : "local|\(injectedAvatarPath)")
        guard key != lastBackgroundKey else { return }
        lastBackgroundKey = key
        CallImageLoader.cancel(backgroundImageView)
        if videoVisible {
            backgroundImageView.isHidden = true
            return
        }
        backgroundImageView.isHidden = false
        if !injectedAvatarPath.isEmpty {
            CallBackgroundBlur.loadBackgroundWithBlur(backgroundImageView, avatarPath: injectedAvatarPath)
            return
        }
        if !participant.avatarURL.isEmpty {
            CallImageLoader.loadToFile(participant.avatarURL) { [weak self] path in
                guard let self = self else { return }
                if !self.isVideoVisible() {
                    CallBackgroundBlur.loadBackgroundWithBlur(self.backgroundImageView, avatarPath: path)
                }
            }
            return
        }
        CallBackgroundBlur.loadBackgroundWithBlur(backgroundImageView, image: CallViewAssets.defaultAvatarImage)
    }

    private func updateLoadingView() {
        let shouldShow = isGridCellValue && !isLoginUser()
            && participant.status == .waiting && !waitingAnimationPath.isEmpty
        if shouldShow && waitingAnimationPath != lastLoadingPath {
            lastLoadingPath = waitingAnimationPath
            loadingView.image = CallImageLoader.loadLocalFile(waitingAnimationPath)
        }
        let hidden = !shouldShow
        if loadingView.isHidden != hidden { loadingView.isHidden = hidden }
    }

    private func updateAudioInputIcon(_ volume: Int) {
        var path = ""
        if isGridCellValue && (isLoginUser() || participant.status == .accept) {
            if !participant.isMicrophoneOpened {
                path = volumeLevelIcons[.mute] ?? ""
            } else if volume > Self.minVolume {
                path = volumeLevelIcons[volumeLevel(volume)] ?? ""
            }
        }
        guard path != lastMicIconKey else { return }
        lastMicIconKey = path
        let image = path.isEmpty ? nil : CallImageLoader.loadLocalFile(path)
        micImageView.image = image
        micImageView.isHidden = image == nil
        setNeedsLayout()
    }

    private func updateNetworkQualityIcon(_ quality: CallNetQuality) {
        let path = isGridCellValue ? "" : (networkQualityIcons[quality] ?? "")
        guard path != lastNetworkIconKey else { return }
        lastNetworkIconKey = path
        let image = path.isEmpty ? nil : CallImageLoader.loadLocalFile(path)
        networkImageView.image = image
        networkImageView.isHidden = image == nil
    }

    private func updateNameVisibility() {
        if !isGridCellValue { return }
        let isVideoCall = store.activeCall.value.mediaType == .video
        let callActive = store.selfInfo.value.status == .accept
        let largeThreshold = UIScreen.main.bounds.width * (200.0 / 375.0)
        let hideForVideo = isVideoCall && callActive && isVideoVisible() && bounds.width < largeThreshold
        let hidden = hideForVideo || isPendingInvitee()
        if nameLabel.isHidden != hidden {
            nameLabel.isHidden = hidden
            setNeedsLayout()
        }
    }

    /// 通话中「+」邀请进来、还在等应答的成员（设计稿 `pending`）：只显示头像 + 三点，不写昵称。
    /// 发起通话时的被叫（设计稿 `ringing`）仍显示昵称 + 三点，靠 `inviteeIds` 区分。
    /// 名单还没就绪时保持原行为（隐藏昵称）。
    private func isPendingInvitee() -> Bool {
        if isLoginUser() || participant.status != .waiting { return false }
        let call = store.activeCall.value
        if call.inviteeIds.isEmpty { return true }
        return participant.id != call.inviterId && !call.inviteeIds.contains(participant.id)
    }

    private func refreshNameText() {
        let text = participant.name.isEmpty ? participant.id : participant.name
        if nameLabel.text != text {
            nameLabel.text = text
            setNeedsLayout()
        }
    }

    private func volumeLevel(_ volume: Int) -> CallMicVolumeLevel {
        if volume > 75 { return .peak }
        if volume > 50 { return .high }
        if volume > 25 { return .medium }
        return .low
    }

    // MARK: - Public setters

    func getParticipantId() -> String { participant.id }

    func setGridCell(_ gridCell: Bool) {
        isGridCellValue = gridCell
        backgroundColor = gridCell ? UIColor(white: 1, alpha: 0x0F / 255.0) : .clear
        updateVideoView()
        updateAudioInputIcon(currentVolume)
        updateNetworkQualityIcon(currentNetworkQuality)
    }

    func setParticipantsAvatarLayoutParams(isShow: Bool, width: CGFloat, height: CGFloat, round: CGFloat) {
        isShowAvatar = isShow
        avatarWidth = width
        avatarHeight = height
        avatarRound = round
        setNeedsLayout()
        updateUserAvatarView()
    }

    func setParticipantsAvatar(_ avatars: [String: String]) {
        injectedAvatarPath = avatars[participant.id] ?? ""
        updateUserAvatarView()
        updateBackground()
    }

    func setWaitingAnimation(_ path: String) {
        waitingAnimationPath = path
        updateLoadingView()
    }

    func setVolumeLevelIcons(_ icons: [CallMicVolumeLevel: String]) {
        volumeLevelIcons = icons
        updateAudioInputIcon(currentVolume)
    }

    func setNetworkQualityIcons(_ icons: [CallNetQuality: String]) {
        networkQualityIcons = icons
        updateNetworkQualityIcon(currentNetworkQuality)
    }

    private static let minVolume = 10
}

/// 远端流渲染绑定表：userId → 当前持有渲染的 `TUIVideoView` 指针。
///
/// `CallModule.updateRemoteView` 只换渲染目标、不丢订阅，因此同一个用户换 view（视图重挂、
/// 布局模板切换、悬浮窗）时不再 stop → start 重订，避免等首个关键帧期间的黑帧；迟到的 stop
/// 由 owner 守卫拦下，不会停掉已经被新 view 接管的流。
enum CallRemoteViewBindings {

    private static let logger = CallViewLogger.getLogger("CallParticipantView")
    private static var bindings: [String: String] = [:]

    static func start(userId: String, viewPointer: String) {
        let previous = bindings[userId] ?? ""
        if previous == viewPointer { return }
        let api = previous.isEmpty ? "CallModule.startRemoteView" : "CallModule.updateRemoteView"
        bindings[userId] = viewPointer
        logger.info("\(api) userId=\(userId) viewPointer=\(viewPointer)")
        EngineBridge.invoke(
            api: api,
            params: ["userId": userId, "view": viewPointer, "streamType": 0],
            completion: nil)
    }

    static func stop(userId: String, ownerViewPointer: String) {
        guard let current = bindings[userId] else { return }
        if current != ownerViewPointer {
            logger.info("stopRemoteView skipped userId=\(userId) owner=\(ownerViewPointer) current=\(current)")
            return
        }
        bindings.removeValue(forKey: userId)
        logger.info("stopRemoteView userId=\(userId)")
        EngineBridge.invoke(
            api: "CallModule.stopRemoteView",
            params: ["userId": userId, "streamType": 0],
            completion: nil)
    }

    /// 换通 / 通话结束时丢弃登记表，不发 stop：流由引擎与视图生命周期各自清理。
    static func clear() {
        bindings.removeAll()
    }
}
