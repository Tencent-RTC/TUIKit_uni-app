import UIKit

/// 画中画布局容器（对齐 Android `CallPipView`）。
///
/// 单人展示对端/自己画面，多人跟随音量切换当前展示者，并显示通话时长。
/// 多人时按 userId 缓存已绑定的参与者视图，换说话人只切显隐，不销毁重建：
/// 停掉再重订要等首个关键帧，期间画面会黑一下，且异步 stop 晚到还会停掉刚绑好的渲染。
/// 底色用深色兜底（而非透明）：新说话人首次绑定、首帧到达前该区域无内容，深色兜底避免「概率性透明」。
final class CallPipView: UIView {

    private let logger = CallViewLogger.getLogger("CallPipView")

    private let innerLayout = UIView()
    private let videoContainer = UIView()
    private let smallVideoContainer = UIView()
    private let durationLabel = UILabel()

    private var showingUserId = ""
    private var videoView: CallParticipantView?
    private var smallVideoView: CallParticipantView?
    private var speakerViews: [String: CallParticipantView] = [:]
    private var lastSpeakerId = ""
    private var lastSpeakerSwitchUptime: TimeInterval?
    private var waitingText = ""

    private var participantAvatarPath: [String: String] = [:]
    private var volumeLevelIconPath: [CallMicVolumeLevel: String] = [:]
    private var networkQualityIconPath: [CallNetQuality: String] = [:]

    private var cancellables: [() -> Void] = []
    private var isObserving = false
    private let store = CallStateStore.shared

    private enum Const {
        static let minAudioVolume = 10
        static let minSpeakerDisplayInterval: TimeInterval = 5
        static let textMarginBottom: CGFloat = 6
        static let cornerRadius: CGFloat = 12
        static let avatarSize: CGFloat = 40
        static let smallFloatWidth: CGFloat = 38
        static let smallFloatHeight: CGFloat = 46
        static let smallFloatMargin: CGFloat = 8
        static let smallCornerRadius: CGFloat = 5
        static let smallAvatarSize: CGFloat = 20
        static let background = UIColor(red: 0x22 / 255.0, green: 0x26 / 255.0, blue: 0x2E / 255.0, alpha: 1)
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

    func markParticipantViewsReparenting() {
        videoView?.isReparenting = true
        smallVideoView?.isReparenting = true
        for view in speakerViews.values { view.isReparenting = true }
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil {
            updateView()
            updateCallDurationView()
            registerObserver()
        } else {
            teardown()
        }
    }

    private func initView() {
        layer.cornerRadius = Const.cornerRadius
        layer.masksToBounds = true

        innerLayout.backgroundColor = Const.background
        addSubview(innerLayout)
        innerLayout.addSubview(videoContainer)

        smallVideoContainer.layer.cornerRadius = Const.smallCornerRadius
        smallVideoContainer.layer.masksToBounds = true
        smallVideoContainer.isHidden = true
        innerLayout.addSubview(smallVideoContainer)

        durationLabel.textAlignment = .center
        durationLabel.textColor = .white
        durationLabel.font = .systemFont(ofSize: 12)
        innerLayout.addSubview(durationLabel)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        innerLayout.frame = bounds
        videoContainer.frame = bounds
        videoContainer.subviews.forEach { $0.frame = videoContainer.bounds }
        smallVideoContainer.frame = CGRect(
            x: bounds.width - Const.smallFloatWidth - Const.smallFloatMargin,
            y: Const.smallFloatMargin,
            width: Const.smallFloatWidth,
            height: Const.smallFloatHeight)
        smallVideoView?.frame = smallVideoContainer.bounds
        let labelHeight: CGFloat = 16
        durationLabel.frame = CGRect(
            x: 0, y: bounds.height - Const.textMarginBottom - labelHeight,
            width: bounds.width, height: labelHeight)
    }

    // MARK: - Observers

    private func registerObserver() {
        if isObserving { return }
        isObserving = true
        observeState(store.selfInfo) { [weak self] _ in self?.updateView() }
        observeState(store.activeCall) { [weak self] _ in self?.updateCallDurationView() }
        observeState(store.allParticipants) { [weak self] _ in self?.updateView() }
        observeState(store.speakerVolumes) { [weak self] _ in self?.updateView() }
    }

