package uts.sdk.modules.atomicx.kotlin.callview

import android.content.Context
import android.graphics.BitmapFactory
import android.graphics.Movie
import android.util.TypedValue
import android.view.View
import android.view.ViewGroup
import android.widget.FrameLayout
import android.widget.ImageView
import android.widget.TextView
import androidx.constraintlayout.widget.ConstraintLayout
import com.tencent.imsdk.v2.V2TIMManager
import com.tencent.imsdk.v2.V2TIMUserFullInfo
import com.tencent.imsdk.v2.V2TIMValueCallback
import io.trtc.tuikit.atomicxcore.api.call.CallMediaType
import io.trtc.tuikit.atomicxcore.api.call.CallParticipantInfo
import io.trtc.tuikit.atomicxcore.api.call.CallParticipantStatus
import io.trtc.tuikit.atomicxcore.api.call.CallStore
import io.trtc.tuikit.atomicxcore.api.device.DeviceStatus
import io.trtc.tuikit.atomicxcore.api.device.DeviceStore
import io.trtc.tuikit.atomicxcore.api.device.NetworkQuality
import io.trtc.tuikit.atomicxcore.api.view.VolumeLevel
import io.trtc.tuikit.atomicxcore.engine.EngineBridge
import uts.sdk.modules.atomicx.kotlin.TUIVideoView
import java.io.File
import java.io.FileInputStream
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.launch
import kotlinx.coroutines.supervisorScope

/**
 * 单个通话参与者视图（对齐原生 impl.view.call.CallParticipantView）。
 * 负责视频渲染（本地/远端 TRTC 流绑定）、头像/背景模糊、昵称、麦克风音量与网络质量角标，
 * 并订阅 CallStore / DeviceStore 状态流做实时刷新。
 */
