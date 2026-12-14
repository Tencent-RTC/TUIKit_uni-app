package uts.sdk.modules.atomicx.kotlin.callview

import android.content.Context
import android.graphics.Color
import android.graphics.Outline
import android.os.SystemClock
import android.util.TypedValue
import android.view.View
import android.view.ViewGroup
import android.view.ViewOutlineProvider
import android.widget.FrameLayout
import android.widget.TextView
import androidx.constraintlayout.widget.ConstraintLayout
import io.trtc.tuikit.atomicxcore.api.call.CallMediaType
import io.trtc.tuikit.atomicxcore.api.call.CallParticipantStatus
import io.trtc.tuikit.atomicxcore.api.call.CallStore
import io.trtc.tuikit.atomicxcore.api.device.NetworkQuality
import io.trtc.tuikit.atomicxcore.api.view.VolumeLevel
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.launch
import kotlinx.coroutines.supervisorScope

/**
 * 画中画布局容器（对齐原生 impl.view.call.pip.CallPipView）：
 * 单人展示对端/自己画面，多人跟随音量切换当前展示者，并显示通话时长。
 */
class CallPipView(context: Context) : ConstraintLayout(context) {
    private val logger: CallViewLogger = CallViewLogger.getLogger("CallPipView")
    private val context = context.applicationContext

    private var subscribeStateJob: Job? = null
    private lateinit var videoContainer: FrameLayout
    private lateinit var smallVideoContainer: FrameLayout
    private lateinit var textCallDuration: TextView
    private var showingUserId: String = ""
    private var videoView: CallParticipantView? = null
    private var smallVideoView: CallParticipantView? = null
    private val speakerViews: MutableMap<String, CallParticipantView> = mutableMapOf()
    private var lastSpeakerId: String = ""
    private var lastSpeakerSwitchElapsed: Long = 0L
    private var waitingText: String = ""

    private var participantAvatarPath: Map<String, String> = mapOf()
    private var volumeLevelIconPath: Map<VolumeLevel, String> = mapOf()
    private var networkQualityIconPath: Map<NetworkQuality, String> = mapOf()

    init {
        initView()
    }

    override fun onAttachedToWindow() {
        super.onAttachedToWindow()
        updateView()
        updateCallDurationView()
        registerObserver()
    }

    override fun onDetachedFromWindow() {
        super.onDetachedFromWindow()
        subscribeStateJob?.cancel()
        resetVideoContainer()
    }

    private fun registerObserver() {
        subscribeStateJob = CoroutineScope(Dispatchers.Main).launch {
            supervisorScope {
                launch { observeSelfStatus() }
                launch { observeDuration() }
                launch { observeParticipants() }
                launch { observeSpeakerVolume() }
            }
        }
    }

    private suspend fun observeSelfStatus() {
        CallStore.shared.observerState.selfInfo.collect {
            updateView()
        }
    }

    private suspend fun observeDuration() {
        CallStore.shared.observerState.activeCall.collect {
            updateCallDurationView()
        }
    }

    private suspend fun observeParticipants() {
        CallStore.shared.observerState.allParticipants.collect {
            updateView()
        }
    }

    private suspend fun observeSpeakerVolume() {
        CallStore.shared.observerState.speakerVolumes.collect {
            updateView()
        }
    }