    private func teardown() {
        if !isObserving { return }
        isObserving = false
        cancellables.forEach { $0() }
        cancellables.removeAll()
        resetVideoContainer()
    }

    private func observeState<T: Equatable>(_ observable: CallObservable<T>, _ handler: @escaping (T) -> Void) {
        let token = observable.observe(handler)
        cancellables.append { [weak observable] in observable?.remove(token) }
    }

    // MARK: - Layout logic

    private func updateView() {
        let selfInfo = store.selfInfo.value
        logger.info("updateView self status=\(selfInfo.status)")
        if selfInfo.status == .none { return }

        let waiting = selfInfo.status == .waiting
        let connected = selfInfo.status == .accept
        let dual = connected && !isMultiCall() && store.activeCall.value.mediaType == .video
        if waiting {
            durationLabel.text = waitingText
        } else if connected {
            durationLabel.text = formatSeconds(store.activeCall.value.duration)
        } else {
            durationLabel.text = ""
        }
        durationLabel.isHidden = durationLabel.text?.isEmpty ?? true
        smallVideoContainer.isHidden = !dual

        if waiting {
            clearSpeakerViews()
            showingUserId = selfInfo.id
            videoView = bindVideoView(videoContainer, videoView, selfInfo.id, false)
            clearSmallVideoView()
            return
        }
        if dual {
            let remote = resolveRemoteUserId()
            if remote.isEmpty { return }
            clearSpeakerViews()
            let big = CallFloatView.viewReversed ? selfInfo.id : remote
            let small = CallFloatView.viewReversed ? remote : selfInfo.id
            showingUserId = big
            videoView = bindVideoView(videoContainer, videoView, big, false)
            smallVideoView = bindVideoView(smallVideoContainer, smallVideoView, small, true)
            return
        }
        clearSingleVideoView()
        showingUserId = resolveSpeaker(selfInfo.id)
        bindSpeakerView(showingUserId)
        clearSmallVideoView()
    }

    private func resolveRemoteUserId() -> String {
        let activeCall = store.activeCall.value
        if activeCall.inviteeIds.isEmpty {
            logger.error("inviteeIds is empty")
            return ""
        }
        let selfId = store.selfInfo.value.id
        let inviteeId = activeCall.inviteeIds[0]
        return selfId == inviteeId ? activeCall.inviterId : inviteeId
    }

    private func resolveSpeaker(_ selfId: String) -> String {
        let ids = Set(store.allParticipants.value.map { $0.id })
        var candidate = ""
        var maxVolume = Const.minAudioVolume
        for (speakerId, volume) in store.speakerVolumes.value {
            if volume > maxVolume && (ids.isEmpty || ids.contains(speakerId)) {
                maxVolume = volume
                candidate = speakerId
            }
        }
        if candidate.isEmpty {
            if !lastSpeakerId.isEmpty && (ids.isEmpty || ids.contains(lastSpeakerId)) {
                return lastSpeakerId
            }
            lastSpeakerId = ids.first { $0 != selfId } ?? selfId
            return lastSpeakerId
        }
        if candidate == lastSpeakerId { return lastSpeakerId }
        let now = ProcessInfo.processInfo.systemUptime
        if let lastSwitch = lastSpeakerSwitchUptime, now - lastSwitch < Const.minSpeakerDisplayInterval,
            !lastSpeakerId.isEmpty && (ids.isEmpty || ids.contains(lastSpeakerId)) {
            return lastSpeakerId
        }
        lastSpeakerSwitchUptime = now
        lastSpeakerId = candidate
        return candidate
    }

    private func bindVideoView(
        _ container: UIView,
        _ current: CallParticipantView?,
        _ pid: String,
        _ small: Bool
    ) -> CallParticipantView? {
        guard !pid.isEmpty else { return current }
        if current?.getParticipantId() == pid { return current }
        container.subviews.forEach { $0.removeFromSuperview() }
        let view = CallParticipantView(participantId: pid)
        let avatarSize = small ? Const.smallAvatarSize : Const.avatarSize
        view.setParticipantsAvatarLayoutParams(
            isShow: true, width: avatarSize, height: avatarSize, round: avatarSize / 2)
        view.setParticipantsAvatar(participantAvatarPath)
        view.setVolumeLevelIcons(volumeLevelIconPath)
        view.setNetworkQualityIcons(networkQualityIconPath)
        view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.frame = container.bounds
        container.addSubview(view)
        container.isHidden = false
        return view
    }

