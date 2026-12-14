package uts.sdk.modules.atomicx.kotlin.callview

import android.content.Context
import android.graphics.drawable.GradientDrawable
import android.transition.ChangeBounds
import android.transition.TransitionManager
import android.view.View
import android.view.ViewGroup
import android.view.animation.DecelerateInterpolator
import android.widget.FrameLayout
import android.widget.ImageView
import com.tencent.imsdk.v2.V2TIMManager
import com.tencent.imsdk.v2.V2TIMUserFullInfo
import com.tencent.imsdk.v2.V2TIMValueCallback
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
 * 多人栅格容器（对齐原生 impl.view.call.grid.CallGridView / iOS CallGirdView）：
 * - 背景分两层兜底（对齐设计稿 §6.46「没有画面时背景 = 头像放大模糊」）：
 *   · 头像高斯模糊底（imageBackground）：取本人头像（设计稿 --blur-self）做模糊 + 深色遮罩，
 *     与 CallFloatView 同套（CallBackgroundBlur）。格子铺满时被盖住，仅在空隙/等待/无画面时露出。
 *   · 深蓝灰渐变底（--bg-dark：#1D222A → #0E0F13）：作为模糊图未就绪/无头像时的二级兜底，
 *     也避免 uniapp nvue 宿主不提供页面渐变、留透明透出 webview 纯黑。
 * - self 占首格，聚焦格保持首位
 * - 点击规则：2..4 人点非首格移动置顶并聚焦，点首格切换聚焦；其余点击切换该格聚焦
 * - 新聚焦格 zoom-pop 反馈；成员增删 fade/scale 过渡
 */
class CallGridView(context: Context) : FrameLayout(context) {

    private val logger = CallViewLogger.getLogger("CallGridView")

    private var subscribeStateJob: Job? = null
    private val imageBackground: ImageView
    private val gridLayout: CallGridLayout
    private val participants = ArrayList<CallParticipantView>()
    private var firstSlotUserId: String = ""
    private var focusedUserId: String = ""

    // 点击栅格空隙（非参与者格子）时回调，驱动宿主切换控制栏显隐（方案 C）。
    // 点击参与者格子只做聚焦切换，不触发此回调，避免点人连带收起按钮面板。
    var onViewTap: (() -> Unit)? = null

    // 字幕区上沿变化回调（逻辑 px）：由 CallGridLayout 几何更新驱动，上抛给宿主让字幕区高度跟随画面。
    var onCaptionTopChanged: ((Float) -> Unit)? = null
    private var lastCaptionTopPx: Int = -1

    private var avatarPath: Map<String, String> = mapOf()
    private var networkQualityIconPath: Map<NetworkQuality, String> = mapOf()
    private var waitingAnimationPath: String = ""
    private var volumeLevelIconPath: Map<VolumeLevel, String> = mapOf()

