package uts.sdk.modules.atomicx.kotlin.callview

import android.content.Context
import android.graphics.Outline
import android.util.TypedValue
import android.view.View
import android.view.ViewGroup
import android.view.ViewOutlineProvider
import android.widget.FrameLayout
import android.widget.ImageView
import android.widget.TextView
import androidx.constraintlayout.widget.ConstraintLayout
import io.trtc.tuikit.atomicxcore.api.call.CallMediaType
import io.trtc.tuikit.atomicxcore.api.call.CallParticipantStatus
import io.trtc.tuikit.atomicxcore.api.call.CallStore
import io.trtc.tuikit.atomicxcore.api.device.DeviceStatus
import io.trtc.tuikit.atomicxcore.api.device.DeviceStore
import com.tencent.imsdk.v2.V2TIMManager
import com.tencent.imsdk.v2.V2TIMUserFullInfo
import com.tencent.imsdk.v2.V2TIMValueCallback
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.launch
import kotlinx.coroutines.supervisorScope

/**
 * 1v1 悬浮布局容器（对齐原生 impl.view.call.float.CallFloatView）：
 * 视频通话大小窗切换 + 可拖拽小窗；语音通话展示头像+昵称+模糊背景。
 */
class CallFloatView(context: Context) : ConstraintLayout(context) {
    private val context = context.applicationContext
    private var subscribeStateJob: Job? = null

    private var remoteVideoView: CallParticipantView? = null
    private var localVideoView: CallParticipantView? = null
    private var isViewReversed: Boolean
        get() = Companion.viewReversed
        set(value) { Companion.viewReversed = value }
    private var avatarPath: Map<String, String> = mapOf()
    private var backgroundRequestedFor: String = ""

    // 点击大窗/空白区域时回调，驱动宿主切换控制栏显隐（方案 C）。小窗点击仍只切大小窗。
    var onViewTap: (() -> Unit)? = null

    private lateinit var bigVideoContainer: FrameLayout
    private lateinit var smallVideoContainer: FrameLayout
    private lateinit var imageAvatar: CallAvatarView
    private lateinit var textUserName: TextView
    private lateinit var imageBackground: ImageView

    // 大小窗互切靠「对调两个容器」实现，两个容器都要带同一套圆角 / 点击处理，具体谁是小窗在回调时按角色判断。
    // 注意：必须声明在 init 之前，initView 里会用到。
    private val containerOutline = object : ViewOutlineProvider() {
        override fun getOutline(view: View, outline: Outline) {
            val radius = if (view === smallVideoContainer) dip2px(SMALL_VIEW_CORNER_RADIUS_DP).toFloat() else 0f
            outline.setRoundRect(0, 0, view.width, view.height, radius)
        }
    }
    private val containerClick = View.OnClickListener { view ->
        if (view === smallVideoContainer) switchVideoContainer() else onViewTap?.invoke()
    }

    init {
        initView()
    }

    override fun onAttachedToWindow() {
        super.onAttachedToWindow()
        setParticipantViews()
        setParticipantViewContainerByMediaType()
        setBackground()
        subscribeStateJob = CoroutineScope(Dispatchers.Main).launch {
            supervisorScope {
                launch { observeSelfInfo() }
                launch { observeCameraStatus() }
                launch { observeParticipantInfo() }
            }
        }
    }

    override fun onDetachedFromWindow() {
        super.onDetachedFromWindow()
        subscribeStateJob?.cancel()
        remoteVideoView?.let {
            removeViewFromParent(it)
            it.removeAllViews()
        }
        localVideoView?.let {
            removeViewFromParent(it)
            it.removeAllViews()
        }
        bigVideoContainer.removeAllViews()
        smallVideoContainer.removeAllViews()
        isViewReversed = false
        backgroundRequestedFor = ""
    }