    private fun initView() {
        // 悬浮窗整体做圆角裁剪（对齐原生 CallGridLayout 的 ViewOutlineProvider + clipToOutline 绘制策略）
        val cornerRadius = dip2px(CORNER_RADIUS_DP).toFloat()
        outlineProvider = object : ViewOutlineProvider() {
            override fun getOutline(view: View, outline: Outline) {
                outline.setRoundRect(0, 0, view.width, view.height, cornerRadius)
            }
        }
        clipToOutline = true

        // 悬浮窗底色用深色兜底而非透明：视频流（SurfaceView）在切窗后重建、首帧到达前该区域无内容，
        // 若底色透明会直接透出背后桌面形成「概率性透明」。深色兜底可保证空窗期显示为通话背景色而非穿透。
        val innerLayout = ConstraintLayout(context).apply {
            setBackgroundColor(COLOR_PIP_BACKGROUND)
        }
        val innerLayoutParams = ConstraintLayout.LayoutParams(
            ViewGroup.LayoutParams.MATCH_PARENT,
            ViewGroup.LayoutParams.MATCH_PARENT
        ).apply {
            topToTop = ConstraintLayout.LayoutParams.PARENT_ID
            bottomToBottom = ConstraintLayout.LayoutParams.PARENT_ID
            startToStart = ConstraintLayout.LayoutParams.PARENT_ID
            endToEnd = ConstraintLayout.LayoutParams.PARENT_ID
        }
        addView(innerLayout, innerLayoutParams)

        videoContainer = FrameLayout(context)
        val videoContainerParams = ConstraintLayout.LayoutParams(
            ViewGroup.LayoutParams.MATCH_PARENT,
            ViewGroup.LayoutParams.MATCH_PARENT
        )
        innerLayout.addView(videoContainer, videoContainerParams)

        smallVideoContainer = FrameLayout(context)
        smallVideoContainer.outlineProvider = object : ViewOutlineProvider() {
            override fun getOutline(view: View, outline: Outline) {
                outline.setRoundRect(0, 0, view.width, view.height, dip2px(SMALL_CORNER_RADIUS_DP).toFloat())
            }
        }
        smallVideoContainer.clipToOutline = true
        smallVideoContainer.visibility = View.GONE
        val smallParams = ConstraintLayout.LayoutParams(
            dip2px(SMALL_FLOAT_WIDTH_DP),
            dip2px(SMALL_FLOAT_HEIGHT_DP)
        ).apply {
            endToEnd = ConstraintLayout.LayoutParams.PARENT_ID
            topToTop = ConstraintLayout.LayoutParams.PARENT_ID
            setMarginEnd(dip2px(SMALL_FLOAT_MARGIN_END_DP))
            topMargin = dip2px(SMALL_FLOAT_MARGIN_TOP_DP)
        }
        innerLayout.addView(smallVideoContainer, smallParams)

        textCallDuration = TextView(context).apply {
            gravity = android.view.Gravity.CENTER
            setTextColor(Color.WHITE)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 12f)
        }
        val textParams = ConstraintLayout.LayoutParams(
            ViewGroup.LayoutParams.WRAP_CONTENT,
            ViewGroup.LayoutParams.WRAP_CONTENT
        ).apply {
            bottomMargin = dip2px(TEXT_VIEW_MARGIN_BOTTOM_DP)
            bottomToBottom = ConstraintLayout.LayoutParams.PARENT_ID
            startToStart = ConstraintLayout.LayoutParams.PARENT_ID
            endToEnd = ConstraintLayout.LayoutParams.PARENT_ID
        }
        innerLayout.addView(textCallDuration, textParams)
    }

    private fun updateView() {
        val state = CallStore.shared.observerState
        val self = state.selfInfo.value
        logger.info("updateView self status=${self.status}")
        if (self.status == CallParticipantStatus.None) return

        val waiting = self.status == CallParticipantStatus.Waiting
        val connected = self.status == CallParticipantStatus.Accept
        val dual = connected && !isMultiCall()
            && state.activeCall.value.mediaType == CallMediaType.Video
        textCallDuration.text = when {
            waiting -> waitingText
            connected -> formatSecondsTo00(state.activeCall.value.duration.toInt())
            else -> ""
        }
        textCallDuration.visibility = if (textCallDuration.text.isEmpty()) View.GONE else View.VISIBLE
        smallVideoContainer.visibility = if (dual) View.VISIBLE else View.GONE

        if (waiting) {
            clearSpeakerViews()
            showingUserId = self.id
            bindVideoView(videoContainer, videoView, self.id, false)?.let { videoView = it }
            clearSmallVideoView()
            return
        }
        if (dual) {
            val remote = resolveRemoteUserId()
            if (remote.isEmpty()) return
            clearSpeakerViews()
            val big = if (CallFloatView.viewReversed) self.id else remote
            val small = if (CallFloatView.viewReversed) remote else self.id
            showingUserId = big
            bindVideoView(videoContainer, videoView, big, false)?.let { videoView = it }
            bindVideoView(smallVideoContainer, smallVideoView, small, true)?.let { smallVideoView = it }
            return
        }
        clearSingleVideoView()
        showingUserId = resolveSpeaker(self.id)
        bindSpeakerView(showingUserId)
        clearSmallVideoView()
    }

    private fun resolveRemoteUserId(): String {
        val state = CallStore.shared.observerState
        val selfId = state.selfInfo.value.id
        val call = state.activeCall.value
        if (call.inviteeIds.isEmpty()) {
            logger.error("inviteeIds is empty")
            return ""
        }
        val inviteeId = call.inviteeIds.first()
        return if (selfId == inviteeId) call.inviterId else inviteeId
    }

    private fun resolveSpeaker(selfId: String): String {
        val state = CallStore.shared.observerState
        val ids = state.allParticipants.value.map { it.id }.toSet()
        var candidate = ""
        var maxVolume = MIN_AUDIO_VOLUME
        for ((speakerId, volume) in state.speakerVolumes.value) {
            if (volume > maxVolume && (ids.isEmpty() || ids.contains(speakerId))) {
                maxVolume = volume
                candidate = speakerId
            }
        }
        if (candidate.isEmpty()) {
            if (lastSpeakerId.isNotEmpty() && (ids.isEmpty() || ids.contains(lastSpeakerId))) {
                return lastSpeakerId
            }
            lastSpeakerId = ids.firstOrNull { it != selfId } ?: selfId
            return lastSpeakerId
        }
        val now = SystemClock.elapsedRealtime()
        if (lastSpeakerSwitchElapsed > 0L && now - lastSpeakerSwitchElapsed < MIN_SPEAKER_DISPLAY_INTERVAL_MS
            && lastSpeakerId.isNotEmpty() && (ids.isEmpty() || ids.contains(lastSpeakerId))
        ) {
            return lastSpeakerId
        }
        lastSpeakerSwitchElapsed = now
        lastSpeakerId = candidate
        return candidate
    }

    private fun bindVideoView(
        container: FrameLayout,
        current: CallParticipantView?,
        pid: String,
        small: Boolean,
    ): CallParticipantView? {
        if (pid.isEmpty()) return current
        if (current?.getParticipantId() == pid) return current
        container.removeAllViews()
        val view = CallParticipantView(context, pid)
        val avatarSize = dip2px(if (small) SMALL_AVATAR_DP else AVATAR_WIDTH_DP)
        view.setParticipantsAvatarLayoutParams(true, avatarSize, avatarSize, avatarSize / 2f)
        view.setParticipantsAvatar(participantAvatarPath)
        view.setVolumeLevelIcons(volumeLevelIconPath)
        view.setNetworkQualityIcons(networkQualityIconPath)
        container.addView(view)
        container.visibility = View.VISIBLE
        return view
    }

    private fun bindSpeakerView(pid: String) {
        if (pid.isEmpty()) return
        var view = speakerViews[pid]
        if (view == null) {
            val created = CallParticipantView(context, pid)
            val avatarSize = dip2px(AVATAR_WIDTH_DP)
            created.setParticipantsAvatarLayoutParams(true, avatarSize, avatarSize, avatarSize / 2f)
            created.setParticipantsAvatar(participantAvatarPath)
            created.setVolumeLevelIcons(volumeLevelIconPath)
            created.setNetworkQualityIcons(networkQualityIconPath)
            videoContainer.addView(created)
            speakerViews[pid] = created
            view = created
        }
        val current = view ?: return
        for ((id, cached) in speakerViews) {
            cached.visibility = if (id == pid) View.VISIBLE else View.INVISIBLE
        }
        videoContainer.visibility = View.VISIBLE
        videoView = current
    }

    private fun clearSingleVideoView() {
        val current = videoView ?: return
        if (speakerViews[current.getParticipantId()] != null) return
        videoContainer.removeView(current)
        videoView = null
    }

    private fun clearSpeakerViews() {
        if (speakerViews.isEmpty()) return
        for (view in speakerViews.values) {
            videoContainer.removeView(view)
        }
        speakerViews.clear()
        lastSpeakerId = ""
        lastSpeakerSwitchElapsed = 0L
        videoView = null
    }

    private fun clearSmallVideoView() {
        smallVideoContainer.removeAllViews()
        smallVideoView = null
        smallVideoContainer.visibility = View.GONE
    }

    private fun updateCallDurationView() {
        updateView()
    }

    private fun formatSecondsTo00(timeSeconds: Int): String {
        val second = timeSeconds % 60
        val minuteTemp = timeSeconds / 60

        if (minuteTemp > 0) {
            val minute = minuteTemp % 60
            val hour = minuteTemp / 60

            return if (hour > 0) {
                val hourStr = if (hour >= 10) hour.toString() else "0$hour"
                val minuteStr = if (minute >= 10) minute.toString() else "0$minute"
                val secondStr = if (second >= 10) second.toString() else "0$second"
                "$hourStr:$minuteStr:$secondStr"
            } else {
                val minuteStr = if (minute >= 10) minute.toString() else "0$minute"
                val secondStr = if (second >= 10) second.toString() else "0$second"
                "$minuteStr:$secondStr"
            }
        } else {
            val secondStr = if (second >= 10) second.toString() else "0$second"
            return "00:$secondStr"
        }
    }

    private fun isMultiCall(): Boolean {
        val inviteeIdListSize = CallStore.shared.observerState.activeCall.value.inviteeIds.size
        val chatGroupId = CallStore.shared.observerState.activeCall.value.chatGroupId
        return (inviteeIdListSize > 1) || chatGroupId.isNotEmpty()
    }

    private fun dip2px(dpValue: Float): Int {
        val scale = context.resources.displayMetrics.density
        return (dpValue * scale + 0.5f).toInt()
    }

    private fun resetVideoContainer() {
        val views = mutableListOf<CallParticipantView>()
        videoView?.let { views.add(it) }
        smallVideoView?.let { views.add(it) }
        speakerViews.values.forEach { if (!views.contains(it)) views.add(it) }
        views.forEach { oldView ->
            if (oldView.parent != null) {
                (oldView.parent as? ViewGroup)?.removeView(oldView)
            }
            oldView.removeAllViews()
        }
        videoContainer.removeAllViews()
        smallVideoContainer.removeAllViews()
        videoView = null
        smallVideoView = null
        speakerViews.clear()
        lastSpeakerId = ""
        lastSpeakerSwitchElapsed = 0L
    }

    fun markParticipantViewsReparenting() {
        videoView?.isReparenting = true
        smallVideoView?.isReparenting = true
        for (view in speakerViews.values) {
            view.isReparenting = true
        }
    }

    fun setWaitingText(text: String) {
        waitingText = text
        updateView()
    }

    fun setParticipantsAvatar(avatars: Map<String, String>) {
        participantAvatarPath = avatars
        videoView?.setParticipantsAvatar(avatars)
        smallVideoView?.setParticipantsAvatar(avatars)
        for (view in speakerViews.values) {
            if (view !== videoView) view.setParticipantsAvatar(avatars)
        }
    }

    fun setVolumeLevelIcons(icons: Map<VolumeLevel, String>) {
        volumeLevelIconPath = icons
        videoView?.setVolumeLevelIcons(icons)
        smallVideoView?.setVolumeLevelIcons(icons)
        for (view in speakerViews.values) {
            if (view !== videoView) view.setVolumeLevelIcons(icons)
        }
    }

    fun setNetworkQualityIcons(icons: Map<NetworkQuality, String>) {
        networkQualityIconPath = icons
        videoView?.setNetworkQualityIcons(icons)
        smallVideoView?.setNetworkQualityIcons(icons)
        for (view in speakerViews.values) {
            if (view !== videoView) view.setNetworkQualityIcons(icons)
        }
    }

    companion object {
        private const val MIN_AUDIO_VOLUME = 10
        private const val MIN_SPEAKER_DISPLAY_INTERVAL_MS = 5000L
        private const val TEXT_VIEW_MARGIN_BOTTOM_DP = 6f
        private const val COLOR_PIP_BACKGROUND = 0xFF22262E.toInt()
        private const val CORNER_RADIUS_DP = 12f
        private const val AVATAR_WIDTH_DP = 40f
        private const val SMALL_FLOAT_WIDTH_DP = 38f
        private const val SMALL_FLOAT_HEIGHT_DP = 46f
        private const val SMALL_FLOAT_MARGIN_END_DP = 8f
        private const val SMALL_FLOAT_MARGIN_TOP_DP = 8f
        private const val SMALL_CORNER_RADIUS_DP = 5f
        private const val SMALL_AVATAR_DP = 20f
    }
}