    init {
        background = GradientDrawable(
            GradientDrawable.Orientation.TOP_BOTTOM,
            intArrayOf(COLOR_BG_TOP, COLOR_BG_BOTTOM)
        )
        // 头像高斯模糊底，铺在渐变之上、栅格之下；默认不拦截触摸，点击仍由格子/根容器处理。
        imageBackground = ImageView(context).apply {
            scaleType = ImageView.ScaleType.CENTER_CROP
        }
        addView(imageBackground, LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.MATCH_PARENT))
        gridLayout = CallGridLayout(context, null)
        addView(gridLayout, LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.MATCH_PARENT))
        // 栅格空隙（格子之间/外侧）点击冒泡到此，驱动控制栏显隐；格子自身点击由 CallParticipantView 消费。
        setOnClickListener { onViewTap?.invoke() }
        // 几何更新（大小窗切换 / 人数变化）时把字幕区上沿由物理 px 换算成逻辑 px 上抛，去重避免每帧重复回调。
        gridLayout.onGeometryChanged = { layout ->
            val topPx = layout.captionTopPx
            if (topPx != lastCaptionTopPx) {
                lastCaptionTopPx = topPx
                onCaptionTopChanged?.invoke(topPx / resources.displayMetrics.density)
            }
        }
        seedParticipants()
    }

    override fun onAttachedToWindow() {
        super.onAttachedToWindow()
        setBackgroundBlur()
        subscribeStateJob = CoroutineScope(Dispatchers.Main).launch {
            supervisorScope {
                launch {
                    CallStore.shared.observerState.allParticipants.collect {
                        applyParticipantOrder(buildParticipantPairs())
                    }
                }
            }
        }
    }

    override fun onDetachedFromWindow() {
        subscribeStateJob?.cancel()
        subscribeStateJob = null
        for (index in 0 until gridLayout.childCount) {
            gridLayout.getChildAt(index).animate().cancel()
        }
        gridLayout.onGeometryChanged = null
        super.onDetachedFromWindow()
    }

    private fun seedParticipants() {
        applyParticipantOrder(buildParticipantPairs())
    }

    /**
     * 成员表就绪后，状态与顺序只由 allParticipants 决定（对齐 iOS `CallGridView.seedParticipants()`
     * 与鸿蒙 `CallGridController`）；`inviteeIds` 只在成员表还没到位时播种一次。
     * 邀请名单是通话级的、拒绝/挂断后不会缩小，若每次都拿它补人，离开的成员会被重新算成 Waiting。
     */
    private fun buildParticipantPairs(): List<Pair<String, CallParticipantStatus>> {
        val state = CallStore.shared.observerState
        val members = state.allParticipants.value
        if (members.isNotEmpty()) {
            val pairs = members.map { it.id to it.status }.toMutableList()
            val selfId = state.selfInfo.value.id
            if (selfId.isNotEmpty() && pairs.none { it.first == selfId }) {
                pairs.add(selfId to state.selfInfo.value.status)
            }
            return pairs
        }
        val call = state.activeCall.value
        return (listOf(call.inviterId) + call.inviteeIds)
            .filter { it.isNotEmpty() }
            .distinct()
            .map { it to CallParticipantStatus.Waiting }
    }

    private fun buildOrderedIds(idStatusPairs: List<Pair<String, CallParticipantStatus>>): List<String> {
        val state = CallStore.shared.observerState
        val selfId = state.selfInfo.value.id
        val active = idStatusPairs.filter { it.second != CallParticipantStatus.None }.map { it.first }
        if (active.isEmpty()) {
            firstSlotUserId = ""
            focusedUserId = ""
            return emptyList()
        }
        if (firstSlotUserId.isNotEmpty() && !active.contains(firstSlotUserId)) {
            firstSlotUserId = ""
        }
        if (focusedUserId.isNotEmpty() && !active.contains(focusedUserId)) {
            focusedUserId = ""
        }
        if (firstSlotUserId.isNotEmpty()) {
            return listOf(firstSlotUserId) + active.filter { it != firstSlotUserId }
        }
        val ordered = if (selfId.isNotEmpty() && active.contains(selfId)) {
            listOf(selfId) + active.filter { it != selfId }
        } else {
            active
        }
        firstSlotUserId = ordered.firstOrNull().orEmpty()
        return ordered
    }

    private fun applyParticipantOrder(pairs: List<Pair<String, CallParticipantStatus>>) {
        val orderedIds = buildOrderedIds(pairs)
        val statusById = pairs.toMap()
        val currentIds = participants.map { it.getParticipantId() }
        if (currentIds != orderedIds) {
            beginGridTransition()

            val leaving = participants.filter { it.getParticipantId() !in orderedIds }
            val reordered = ArrayList<CallParticipantView>()
            for (id in orderedIds) {
                val existing = participants.firstOrNull { it.getParticipantId() == id }
                if (existing != null) {
                    reordered.add(existing)
                } else {
                    logger.info("add new participant=$id")
                    val created = createParticipantView(id, statusById[id] ?: CallParticipantStatus.None)
                    reordered.add(created)
                    gridLayout.addView(created, LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.MATCH_PARENT))
                    animateIn(created)
                }
            }
            participants.clear()
            participants.addAll(reordered)

            for (view in leaving) {
                logger.info("remove participant=${view.getParticipantId()}")
                participants.remove(view)
                animateOutAndRemove(view)
            }

            gridLayout.submitOrder(ArrayList(participants))
        }

        for (view in participants) {
            view.setParticipantStatus(statusById[view.getParticipantId()] ?: CallParticipantStatus.None)
        }
        syncFocusIndex(animated = false, previousFocused = focusedUserId)
    }

    private fun createParticipantView(id: String, status: CallParticipantStatus): CallParticipantView {
        val view = CallParticipantView(context, id)
        view.setGridCell(true)
        view.setParticipantsAvatarLayoutParams(true, LayoutParams.MATCH_PARENT, LayoutParams.MATCH_PARENT, 0f)
        view.setParticipantsAvatar(avatarPath)
        view.setVolumeLevelIcons(volumeLevelIconPath)
        view.setNetworkQualityIcons(networkQualityIconPath)
        view.setWaitingAnimation(waitingAnimationPath)
        view.setParticipantStatus(status)
        view.setOnClickListener { handleTapOnParticipant(id) }
        return view
    }

    private fun handleTapOnParticipant(id: String) {
        val index = participants.indexOfFirst { it.getParticipantId() == id }
        if (index < 0) {
            return
        }
        val count = participants.size
        val previousFocused = focusedUserId
        if (count in 2..4) {
            if (index == 0) {
                focusedUserId = if (previousFocused == id) "" else id
            } else {
                firstSlotUserId = id
                focusedUserId = id
                beginGridTransition()
                val mover = participants.removeAt(index)
                participants.add(0, mover)
                gridLayout.submitOrder(ArrayList(participants))
            }
        } else {
            focusedUserId = if (previousFocused == id) "" else id
        }
        syncFocusIndex(animated = true, previousFocused = previousFocused)
    }

    private fun syncFocusIndex(animated: Boolean, previousFocused: String? = null) {
        val targetIndex = participants.indexOfFirst { it.getParticipantId() == focusedUserId }
        val changed = gridLayout.showLargeViewIndex != (if (targetIndex >= 0) targetIndex else CallGridLayout.DEFAULT_INDEX)
        if (animated && changed) {
            beginGridTransition()
        }
        gridLayout.showLargeViewIndex = if (targetIndex >= 0) targetIndex else CallGridLayout.DEFAULT_INDEX
        if (targetIndex >= 0 && previousFocused != null && previousFocused != focusedUserId) {
            playZoomPop(targetIndex)
        }
    }

    private fun playZoomPop(cellIndex: Int) {
        val targetUserId = participants.getOrNull(cellIndex)?.getParticipantId() ?: return
        gridLayout.post {
            // 捕获用户 ID，避免 post 执行前成员增删导致动画落到错格。
            val cell = participants.firstOrNull { it.getParticipantId() == targetUserId } ?: return@post
            cell.animate().cancel()
            cell.scaleX = 0.88f
            cell.scaleY = 0.88f
            cell.alpha = 0.6f
            cell.animate()
                .scaleX(1f)
                .scaleY(1f)
                .alpha(1f)
                .setDuration(ZOOM_POP_DURATION_MS)
                .setInterpolator(DecelerateInterpolator())
                .start()
        }
    }

    private fun animateIn(view: View) {
        view.alpha = 0f
        view.scaleX = 0.5f
        view.scaleY = 0.5f
        view.animate().alpha(1f).scaleX(1f).scaleY(1f).setDuration(GRID_TRANSITION_DURATION_MS).start()
    }

    private fun animateOutAndRemove(view: View) {
        view.animate().cancel()
        view.animate()
            .alpha(0f)
            .scaleX(0.5f)
            .scaleY(0.5f)
            .setDuration(GRID_TRANSITION_DURATION_MS)
            .withEndAction {
                (view.parent as? ViewGroup)?.removeView(view)
            }
            .start()
    }

    private fun beginGridTransition() {
        val transition = ChangeBounds().setDuration(GRID_TRANSITION_DURATION_MS)
        TransitionManager.beginDelayedTransition(gridLayout, transition)
    }

    /**
     * 多人场景背景底：取本人头像（设计稿 --blur-self）做高斯模糊 + 深色遮罩，与 CallFloatView 同套。
     * 无 faceUrl / 拉取失败时回退默认头像；CallBackgroundBlur 内部再失败只打遮罩，此时自然露出渐变兜底。
     */
    private fun setBackgroundBlur() {
        val selfId = CallStore.shared.observerState.selfInfo.value.id
        if (selfId.isEmpty()) {
            CallBackgroundBlur.loadBackgroundWithBlur(imageBackground, CallViewAssets.defaultAvatarImage)
            return
        }
        V2TIMManager.getInstance().getUsersInfo(
            listOf(selfId),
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
                    CallBackgroundBlur.loadBackgroundWithBlur(imageBackground, CallViewAssets.defaultAvatarImage)
                }
            }
        )
    }

    fun markParticipantViewsReparenting() {
        participants.forEach { it.isReparenting = true }
    }

    fun setParticipantsAvatar(avatars: Map<String, String>) {
        this.avatarPath = avatars
        participants.forEach { it.setParticipantsAvatar(avatars) }
    }

    fun setWaitingAnimation(path: String) {
        this.waitingAnimationPath = path
        participants.forEach { it.setWaitingAnimation(path) }
    }

    fun setVolumeLevelIcons(icons: Map<VolumeLevel, String>) {
        this.volumeLevelIconPath = icons
        participants.forEach { it.setVolumeLevelIcons(icons) }
    }

    fun setNetworkQualityIcons(icons: Map<NetworkQuality, String>) {
        this.networkQualityIconPath = icons
        participants.forEach { it.setNetworkQualityIcons(icons) }
    }

    companion object {
        private const val GRID_TRANSITION_DURATION_MS = 250L
        private const val ZOOM_POP_DURATION_MS = 180L
        // 对齐设计稿 general/theme.css：无画面底色 #1D222A → --bg-dark #0E0F13（180deg 渐变）
        private const val COLOR_BG_TOP = 0xFF1D222A.toInt()
        private const val COLOR_BG_BOTTOM = 0xFF0E0F13.toInt()
    }
}