    override fun onSizeChanged(w: Int, h: Int, oldw: Int, oldh: Int) {
        super.onSizeChanged(w, h, oldw, oldh)
        if (w == oldw || w <= 0) {
            return
        }
        val state = CallStore.shared.observerState
        if (state.activeCall.value.mediaType == CallMediaType.Video
            && state.selfInfo.value.status != CallParticipantStatus.None
        ) {
            updateParticipantAvatarLayoutParams()
        }
    }

    private suspend fun observeCameraStatus() {
        DeviceStore.shared().deviceState.cameraStatus.collect { cameraStatus ->
            val selfStatus = CallStore.shared.observerState.selfInfo.value.status
            if (selfStatus == CallParticipantStatus.Accept) {
                return@collect
            }
            val isCameraClose = cameraStatus == DeviceStatus.OFF
            imageBackground.visibility = if (isCameraClose) View.VISIBLE else View.GONE
        }
    }

    private suspend fun observeSelfInfo() {
        CallStore.shared.observerState.selfInfo.collect { selfInfo ->
            val mediaType = CallStore.shared.observerState.activeCall.value.mediaType
            if (mediaType == CallMediaType.Audio) {
                return@collect
            }
            if (selfInfo.status == CallParticipantStatus.Accept && smallVideoContainer.visibility == GONE) {
                updateUserInfoView(false)
                setupSmallVideoView(localVideoView)
                setupBigVideoView(remoteVideoView)
                imageBackground.visibility = View.GONE
            }
        }
    }

    private suspend fun observeParticipantInfo() {
        CallStore.shared.observerState.allParticipants.collect { allParticipants ->
            allParticipants.forEach {
                val remoteParticipantId = remoteVideoView?.getParticipantId()
                if (it.id == remoteParticipantId) {
                    textUserName.text = it.name
                }
            }
        }
    }

    private fun initView() {
        setBackgroundColor(android.graphics.Color.TRANSPARENT)
        bigVideoContainer = FrameLayout(context).apply {
            visibility = GONE
            outlineProvider = containerOutline
            setOnClickListener(containerClick)
        }
        val bigVideoParams = ConstraintLayout.LayoutParams(
            ViewGroup.LayoutParams.MATCH_PARENT,
            ViewGroup.LayoutParams.MATCH_PARENT
        )
        addView(bigVideoContainer, bigVideoParams)

        smallVideoContainer = FrameLayout(context).apply {
            visibility = GONE
            setOnClickListener(containerClick)
            // 小窗圆角裁剪：用 setRoundRect（Outline.canClip()==true）确保 TextureView 视频画面也被裁出圆角。
            outlineProvider = containerOutline
            clipToOutline = true
        }
        val smallVideoParams = ConstraintLayout.LayoutParams(
            dip2px(SMALL_VIEW_WIDTH_DP),
            dip2px(SMALL_VIEW_HEIGHT_DP)
        ).apply {
            topMargin = dip2px(SMALL_VIEW_MARGIN_TOP_DP)
            setMarginEnd(dip2px(SMALL_VIEW_MARGIN_END_DP))
            topToTop = ConstraintLayout.LayoutParams.PARENT_ID
            endToEnd = ConstraintLayout.LayoutParams.PARENT_ID
        }
        addView(smallVideoContainer, smallVideoParams)
        imageBackground = ImageView(context).apply {
            scaleType = ImageView.ScaleType.CENTER_CROP
            visibility = GONE
        }
        val backgroundParams = ConstraintLayout.LayoutParams(
            ViewGroup.LayoutParams.MATCH_PARENT,
            ViewGroup.LayoutParams.MATCH_PARENT
        )
        addView(imageBackground, backgroundParams)

        val guideline = androidx.constraintlayout.widget.Guideline(context).apply {
            id = View.generateViewId()
        }
        val guidelineParams = ConstraintLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT).apply {
            orientation = ConstraintLayout.LayoutParams.HORIZONTAL
        }
        addView(guideline, guidelineParams)
        guideline.setGuidelinePercent(0.3f)