class CallParticipantView(
    context: Context,
    participantId: String,
) : FrameLayout(context) {
    private val logger = CallViewLogger.getLogger("CallParticipantView")
    private var subscribeStateJob: Job? = null

    private val context = context.applicationContext
    private lateinit var videoView: TUIVideoView
    private lateinit var textUserName: TextView
    private lateinit var imageAudioInput: ImageView
    private lateinit var imageBackground: ImageView
    private lateinit var imageNetworkBad: ImageView
    private var imageLoading: ImageView? = null
    private var imageAvatar: CallAvatarView? = null
    private var participant: CallParticipantInfo = CallParticipantInfo()
    private var isShowAvatar: Boolean = true
    private var isGridCell: Boolean = false
    var isReparenting: Boolean = false

    private var videoViewPointer: Long = 0L
    // 本地预览 view 指针（实例级，不再全进程共享）。与 videoViewPointer 同源：attach 时在 setVideoView 填充，
    // detach 时清空；供 observeCameraStatus 重绑与 CallModule.getLocalView 查询使用。
    private var callLocalViewPointer: String = ""

    private var waitingAnimationPath: String = ""
    private var volumeLevelIcons: Map<VolumeLevel, String> = emptyMap()
    private var networkQualityIcons: Map<NetworkQuality, String> = emptyMap()
    private var currentVolume: Int = 0
    private var currentNetworkQuality: NetworkQuality = NetworkQuality.UNKNOWN
    private var injectedAvatarPath: String = ""
    private var backgroundRequestToken: Int = 0

    init {
        participant.id = participantId
        initView()
        val selfId = CallStore.shared.observerState.selfInfo.value.id
        if (selfId == participantId) {
            // 本地预览的「取指针 + openLocalCamera」统一放到 setVideoView（每次 onAttachedToWindow 触发），
            // 与远端 startRemoteView 对称。此处不在构造期（view 尚未 attach、Surface 未就绪）提前绑定，
            // 否则 re-parent（接通切小窗 / 大小窗互切）后本地画面会丢失。
            EngineBridge.setQueryHandler("CallModule.getLocalView") { _ ->
                """{"view":"$callLocalViewPointer"}"""
            }
        }
    }

    override fun onAttachedToWindow() {
        super.onAttachedToWindow()
        setVideoView()
        refreshNameText()
        registerObserver()
    }

    override fun onDetachedFromWindow() {
        super.onDetachedFromWindow()
        subscribeStateJob?.cancel()
        subscribeStateJob = null
        backgroundRequestToken++
        CallImageLoader.cancel(imageBackground)
        imageAvatar?.let { CallImageLoader.cancel(it) }

        // Stop remote video rendering to free TRTC decoder resources
        if (!isLoginUser()) {
            if (!isReparenting) {
                CallRemoteViewBindings.stop(participant.id, videoViewPointer.toString())
            }
        } else {
            callLocalViewPointer = ""
        }

        // Release the JNI GlobalRef for the video view pointer
        if (videoViewPointer != 0L) {
            EngineBridge.nativeReleaseViewPointer(videoViewPointer)
            videoViewPointer = 0L
        }
    }

    private fun registerObserver() {
        subscribeStateJob = CoroutineScope(Dispatchers.Main).launch {
            supervisorScope {
                if (isLoginUser()) {
                    launch { observeSelfInfo() }
                    launch { observeCameraStatus() }
                    launch { observeMicrophoneStatus() }
                } else {
                    launch { observeParticipants() }
                }
                launch {
                    CallStore.shared.observerState.selfInfo.collect { updateNameVisibility() }
                }
                launch {
                    CallStore.shared.observerState.activeCall.collect { updateNameVisibility() }
                }
                launch { observeSpeakerVolumes() }
                launch { observeNetworkQuality() }
            }
        }
    }

    private suspend fun observeSelfInfo() {
        CallStore.shared.observerState.selfInfo.collect { selfInfo ->
            this.participant.status = selfInfo.status
            this.participant.remark = selfInfo.remark
            this.participant.name = selfInfo.name
            this.participant.avatarURL = selfInfo.avatarURL
            refreshNameText()
            updateVideoView()
        }
    }

    private suspend fun observeCameraStatus() {
        DeviceStore.shared().deviceState.cameraStatus.collect { status ->
            participant.isCameraOpened = status == DeviceStatus.ON
            updateVideoView()
            if (status == DeviceStatus.ON && callLocalViewPointer.isNotEmpty()
                && participant.id == CallStore.shared.observerState.selfInfo.value.id
            ) {
                EngineBridge.invoke("DeviceModule.openLocalCamera", mapOf("isFront" to DeviceStore.shared().deviceState.isFrontCamera.value, "view" to callLocalViewPointer))
            }
        }
    }

    private suspend fun observeMicrophoneStatus() {
        DeviceStore.shared().deviceState.microphoneStatus.collect { status ->
            participant.isMicrophoneOpened = status == DeviceStatus.ON
            updateAudioInputIcon(currentVolume)
        }
    }

    private suspend fun observeSpeakerVolumes() {
        CallStore.shared.observerState.speakerVolumes.collect { speakerVolumes ->
            currentVolume = speakerVolumes[participant.id] ?: 0
            updateAudioInputIcon(currentVolume)
        }
    }

    private suspend fun observeNetworkQuality() {
        CallStore.shared.observerState.networkQualities.collect { networkQuality ->
            currentNetworkQuality = networkQuality[participant.id] ?: NetworkQuality.UNKNOWN
            updateNetworkQualityIcon(currentNetworkQuality)
        }
    }

    private fun updateAudioInputIcon(volume: Int) {
        when {
            !isLoginUser() && participant.status != CallParticipantStatus.Accept -> {
                imageAudioInput.visibility = View.GONE
            }

            !participant.isMicrophoneOpened -> {
                val muteIconPath = volumeLevelIcons[VolumeLevel.Mute]
                if (muteIconPath != null) {
                    loadLocalFileToImageView(imageAudioInput, muteIconPath)
                    imageAudioInput.visibility = View.VISIBLE
                } else {
                    imageAudioInput.visibility = View.GONE
                }
            }

            volume > MIN_VOLUME -> {
                val volumeIconPath = volumeLevelIcons[getVolumeLevel(volume)]
                if (!volumeIconPath.isNullOrEmpty()) {
                    loadLocalFileToImageView(imageAudioInput, volumeIconPath)
                    imageAudioInput.visibility = View.VISIBLE
                } else {
                    imageAudioInput.visibility = View.GONE
                }
            }

            else -> imageAudioInput.visibility = View.GONE
        }
        if (!isGridCell) {
            imageAudioInput.visibility = View.GONE
        }
        updateNameMaxWidth()
        updateNetworkAnchor()
    }

    private fun updateNetworkQualityIcon(quality: NetworkQuality) {
        if (isGridCell) {
            imageNetworkBad.visibility = GONE
            return
        }
        val networkQualityIconPath = networkQualityIcons[quality]
        if (!networkQualityIconPath.isNullOrEmpty()) {
            loadLocalFileToImageView(imageNetworkBad, networkQualityIconPath)
            imageNetworkBad.visibility = VISIBLE
        } else {
            imageNetworkBad.visibility = GONE
        }
    }

    private suspend fun observeParticipants() {
        CallStore.shared.observerState.allParticipants.collect { allParticipants ->
            for (targetParticipant in allParticipants) {
                if (targetParticipant.id == participant.id) {
                    updateParticipantInfo(targetParticipant)
                    refreshNameText()
                    updateVideoView()
                    updateAudioInputIcon(currentVolume)
                }
            }
        }
    }

    private fun updateParticipantInfo(participant: CallParticipantInfo) {
        // 状态照成员快照原样落库，不按 inviteeIds 把 None 升级成 Waiting：邀请名单在成员
        // 拒绝 / 挂断后不缩小，升级会让已离开的人重新显示等待动画。与 iOS updateParticipantInfo 对齐。
        this.participant.status = participant.status
        this.participant.remark = participant.remark
        this.participant.name = participant.name
        this.participant.avatarURL = participant.avatarURL
        this.participant.isCameraOpened = participant.isCameraOpened
        this.participant.isMicrophoneOpened = participant.isMicrophoneOpened
    }

    private fun initView() {
        logger.info("init view, participantId=${participant.id}")

        val rootLayout = ConstraintLayout(context)
        val rootParams = FrameLayout.LayoutParams(
            FrameLayout.LayoutParams.MATCH_PARENT,
            FrameLayout.LayoutParams.MATCH_PARENT
        )
        addView(rootLayout, rootParams)

        imageBackground = ImageView(context).apply {
            scaleType = ImageView.ScaleType.CENTER_CROP
            visibility = View.GONE
        }
        val backgroundParams = ConstraintLayout.LayoutParams(
            ViewGroup.LayoutParams.MATCH_PARENT,
            ViewGroup.LayoutParams.MATCH_PARENT
        )
        rootLayout.addView(imageBackground, backgroundParams)

        videoView = TUIVideoView(context).apply {
            visibility = View.GONE
        }
        val videoParams = ConstraintLayout.LayoutParams(
            ViewGroup.LayoutParams.MATCH_PARENT,
            ViewGroup.LayoutParams.MATCH_PARENT
        )
        rootLayout.addView(videoView, videoParams)

        imageAvatar = CallAvatarView(context).apply {
            scaleType = ImageView.ScaleType.FIT_XY
            visibility = View.GONE
        }
        val avatarParams = ConstraintLayout.LayoutParams(
            ViewGroup.LayoutParams.MATCH_PARENT,
            ViewGroup.LayoutParams.MATCH_PARENT
        ).apply {
            topToTop = ConstraintLayout.LayoutParams.PARENT_ID
            bottomToBottom = ConstraintLayout.LayoutParams.PARENT_ID
            startToStart = ConstraintLayout.LayoutParams.PARENT_ID
            endToEnd = ConstraintLayout.LayoutParams.PARENT_ID
        }
        rootLayout.addView(imageAvatar, avatarParams)

        imageLoading = ImageView(context).apply {
            visibility = View.GONE
        }
        val loadingParams = ConstraintLayout.LayoutParams(
            ViewGroup.LayoutParams.WRAP_CONTENT,
            ViewGroup.LayoutParams.WRAP_CONTENT
        ).apply {
            topToTop = ConstraintLayout.LayoutParams.PARENT_ID
            bottomToBottom = ConstraintLayout.LayoutParams.PARENT_ID
            startToStart = ConstraintLayout.LayoutParams.PARENT_ID
            endToEnd = ConstraintLayout.LayoutParams.PARENT_ID
        }
        rootLayout.addView(imageLoading, loadingParams)

        textUserName = TextView(context).apply {
            id = View.generateViewId()
            visibility = View.GONE
            setBackgroundColor(COLOR_TRANSPARENT)
            ellipsize = android.text.TextUtils.TruncateAt.END
            maxLines = 1
            setTextColor(COLOR_WHITE)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, TEXT_SIZE_SP)
            setShadowLayer(dip2px(NAME_SHADOW_RADIUS_DP).toFloat(), 0f, dip2px(NAME_SHADOW_DY_DP).toFloat(), COLOR_NAME_SHADOW)
        }
        val nameParams = ConstraintLayout.LayoutParams(
            ViewGroup.LayoutParams.WRAP_CONTENT,
            ViewGroup.LayoutParams.WRAP_CONTENT
        ).apply {
            setMarginStart(dip2px(MARGIN_START_DP))
            bottomMargin = dip2px(MARGIN_BOTTOM_DP)
            bottomToBottom = ConstraintLayout.LayoutParams.PARENT_ID
            startToStart = ConstraintLayout.LayoutParams.PARENT_ID
        }
        rootLayout.addView(textUserName, nameParams)

        imageAudioInput = ImageView(context).apply {
            id = View.generateViewId()
            visibility = View.GONE
        }
        val audioInputSize = dip2px(AUDIO_INPUT_SIZE_DP)
        val audioInputParams = ConstraintLayout.LayoutParams(audioInputSize, audioInputSize).apply {
            setMarginStart(dip2px(ICON_GAP_DP))
            // 昵称隐藏（GONE）时，图标回到最左（设计稿：昵称隐藏时回 left 8），不再停在 5dp
            goneStartMargin = dip2px(MARGIN_START_DP)
            bottomMargin = dip2px(MARGIN_BOTTOM_DP)
            bottomToBottom = ConstraintLayout.LayoutParams.PARENT_ID
            startToEnd = textUserName.id
        }
        rootLayout.addView(imageAudioInput, audioInputParams)

        imageNetworkBad = ImageView(context).apply {
            visibility = View.GONE
        }
        val networkSize = dip2px(24f)
        val networkParams = ConstraintLayout.LayoutParams(networkSize, networkSize).apply {
            setMarginStart(dip2px(4f))
            goneStartMargin = dip2px(MARGIN_START_DP)
            bottomMargin = dip2px(MARGIN_BOTTOM_DP)
            bottomToBottom = ConstraintLayout.LayoutParams.PARENT_ID
            startToEnd = imageAudioInput.id
        }
        rootLayout.addView(imageNetworkBad, networkParams)
    }

    private fun setVideoView() {
        val selfId = CallStore.shared.observerState.selfInfo.value.id
        if (selfId.isEmpty()) {
            logger.error("Invalid login userId")
            return
        }
        if (selfId == participant.id) {
            participant.isCameraOpened =
                DeviceStore.shared().deviceState.cameraStatus.value == DeviceStatus.ON
            participant.isMicrophoneOpened =
                DeviceStore.shared().deviceState.microphoneStatus.value == DeviceStatus.ON
            logger.info("isCameraOpened = ${participant.isCameraOpened}")
            // 与远端 startRemoteView 对称：每次 attach 重新取 view 指针并（相机开启时）重绑本地预览。
            // 这样 CallFloatView 接通切小窗 / 大小窗互切导致的 re-parent（detach→attach）后，
            // 本地画面能重新绑定到搬家后的 Surface，修复「远端能看到我、我看不到自己」。
            videoViewPointer = EngineBridge.nativeViewToPointer(videoView)
            callLocalViewPointer = videoViewPointer.toString()
            logger.info("startLocalView viewPointer=$videoViewPointer cameraOpened=${participant.isCameraOpened}")
            if (participant.isCameraOpened) {
                EngineBridge.invoke("DeviceModule.openLocalCamera", mapOf("isFront" to DeviceStore.shared().deviceState.isFrontCamera.value, "view" to callLocalViewPointer))
            }
            updateVideoView()
        } else {
            startRemoteView()
        }
    }

    private fun startRemoteView() {
        videoViewPointer = EngineBridge.nativeViewToPointer(videoView)
        CallRemoteViewBindings.start(participant.id, videoViewPointer.toString())
    }

    private fun refreshNameText() {
        textUserName.text = participant.name.ifEmpty { participant.id }
    }

    override fun onSizeChanged(w: Int, h: Int, oldw: Int, oldh: Int) {
        super.onSizeChanged(w, h, oldw, oldh)
        updateNameVisibility()
        updateNameMaxWidth()
        updateLoadingSize()
    }

    private fun updateLoadingSize() {
        val view = imageLoading ?: return
        if (width <= 0) {
            return
        }
        val density = resources.displayMetrics.density
        // 固定尺寸：不随格子（大画面 / 小画面）宽度缩放，两种画面里动图一样大
        val targetWidth = (LOADING_CONTENT_WIDTH_DP * LOADING_CANVAS_WIDTH / LOADING_CONTENT_WIDTH * density)
            .toInt().coerceAtLeast(1)
        val targetHeight = (targetWidth * LOADING_ASPECT_RATIO + 0.5f).toInt().coerceAtLeast(1)
        val params = view.layoutParams
        if (params.width != targetWidth || params.height != targetHeight) {
            params.width = targetWidth
            params.height = targetHeight
            view.layoutParams = params
        }
    }

    fun setGridCell(gridCell: Boolean) {
        isGridCell = gridCell
        setBackgroundColor(if (gridCell) COLOR_CELL_PLACEHOLDER else COLOR_TRANSPARENT)
        updateVideoView()
        updateAudioInputIcon(currentVolume)
        updateNetworkQualityIcon(currentNetworkQuality)
    }

    private fun updateNameVisibility() {
        if (!isGridCell) {
            return
        }
        val state = CallStore.shared.observerState
        val isVideoCall = state.activeCall.value.mediaType == CallMediaType.Video
        val callActive = state.selfInfo.value.status == CallParticipantStatus.Accept
        val largeThreshold = resources.displayMetrics.widthPixels * LARGE_VIEW_THRESHOLD_RATIO
        val hideForVideo = isVideoCall && callActive && isVideoVisible() && width < largeThreshold
        textUserName.visibility = if (hideForVideo || isPendingInvitee()) GONE else VISIBLE
        updateNetworkAnchor()
    }

    /**
     * 通话中「+」邀请进来、还在等应答的成员（设计稿 pending）：只显示头像 + 三点，不写昵称。
     * 发起通话时的被叫（设计稿 ringing）仍显示昵称 + 三点，靠 inviteeIds 区分。
     * 名单还没就绪时保持原行为（隐藏昵称）。
     */
    private fun isPendingInvitee(): Boolean {
        if (isLoginUser() || participant.status != CallParticipantStatus.Waiting) {
            return false
        }
        val call = CallStore.shared.observerState.activeCall.value
        if (call.inviteeIds.isEmpty()) {
            return true
        }
        return participant.id != call.inviterId && !call.inviteeIds.contains(participant.id)
    }

    /**
     * 网络质量图标的锚点：麦克风 / 音量图标可见时挨着它；否则挨着昵称，昵称也隐藏时回到最左（8dp）。
     * ConstraintLayout 只能静态指定锚点，这里随两者的显隐动态切换，口径与 iOS layoutBottomRow 一致。
     */
    private fun updateNetworkAnchor() {
        if (!::textUserName.isInitialized || !::imageAudioInput.isInitialized || !::imageNetworkBad.isInitialized) {
            return
        }
        val params = imageNetworkBad.layoutParams as? ConstraintLayout.LayoutParams ?: return
        val audioVisible = imageAudioInput.visibility == View.VISIBLE
        val targetId = if (audioVisible) imageAudioInput.id else textUserName.id
        val margin = dip2px(if (audioVisible) 4f else ICON_GAP_DP)
        if (params.startToEnd == targetId && params.marginStart == margin) {
            return
        }
        params.startToEnd = targetId
        params.setMarginStart(margin)
        imageNetworkBad.layoutParams = params
    }

    private fun updateNameMaxWidth() {
        if (!::textUserName.isInitialized || !::imageAudioInput.isInitialized) {
            return
        }
        val reservedIconWidth = if (imageAudioInput.visibility == View.VISIBLE) {
            dip2px(AUDIO_INPUT_SIZE_DP + ICON_GAP_DP)
        } else {
            0
        }
        textUserName.maxWidth = (width - dip2px(MARGIN_START_DP * 2) - reservedIconWidth).coerceAtLeast(0)
    }

    private fun isVideoVisible(): Boolean {
        val isSelf = isLoginUser()
        val cameraOn = if (isSelf) {
            DeviceStore.shared().deviceState.cameraStatus.value == DeviceStatus.ON
        } else {
            participant.isCameraOpened
        }
        return cameraOn && (isSelf || participant.status == CallParticipantStatus.Accept)
    }

    private fun updateVideoView() {
        videoView.visibility = if (isVideoVisible()) View.VISIBLE else View.GONE
        updateUserAvatarView()
        updateBackground()
        updateLoadingView()
        updateNameVisibility()
    }

    private fun updateUserAvatarView() {
        if (isVideoVisible() || !isShowAvatar) {
            imageAvatar?.visibility = View.GONE
            return
        }
        if (injectedAvatarPath.isNotEmpty()) {
            imageAvatar?.invalidateAvatarRequests()
            loadLocalFileToImageView(imageAvatar, injectedAvatarPath)
        } else {
            imageAvatar?.setUser(participant.id, participant.avatarURL)
        }
        imageAvatar?.visibility = VISIBLE
    }

    private fun updateBackground() {
        val requestToken = ++backgroundRequestToken
        CallImageLoader.cancel(imageBackground)
        if (isVideoVisible()) {
            imageBackground.visibility = View.GONE
            return
        }

        imageBackground.visibility = View.VISIBLE
        if (injectedAvatarPath.isNotEmpty()) {
            CallBackgroundBlur.loadBackgroundWithBlur(imageBackground, injectedAvatarPath)
            return
        }
        if (participant.avatarURL.isNotEmpty()) {
            loadRemoteBackground(participant.avatarURL, requestToken)
            return
        }
        V2TIMManager.getInstance().getUsersInfo(
            listOf(participant.id),
            object : V2TIMValueCallback<List<V2TIMUserFullInfo>> {
                override fun onSuccess(infoList: List<V2TIMUserFullInfo>?) {
                    if (requestToken != backgroundRequestToken) return
                    val faceUrl = infoList?.firstOrNull()?.faceUrl.orEmpty()
                    if (faceUrl.isEmpty()) {
                        CallBackgroundBlur.loadBackgroundWithBlur(imageBackground, CallViewAssets.defaultAvatarImage)
                    } else {
                        loadRemoteBackground(faceUrl, requestToken)
                    }
                }

                override fun onError(code: Int, desc: String?) {
                    if (requestToken == backgroundRequestToken) {
                        imageBackground.setColorFilter(COLOR_BLUR_MASK)
                    }
                }
            }
        )
    }

    private fun loadRemoteBackground(url: String, requestToken: Int) {
        CallImageLoader.loadToFile(context, url) { path ->
            if (requestToken == backgroundRequestToken) {
                CallBackgroundBlur.loadBackgroundWithBlur(imageBackground, path)
            }
        }
    }

    private fun updateLoadingView() {
        val shouldShow = isGridCell && !isLoginUser()
            && participant.status == CallParticipantStatus.Waiting
            && waitingAnimationPath.isNotEmpty()
        if (shouldShow) {
            loadLocalFileToImageView(imageLoading, waitingAnimationPath)
            updateLoadingSize()
        }
        imageLoading?.visibility = if (shouldShow) View.VISIBLE else View.GONE
    }

    private fun isLoginUser(): Boolean {
        val selfId = CallStore.shared.observerState.selfInfo.value.id
        return selfId == participant.id
    }

    private fun dip2px(dpValue: Float): Int {
        val scale: Float = context.resources.displayMetrics.density
        return (dpValue * scale + 0.5f).toInt()
    }

    private fun getVolumeLevel(volume: Int): VolumeLevel {
        return when {
            volume > VOLUME_LEVEL_PEAK -> VolumeLevel.Peak
            volume > VOLUME_LEVEL_HIGH -> VolumeLevel.High
            volume > VOLUME_LEVEL_MEDIUM -> VolumeLevel.Medium
            else -> VolumeLevel.Low
        }
    }

    fun setParticipantsAvatarLayoutParams(isShow: Boolean, width: Int, height: Int, round: Float) {
        isShowAvatar = isShow
        val layoutParams = imageAvatar?.layoutParams
        layoutParams?.width = width
        layoutParams?.height = height
        imageAvatar?.round = round
        imageAvatar?.layoutParams = layoutParams
        updateUserAvatarView()
    }

    fun showParticipantName(isShow: Boolean) {
        textUserName.visibility = if (isShow) VISIBLE else GONE
    }

    fun getParticipantId(): String {
        return participant.id
    }

    fun setParticipantStatus(status: CallParticipantStatus) {
        if (participant.status == status) return
        participant.status = status
        refreshNameText()
        updateVideoView()
        updateAudioInputIcon(currentVolume)
    }

    fun setParticipantsAvatar(avatars: Map<String, String>) {
        injectedAvatarPath = avatars[participant.id].orEmpty()
        updateUserAvatarView()
        updateBackground()
    }

    fun setWaitingAnimation(path: String) {
        waitingAnimationPath = path
        updateLoadingView()
    }

    fun setVolumeLevelIcons(icons: Map<VolumeLevel, String>) {
        volumeLevelIcons = icons
        updateAudioInputIcon(currentVolume)
    }

    fun setNetworkQualityIcons(icons: Map<NetworkQuality, String>) {
        networkQualityIcons = icons
        updateNetworkQualityIcon(currentNetworkQuality)
    }

    private fun loadLocalFileToImageView(imageView: ImageView?, imagePath: String) {
        imageView ?: return logger.error("ImageView is null")
        try {
            val normalizedPath = CallImageLoader.normalizeLocalPath(imagePath)
            if (CallImageLoader.isAssetPath(normalizedPath)) {
                val assetPath = CallImageLoader.assetRelativePath(normalizedPath)
                if (assetPath.endsWith(".gif", ignoreCase = true)) {
                    val movie = context.assets.open(assetPath).use { Movie.decodeStream(it) }
                    if (movie != null && movie.duration() > 0) {
                        imageView.setImageDrawable(CallGifDrawable(movie, imageView))
                        return
                    }
                }
                val bitmap = context.assets.open(assetPath).use { BitmapFactory.decodeStream(it) }
                if (bitmap != null) {
                    imageView.setImageBitmap(bitmap)
                } else {
                    logger.error("Failed to decode asset image: $assetPath")
                }
                return
            }
            if (!normalizedPath.startsWith("/")) {
                logger.error("image path must be absolute path: $normalizedPath")
                return
            }
            val file = File(normalizedPath)
            if (!file.exists() || !file.isFile) {
                logger.error("image file not found: ${file.absolutePath}")
                return
            }
            val isGif = normalizedPath.endsWith(".gif", ignoreCase = true)
            if (isGif) {
                val movie = FileInputStream(file).use { Movie.decodeStream(it) }
                if (movie != null && movie.duration() > 0) {
                    imageView.setImageDrawable(CallGifDrawable(movie, imageView))
                } else {
                    BitmapFactory.decodeFile(file.absolutePath)?.let { imageView.setImageBitmap(it) }
                }
            } else {
                val bitmap = BitmapFactory.decodeFile(file.absolutePath)
                if (bitmap != null) {
                    imageView.setImageBitmap(bitmap)
                } else {
                    logger.error("Failed to decode bitmap from: ${file.absolutePath}")
                }
            }
        } catch (e: Exception) {
            logger.error("Error loading image from: $imagePath e=${e.message}")
        }
    }

    companion object {
        private const val MIN_VOLUME = 10
        private const val VOLUME_LEVEL_MEDIUM = 25
        private const val VOLUME_LEVEL_HIGH = 50
        private const val VOLUME_LEVEL_PEAK = 75
        private const val MARGIN_START_DP = 8f
        private const val MARGIN_BOTTOM_DP = 8f
        private const val TEXT_SIZE_SP = 11f
        private const val NAME_SHADOW_RADIUS_DP = 3f
        private const val NAME_SHADOW_DY_DP = 1f
        private const val COLOR_NAME_SHADOW = 0xA6000000.toInt()
        private const val AUDIO_INPUT_SIZE_DP = 13f
        private const val ICON_GAP_DP = 5f
        // waiting_dots.gif 画布 200x80，有效内容 152x32 居中、四周各留 24px 透明边。
        // 内容宽度固定为 LOADING_CONTENT_WIDTH_DP（与格子大小无关），框按画布比例放大，否则内容会被透明边挤小。
        private const val LOADING_CONTENT_WIDTH_DP = 50f
        private const val LOADING_CANVAS_WIDTH = 200f
        private const val LOADING_CANVAS_HEIGHT = 80f
        private const val LOADING_CONTENT_WIDTH = 152f
        private const val LOADING_ASPECT_RATIO = LOADING_CANVAS_HEIGHT / LOADING_CANVAS_WIDTH
        private const val COLOR_CELL_PLACEHOLDER = 0x0FFFFFFF
        private const val LARGE_VIEW_THRESHOLD_RATIO = 200f / 375f
        private const val COLOR_TRANSPARENT = 0x00000000
        private const val COLOR_WHITE = 0xFFFFFFFF.toInt()
        private const val COLOR_BLUR_MASK = 0x8022262E.toInt()
    }
}