    private func bindSpeakerView(_ pid: String) {
        guard !pid.isEmpty else { return }
        let view: CallParticipantView
        if let cached = speakerViews[pid] {
            view = cached
        } else {
            view = CallParticipantView(participantId: pid)
            view.setParticipantsAvatarLayoutParams(
                isShow: true, width: Const.avatarSize, height: Const.avatarSize, round: Const.avatarSize / 2)
            view.setParticipantsAvatar(participantAvatarPath)
            view.setVolumeLevelIcons(volumeLevelIconPath)
            view.setNetworkQualityIcons(networkQualityIconPath)
            view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            view.frame = videoContainer.bounds
            videoContainer.addSubview(view)
            speakerViews[pid] = view
        }
        for (id, cached) in speakerViews { cached.isHidden = id != pid }
        videoContainer.isHidden = false
        videoView = view
    }

    private func clearSingleVideoView() {
        guard let current = videoView, speakerViews[current.getParticipantId()] == nil else { return }
        current.removeFromSuperview()
        videoView = nil
    }

    private func clearSpeakerViews() {
        guard !speakerViews.isEmpty else { return }
        for view in speakerViews.values { view.removeFromSuperview() }
        speakerViews.removeAll()
        lastSpeakerId = ""
        lastSpeakerSwitchUptime = nil
        videoView = nil
    }

    private func clearSmallVideoView() {
        smallVideoContainer.subviews.forEach { $0.removeFromSuperview() }
        smallVideoView = nil
        smallVideoContainer.isHidden = true
    }

    private func updateCallDurationView() {
        updateView()
    }

    private func formatSeconds(_ timeSeconds: Int) -> String {
        let second = timeSeconds % 60
        let minuteTemp = timeSeconds / 60
        if minuteTemp > 0 {
            let minute = minuteTemp % 60
            let hour = minuteTemp / 60
            if hour > 0 {
                return String(format: "%02d:%02d:%02d", hour, minute, second)
            }
            return String(format: "%02d:%02d", minute, second)
        }
        return String(format: "00:%02d", second)
    }

    private func isMultiCall() -> Bool {
        let activeCall = store.activeCall.value
        return activeCall.inviteeIds.count > 1 || !activeCall.chatGroupId.isEmpty
    }

    private func resetVideoContainer() {
        videoView?.removeFromSuperview()
        smallVideoView?.removeFromSuperview()
        videoContainer.subviews.forEach { $0.removeFromSuperview() }
        smallVideoContainer.subviews.forEach { $0.removeFromSuperview() }
        videoView = nil
        smallVideoView = nil
        speakerViews.removeAll()
        lastSpeakerId = ""
        lastSpeakerSwitchUptime = nil
    }

    // MARK: - Public setters

    func setWaitingText(_ text: String) {
        waitingText = text
        updateView()
    }

    func setParticipantsAvatar(_ avatars: [String: String]) {
        participantAvatarPath = avatars
        videoView?.setParticipantsAvatar(avatars)
        smallVideoView?.setParticipantsAvatar(avatars)
        for view in speakerViews.values where view !== videoView { view.setParticipantsAvatar(avatars) }
    }

    func setVolumeLevelIcons(_ icons: [CallMicVolumeLevel: String]) {
        volumeLevelIconPath = icons
        videoView?.setVolumeLevelIcons(icons)
        smallVideoView?.setVolumeLevelIcons(icons)
        for view in speakerViews.values where view !== videoView { view.setVolumeLevelIcons(icons) }
    }

    func setNetworkQualityIcons(_ icons: [CallNetQuality: String]) {
        networkQualityIconPath = icons
        videoView?.setNetworkQualityIcons(icons)
        smallVideoView?.setNetworkQualityIcons(icons)
        for view in speakerViews.values where view !== videoView { view.setNetworkQualityIcons(icons) }
    }
}