        val avatarSize = dip2px(100f)
        val avatarRound = dip2px(AVATAR_ROUND_DP)

        imageAvatar = CallAvatarView(context).apply {
            id = View.generateViewId()
            visibility = GONE
            round = avatarRound.toFloat()
        }
        val avatarParams = ConstraintLayout.LayoutParams(avatarSize, avatarSize).apply {
            bottomMargin = avatarRound
            topToTop = guideline.id
            startToStart = ConstraintLayout.LayoutParams.PARENT_ID
            endToEnd = ConstraintLayout.LayoutParams.PARENT_ID
        }
        addView(imageAvatar, avatarParams)

        textUserName = TextView(context).apply {
            visibility = GONE
            ellipsize = android.text.TextUtils.TruncateAt.END
            maxLines = 1
            setTextColor(COLOR_WHITE)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, TEXT_SIZE_SP)
        }
        val nameParams = ConstraintLayout.LayoutParams(
            ViewGroup.LayoutParams.WRAP_CONTENT,
            ViewGroup.LayoutParams.WRAP_CONTENT
        ).apply {
            topToBottom = imageAvatar.id
            startToStart = ConstraintLayout.LayoutParams.PARENT_ID
            endToEnd = ConstraintLayout.LayoutParams.PARENT_ID
        }
        addView(textUserName, nameParams)

        // 大窗/空白点击冒泡到根容器，驱动控制栏显隐；小窗有独立点击消费，不冒泡至此。
        setOnClickListener { onViewTap?.invoke() }
    }

    private fun setParticipantViews() {
        val state = CallStore.shared.observerState
        val selfId = state.selfInfo.value.id
        val activeCall = state.activeCall.value
        val inviteeId = activeCall.inviteeIds.firstOrNull()
        val remoteParticipantId = state.allParticipants.value.firstOrNull { it.id != selfId }?.id
            ?: if (selfId == inviteeId) activeCall.inviterId else inviteeId ?: activeCall.inviterId
        localVideoView = CallParticipantView(context, selfId)
        localVideoView?.setParticipantsAvatar(avatarPath)
        remoteVideoView = CallParticipantView(context, remoteParticipantId)
        remoteVideoView?.setParticipantsAvatar(avatarPath)
    }

    private fun setParticipantViewContainerByMediaType() {
        val mediaType = CallStore.shared.observerState.activeCall.value.mediaType
        val selfStatus = CallStore.shared.observerState.selfInfo.value.status

        if (mediaType == CallMediaType.Audio) {
            updateUserInfoView(true)
            bigVideoContainer.visibility = GONE
            smallVideoContainer.visibility = GONE
        } else if (mediaType == CallMediaType.Video) {
            bigVideoContainer.visibility = VISIBLE
            when (selfStatus) {
                CallParticipantStatus.Waiting -> {
                    updateUserInfoView(true)
                    smallVideoContainer.visibility = GONE
                    setupBigVideoView(localVideoView)
                }
                CallParticipantStatus.Accept -> {
                    updateUserInfoView(false)
                    smallVideoContainer.visibility = VISIBLE
                    setupBigVideoView(remoteVideoView)
                    setupSmallVideoView(localVideoView)
                }
                CallParticipantStatus.None -> {}
            }
        }
    }

    private fun setupBigVideoView(videoView: CallParticipantView?) {
        videoView ?: return
        removeViewFromParent(videoView)
        bigVideoContainer.removeAllViews()
        bigVideoContainer.addView(videoView)
        updateParticipantAvatarLayoutParams()
    }

    private fun setupSmallVideoView(videoView: CallParticipantView?) {
        videoView ?: return
        updateSmallViewSize()
        removeViewFromParent(videoView)
        smallVideoContainer.removeAllViews()
        smallVideoContainer.addView(videoView)
        smallVideoContainer.visibility = VISIBLE
        updateParticipantAvatarLayoutParams()
    }

    private fun updateParticipantAvatarLayoutParams() {
        val state = CallStore.shared.observerState
        val selfStatus = state.selfInfo.value.status
        if (state.activeCall.value.mediaType != CallMediaType.Video || selfStatus == CallParticipantStatus.None) {
            return
        }
        val selfIsLarge = selfStatus == CallParticipantStatus.Waiting || isViewReversed
        val availableWidth = if (width > 0) width else resources.displayMetrics.widthPixels
        val largeAvatarSize = (availableWidth * LARGE_AVATAR_WIDTH_RATIO + 0.5f).toInt()
        val smallAvatarSize = dip2px(SMALL_VIEW_WIDTH_DP * SMALL_AVATAR_WIDTH_RATIO)
        val localAvatarSize = if (selfIsLarge) largeAvatarSize else smallAvatarSize
        val remoteAvatarSize = if (selfIsLarge) smallAvatarSize else largeAvatarSize
        localVideoView?.setParticipantsAvatarLayoutParams(true, localAvatarSize, localAvatarSize, localAvatarSize / 2f)
        remoteVideoView?.setParticipantsAvatarLayoutParams(true, remoteAvatarSize, remoteAvatarSize, remoteAvatarSize / 2f)
    }

    private fun switchVideoContainer() {
        val self = CallStore.shared.observerState.selfInfo.value
        if (self.status == CallParticipantStatus.Accept) {
            isViewReversed = !isViewReversed
            swapVideoContainers()
            updateParticipantAvatarLayoutParams()
        }
    }

    /**
     * 大小窗互切：不搬视频 view，只对调两个容器的角色（位置 / 大小 / 圆角 / 层级）。
     *
     * 为什么不用 removeView + addView：TUIVideoView 基于 TXCloudVideoView，view 一旦脱离窗口，
     * 内部渲染面（Surface / SurfaceTexture）就被销毁，重新挂上后要等新渲染面就绪并重绑、再出首帧，
     * 这段空白就是切换时大窗「黑一下」。两个视频 view 留在各自的容器里，渲染面不销毁，只是容器被缩放 / 移位。
     */
    private fun swapVideoContainers() {
        val oldBig = bigVideoContainer
        val oldSmall = smallVideoContainer
        val bigParams = oldBig.layoutParams
        val smallParams = oldSmall.layoutParams
        oldBig.layoutParams = smallParams
        oldSmall.layoutParams = bigParams
        bigVideoContainer = oldSmall
        smallVideoContainer = oldBig
        // 圆角只留给现在的小窗；大窗不裁
        oldBig.clipToOutline = true
        oldSmall.clipToOutline = false
        oldBig.invalidateOutline()
        oldSmall.invalidateOutline()
        // 小窗必须盖在大窗上面。bringChildToFront 只调整绘制顺序，不会让子 view 脱离窗口。
        bringChildToFront(smallVideoContainer)
    }

    private fun updateSmallViewSize() {
        val layoutParams = smallVideoContainer.layoutParams
        layoutParams?.width = dip2px(SMALL_VIEW_WIDTH_DP)
        layoutParams?.height = dip2px(SMALL_VIEW_HEIGHT_DP)
        smallVideoContainer.layoutParams = layoutParams
    }

    private fun removeViewFromParent(view: View?) {
        if (view?.parent != null) {
            (view.parent as ViewGroup).removeView(view)
        }
    }

    private fun dip2px(dpValue: Float): Int {
        val scale = context.resources.displayMetrics.density
        return (dpValue * scale + 0.5f).toInt()
    }

    private fun setBackground() {
        val selfStatus = CallStore.shared.observerState.selfInfo.value.status
        val isCameraClose = DeviceStore.shared().deviceState.cameraStatus.value == DeviceStatus.OFF
        val mediaType = CallStore.shared.observerState.activeCall.value.mediaType
        if (mediaType == CallMediaType.Video) {
            imageBackground.visibility = if (selfStatus == CallParticipantStatus.Waiting && isCameraClose) VISIBLE else GONE
        } else {
            imageBackground.visibility = VISIBLE
        }
        val remoteParticipantId = remoteVideoView?.getParticipantId()
        if (!remoteParticipantId.isNullOrEmpty() && backgroundRequestedFor != remoteParticipantId) {
            backgroundRequestedFor = remoteParticipantId
            V2TIMManager.getInstance().getUsersInfo(
                listOf(remoteParticipantId),
                object : V2TIMValueCallback<List<V2TIMUserFullInfo>> {
                    override fun onSuccess(infoList: List<V2TIMUserFullInfo>?) {
                        val faceUrl = infoList?.firstOrNull()?.faceUrl.orEmpty()
                        if (faceUrl.isEmpty()) {
                            CallBackgroundBlur.loadBackgroundWithBlur(imageBackground, CallViewAssets.defaultAvatarImage)
                            return
                        }
                        CallImageLoader.loadToFile(context, faceUrl) { path ->
                            CallBackgroundBlur.loadBackgroundWithBlur(imageBackground, path)
                        }
                    }

                    override fun onError(code: Int, desc: String?) {
                        backgroundRequestedFor = ""
                        imageBackground.setColorFilter(COLOR_BLUR_MASK)
                    }
                }
            )
        }
    }

    private fun updateUserInfoView(show: Boolean) {
        val visibility = if (show) VISIBLE else GONE
        val isVideoWaiting = show
            && CallStore.shared.observerState.activeCall.value.mediaType == CallMediaType.Video
            && CallStore.shared.observerState.selfInfo.value.status == CallParticipantStatus.Waiting
        imageAvatar.visibility = if (isVideoWaiting) GONE else visibility
        textUserName.visibility = if (isVideoWaiting) GONE else visibility
        val remoteParticipantId = remoteVideoView?.getParticipantId()
        if (show && !isVideoWaiting && !remoteParticipantId.isNullOrEmpty()) {
            imageAvatar.setUser(remoteParticipantId)
        }
    }

    fun markParticipantViewsReparenting() {
        localVideoView?.isReparenting = true
        remoteVideoView?.isReparenting = true
    }

    fun setParticipantsAvatar(avatars: Map<String, String>) {
        this.avatarPath = avatars
        remoteVideoView?.setParticipantsAvatar(avatars)
        localVideoView?.setParticipantsAvatar(avatars)
        setBackground()
        val selfCallStatus = CallStore.shared.observerState.selfInfo.value.status
        val mediaType = CallStore.shared.observerState.activeCall.value.mediaType
        if (selfCallStatus == CallParticipantStatus.Waiting) {
            updateUserInfoView(true)
            return
        }
        if (selfCallStatus == CallParticipantStatus.Accept && mediaType == CallMediaType.Audio) {
            updateUserInfoView(true)
        }
    }

    companion object {
        var viewReversed: Boolean = false

        private const val SMALL_VIEW_WIDTH_DP = 120f
        private const val SMALL_VIEW_HEIGHT_DP = 180f
        private const val SMALL_VIEW_MARGIN_TOP_DP = 100f
        private const val SMALL_VIEW_MARGIN_END_DP = 20f
        private const val SMALL_VIEW_CORNER_RADIUS_DP = 12f
        private const val AVATAR_ROUND_DP = 12f
        private const val LARGE_AVATAR_WIDTH_RATIO = 0.3f
        private const val SMALL_AVATAR_WIDTH_RATIO = 0.64f

        private const val COLOR_WHITE = 0xFFFFFFFF.toInt()
        private const val TEXT_SIZE_SP = 18f
        private const val COLOR_BLUR_MASK = 0x8022262E.toInt()
    }
}