/**
 * 远端流渲染绑定表：userId → 当前持有渲染的 TUIVideoView 指针。
 *
 * `CallModule.updateRemoteView` 只换渲染目标、不丢订阅，因此同一个用户换 view（视图重挂、
 * 布局模板切换、悬浮窗）时不再 stop → start 重订，避免等首个关键帧期间的黑帧；迟到的 stop
 * 由 owner 守卫拦下，不会停掉已经被新 view 接管的流。与 iOS `CallRemoteViewBindings` 对齐。
 */
object CallRemoteViewBindings {
    private val logger = CallViewLogger.getLogger("CallParticipantView")
    private val bindings: MutableMap<String, String> = mutableMapOf()
    private var callId: String = ""

    @Synchronized
    fun start(userId: String, viewPointer: String) {
        syncCallId()
        if (userId.isEmpty() || viewPointer.isEmpty() || viewPointer == "0") return
        val previous = bindings[userId] ?: ""
        if (previous == viewPointer) return
        val api = if (previous.isEmpty()) "CallModule.startRemoteView" else "CallModule.updateRemoteView"
        bindings[userId] = viewPointer
        logger.info("$api userId=$userId viewPointer=$viewPointer")
        val params = mapOf(
            "userId" to userId,
            "view" to viewPointer,
            "streamType" to 0,
        )
        EngineBridge.invoke(api, params)
    }

    @Synchronized
    fun stop(userId: String, ownerViewPointer: String) {
        syncCallId()
        val current = bindings[userId] ?: return
        if (current != ownerViewPointer) {
            logger.info("stopRemoteView skipped userId=$userId owner=$ownerViewPointer current=$current")
            return
        }
        bindings.remove(userId)
        logger.info("stopRemoteView userId=$userId")
        EngineBridge.invoke(
            "CallModule.stopRemoteView",
            mapOf("userId" to userId, "streamType" to 0),
        )
    }

    /** 换通 / 通话结束时丢弃登记表，不发 stop：流由引擎与视图生命周期各自清理。 */
    @Synchronized
    fun clear() {
        bindings.clear()
    }

    private fun syncCallId() {
        val current = try {
            CallStore.shared.observerState.activeCall.value.callId
        } catch (e: Exception) {
            ""
        }
        if (current == callId) return
        callId = current
        bindings.clear()
        logger.info("bindings cleared callId=$callId")
    }
}
