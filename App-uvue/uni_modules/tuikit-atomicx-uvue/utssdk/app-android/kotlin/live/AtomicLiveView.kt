package uts.sdk.modules.atomicx.kotlin

import android.annotation.SuppressLint
import android.content.Context
import android.graphics.Canvas
import android.graphics.Path
import android.graphics.Rect
import android.graphics.RectF
import android.os.Handler
import android.os.Looper
import android.util.AttributeSet
import android.view.MotionEvent
import android.view.View
import android.view.ViewGroup
import android.view.ViewGroup.LayoutParams.MATCH_PARENT
import android.widget.FrameLayout
import com.google.gson.Gson
import com.google.gson.reflect.TypeToken
import io.trtc.tuikit.atomicxcore.api.device.DeviceStatus
import io.trtc.tuikit.atomicxcore.api.live.LiveCanvas
import io.trtc.tuikit.atomicxcore.api.live.RegionInfo
import io.trtc.tuikit.atomicxcore.api.live.Role
import io.trtc.tuikit.atomicxcore.api.live.SeatInfo
import io.trtc.tuikit.atomicxcore.api.live.SeatUserInfo
import io.trtc.tuikit.atomicxcore.api.live.SuspendStatus
import io.trtc.tuikit.atomicxcore.api.login.LoginStore
import io.trtc.tuikit.atomicxcore.engine.EngineBridge
import java.lang.ref.WeakReference
import kotlin.math.roundToInt

/*
 * 与 atomicx-core 原生 `AtomicLiveView` / `AtomicLiveViewImpl` / `AtomicSeatLayout`（api/view、impl/view/live_view）保持一致的 uniapp 移植：
 *
 *  - 经 AtomicPusher（PUSH_VIEW，engine id 恒为 ""）/ AtomicPlayer（PLAY_VIEW，engine id 为 liveID）模块
 *    通过 queryLayout 拉取布局、bindView / unbindAllView 绑定渲染 view，
 *    订阅 layoutChanged / seatInfoChanged / userVolumeChanged 事件刷新。
 *  - 不再依赖 CoreViewModule（LiveCoreView 那一套）：不再注册 CoreViewModule.getLocalView、
 *    不再主动 DeviceModule.openLocalCamera，摄像头 / 远端流的绑定全部由 engine 的 ViewManager 完成。
 *  - 与原生的差异：未移植 AtomicLiveViewChangeAdapter（座位挂件），uniapp 侧用 vue 层叠加 UI。
 */

private const val TAG = "UTS-AtomicLiveView: "
private const val FEATURED_HOST_RIGHT_MARGIN_DP: Float = 12f
private const val FEATURED_HOST_TEMPLATE_ID: Int = 601
private const val MIX_STREAM_SEAT_INDEX = "-1"

enum class AtomicLiveViewType {
    PLAY_VIEW,
    PUSH_VIEW
}

// region seat layout model (对应 AtomicSeatLayout.kt)

internal enum class AtomicViewListMode(val value: Int) {
    SEAT_SINGLE(0),
    SEI_MIXED(1);

    companion object {
        fun parse(value: Int): AtomicViewListMode = values().firstOrNull { it.value == value } ?: SEI_MIXED
    }
}

internal data class AtomicSeatLayoutSnapshot(
    val canvas: LiveCanvas,
    val seatList: List<SeatInfo>
)

internal data class AtomicSeatLayout(
    val mode: AtomicViewListMode = AtomicViewListMode.SEAT_SINGLE,
    val canvas: LiveCanvas = LiveCanvas(),
    val seatList: List<SeatInfo> = emptyList()
)

internal data class AtomicTransform(val scale: Float, val compensateX: Float, val compensateY: Float)

internal data class AtomicMultiplied(val width: Float, val height: Float)

private val SeatInfo.atomicSeatKey: String get() = "${userInfo.liveID}_$index"

private val atomicGson: Gson = Gson()

@Suppress("UNCHECKED_CAST")
private fun parseJsonMap(json: String?): Map<String, Any>? {
    if (json.isNullOrEmpty()) {
        return null
    }
    return try {
        atomicGson.fromJson<Map<String, Any>>(json, object : TypeToken<Map<String, Any>>() {}.type)
    } catch (_: Exception) {
        null
    }
}

internal object AtomicSeatLayoutCodec {
    @Suppress("UNCHECKED_CAST")
    fun decodeLayout(json: Map<String, Any>): AtomicSeatLayout? {
        val canvasJson = json["canvas"] as? Map<String, Any> ?: return null
        val seatListJson = json["seatList"] as? List<*> ?: return null
        return AtomicSeatLayout(
            mode = AtomicViewListMode.parse(intOf(canvasJson, "mode")),
            canvas = decodeCanvas(canvasJson),
            seatList = seatListJson.mapNotNull { (it as? Map<String, Any>)?.let(::decodeSeat) }
        )
    }

    @Suppress("UNCHECKED_CAST")
    fun decodeSeat(json: Map<String, Any>): SeatInfo {
        val userJson = json["userInfo"] as? Map<String, Any> ?: emptyMap()
        val regionJson = json["region"] as? Map<String, Any> ?: emptyMap()
        return SeatInfo(
            index = intOf(json, "index"),
            isLocked = boolOf(json, "isLocked"),
            userInfo = decodeUser(userJson),
            region = decodeRegion(regionJson),
            isFeaturedHost = boolOf(json, "isFeaturedHost")
        )
    }

    private fun decodeCanvas(json: Map<String, Any>): LiveCanvas = LiveCanvas(
        w = intOf(json, "w"),
        h = intOf(json, "h"),
        templateID = intOf(json, "templateID")
    )

    private fun decodeUser(json: Map<String, Any>): SeatUserInfo = SeatUserInfo(
        userID = stringOf(json, "userID"),
        userName = stringOf(json, "userName"),
        avatarURL = stringOf(json, "avatarURL"),
        role = Role.parse(intOf(json, "role")),
        liveID = stringOf(json, "liveID"),
        microphoneStatus = DeviceStatus.parse(intOf(json, "microphoneStatus")),
        allowOpenMicrophone = boolOf(json, "allowOpenMicrophone"),
        cameraStatus = DeviceStatus.parse(intOf(json, "cameraStatus")),
        allowOpenCamera = boolOf(json, "allowOpenCamera"),
        userSuspendStatus = SuspendStatus.parse(intOf(json, "userSuspendStatus"))
    )

    private fun decodeRegion(json: Map<String, Any>): RegionInfo = RegionInfo(
        x = intOf(json, "x"),
        y = intOf(json, "y"),
        w = intOf(json, "w"),
        h = intOf(json, "h"),
        zorder = intOf(json, "zorder")
    )

    private fun intOf(json: Map<String, Any>, key: String): Int = (json[key] as? Number)?.toInt() ?: 0

    private fun boolOf(json: Map<String, Any>, key: String): Boolean =
        (json[key] as? Boolean) ?: (((json[key] as? Number)?.toInt() ?: 0) != 0)

    private fun stringOf(json: Map<String, Any>, key: String): String = json[key] as? String ?: ""
}

private fun isFullCanvasRegion(region: RegionInfo, canvas: LiveCanvas): Boolean =
    region.x == 0 && region.y == 0 && region.w == canvas.w && region.h == canvas.h

private fun calculateCanvasMultiplied(
    containerWidth: Float,
    containerHeight: Float,
    seatLayout: AtomicSeatLayoutSnapshot
): AtomicMultiplied {
    if (seatLayout.seatList.size <= 1 || containerWidth <= 0f || containerHeight <= 0f) {
        return AtomicMultiplied(1f, 1f)
    }
    val canvas = seatLayout.canvas
    if (seatLayout.seatList.any { isFullCanvasRegion(it.region, canvas) }) {
        return AtomicMultiplied(1f, 1f)
    }
    val canvasAspect = canvas.w.toFloat() / canvas.h.toFloat()
    val containerAspect = containerWidth / containerHeight
    return if (canvasAspect >= containerAspect) {
        AtomicMultiplied(1f, containerWidth / canvasAspect / containerHeight)
    } else {
        AtomicMultiplied(containerHeight * canvasAspect / containerWidth, 1f)
    }
}

private fun calculateVideoTransform(
    containerWidth: Float,
    containerHeight: Float,
    seatLayout: AtomicSeatLayoutSnapshot,
    isOnSeat: Boolean
): AtomicTransform {
    if (containerWidth <= 0f || containerHeight <= 0f) {
        return AtomicTransform(1f, 0f, 0f)
    }
    val canvas = seatLayout.canvas
    val canvasW = canvas.w.toFloat()
    val canvasH = canvas.h.toFloat()
    val canvasAspect = canvasW / canvasH
    val containerAspect = containerWidth / containerHeight
    val wideCanvas = canvasAspect >= containerAspect
    val realSize = if (wideCanvas) canvasW * containerHeight / canvasH else canvasH * containerWidth / canvasW
    val scale = realSize / if (wideCanvas) canvasW else canvasH
    val ratio = if (wideCanvas) containerAspect / canvasAspect else canvasAspect / containerAspect
    val enableCompensate = canvas.templateID == FEATURED_HOST_TEMPLATE_ID && !isOnSeat
    val compensate = if (enableCompensate) (1 - ratio) * (realSize * 0.5f) else 0f
    return if (wideCanvas) AtomicTransform(scale, compensate, 0f) else AtomicTransform(scale, 0f, compensate)
}

private fun subtractRects(base: Rect, holes: List<Rect>): List<Rect> =
    holes.fold(listOf(base)) { rests, hole ->
        rests.flatMap { rect ->
            val overlap = Rect(rect)
            if (hole.isEmpty || !overlap.intersect(hole)) {
                return@flatMap listOf(rect)
            }
            listOf(
                Rect(rect.left, rect.top, rect.right, overlap.top),
                Rect(rect.left, overlap.bottom, rect.right, rect.bottom),
                Rect(rect.left, overlap.top, overlap.left, overlap.bottom),
                Rect(overlap.right, overlap.top, rect.right, overlap.bottom)
            ).filter { !it.isEmpty }
        }
    }

private fun calculateSeatedRects(
    containerWidth: Float,
    containerHeight: Float,
    seatLayout: AtomicSeatLayoutSnapshot,
    isOnSeat: Boolean
): List<RectF>? {
    if (seatLayout.seatList.size <= 1) {
        return null
    }
    val canvas = seatLayout.canvas
    if (seatLayout.seatList.any { isFullCanvasRegion(it.region, canvas) }) {
        return null
    }
    val transform = calculateVideoTransform(containerWidth, containerHeight, seatLayout, isOnSeat)
    return seatLayout.seatList
        .filter { it.userInfo.userID.isNotEmpty() }
        .map {
            val left = it.region.x * transform.scale - transform.compensateX
            val top = it.region.y * transform.scale - transform.compensateY
            val right = left + it.region.w * transform.scale
            val bottom = top + it.region.h * transform.scale
            RectF(left, top, right, bottom)
        }
}

// endregion

private fun matchParentLp() = ViewGroup.LayoutParams(MATCH_PARENT, MATCH_PARENT)

private fun frameMatchParentLp() = FrameLayout.LayoutParams(MATCH_PARENT, MATCH_PARENT)

private fun frameWrapContentLp() =
    FrameLayout.LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT)

/**
 * 最小直播渲染容器：PLAY_VIEW 配合 AtomicPlayer，PUSH_VIEW 配合 AtomicPusher。
 * 具体逻辑在 [AtomicLiveViewImpl]，与原生 `AtomicLiveView` 一一对应。
 */
class AtomicLiveView @JvmOverloads constructor(
    context: Context,
    attrs: AttributeSet? = null,
    defStyleAttr: Int = 0,
    viewType: AtomicLiveViewType = AtomicLiveViewType.PLAY_VIEW
) : FrameLayout(context, attrs, defStyleAttr) {

    private val impl: AtomicLiveViewImpl = AtomicLiveViewImpl(this, viewType)

    init {
        impl.attachStreamLayer()
    }

    fun setLiveID(liveID: String) {
        impl.setLiveID(liveID)
    }

    /** 供 UTS 组件调用：仅 "PUSH_VIEW" 切换为推流视图，其余为播放视图。 */
    fun updateViewType(viewType: Any?) {
        if (viewType !is String) {
            return
        }
        impl.setViewType(if (viewType == "PUSH_VIEW") AtomicLiveViewType.PUSH_VIEW else AtomicLiveViewType.PLAY_VIEW)
    }

    fun updatePlayEnabled(enabled: Any?) {
        if (enabled !is Boolean) {
            return
        }
        impl.setPlayEnabled(enabled)
    }

    /** 供 UTS 组件调用：liveID 变化时重置并重新订阅（等价于原生的 setLiveID）。 */
    fun updateRenderView(liveID: Any?) {
        if (liveID !is String || liveID.isEmpty()) {
            Logger.e(TAG + "updateRenderView: invalid liveID:" + liveID)
            return
        }
        impl.setLiveID(liveID)
    }

    override fun onAttachedToWindow() {
        super.onAttachedToWindow()
        impl.onAttachedToWindow()
    }

    override fun onDetachedFromWindow() {
        super.onDetachedFromWindow()
        impl.onDetachedFromWindow()
    }
}

internal class AtomicLiveViewImpl(
    host: AtomicLiveView,
    private var viewType: AtomicLiveViewType
) {
    private val hostRef: WeakReference<AtomicLiveView> = WeakReference(host)
    private val context: Context = host.context
    private val mainHandler: Handler = Handler(Looper.getMainLooper())
    private val moduleName: String
        get() = if (viewType == AtomicLiveViewType.PUSH_VIEW) "AtomicPusher" else "AtomicPlayer"

    // AtomicPusher 是全局单例模块，engine id 恒为 ""；AtomicPlayer 以 liveID 为作用域
    private val engineID: String
        get() = if (viewType == AtomicLiveViewType.PUSH_VIEW) "" else liveID
    private val hasEngineInstance: Boolean
        get() = viewType == AtomicLiveViewType.PUSH_VIEW || liveID.isNotEmpty()

    private var liveID: String = ""
    private var playingLiveID: String = ""
    private var playEnabled: Boolean = true
    private var mode: AtomicViewListMode = AtomicViewListMode.SEAT_SINGLE
    private var canvas: LiveCanvas = LiveCanvas()
    private var userVolumes: Map<String, Int> = emptyMap()
    private val seatViews: MutableList<AtomicSeatView> = mutableListOf()
    // EngineBridge.subscribe 返回的令牌由闭包持有，元素为对应的取消订阅动作
    private val subscriptions: MutableList<() -> Unit> = mutableListOf()
    private val featuredHostRightMarginPx: Int =
        (FEATURED_HOST_RIGHT_MARGIN_DP * context.resources.displayMetrics.density).roundToInt()
    private val canvasView: CanvasView = CanvasView(context)
    private val mixStreamView: TUIVideoView = TUIVideoView(context)
    private val rootView: RootView = RootView(context)

    init {
        rootView.addView(canvasView, matchParentLp())
        canvasView.addView(mixStreamView, frameMatchParentLp())
    }

    fun attachStreamLayer() {
        val host = hostRef.get() ?: return
        host.addView(rootView, matchParentLp())
    }

    fun setViewType(newType: AtomicLiveViewType) = runOnMain {
        if (newType == viewType) return@runOnMain
        Logger.i(TAG + "setViewType $viewType -> $newType, liveID:$liveID")
        val wasSubscribed = subscriptions.isNotEmpty()
        if (wasSubscribed) {
            unsubscribeEvents()
            unbindAll()
        }
        stopPlayIfNeeded()
        viewType = newType
        if (wasSubscribed) {
            subscribeEvents()
            startPlayIfNeeded()
            fetchLayout()
        }
    }

    fun setLiveID(liveID: String) = runOnMain {
        if (liveID.isEmpty() || liveID == this.liveID) return@runOnMain
        Logger.i(TAG + "setLiveID ${this.liveID} -> $liveID, viewType:$viewType")
        if (this.liveID.isNotEmpty()) reset()
        this.liveID = liveID
        subscribeEvents()
        startPlayIfNeeded()
        fetchLayout()
    }

    fun setPlayEnabled(enabled: Boolean) = runOnMain {
        if (enabled == playEnabled) return@runOnMain
        playEnabled = enabled
        if (enabled) startPlayIfNeeded() else stopPlayIfNeeded()
    }

    fun onAttachedToWindow() = runOnMain {
        subscribeEvents()
        startPlayIfNeeded()
        fetchLayout()
    }

    fun onDetachedFromWindow() = runOnMain {
        unsubscribeEvents()
        unbindAll()
        stopPlayIfNeeded()
    }

    /**
     * 观众端（PLAY_VIEW）拉流：对应原生 `AtomicPlayer.setView + startPlay("livekit://liveid=xxx")`。
     * 渲染 view 绑定走 AtomicPlayer 模块的 ViewManager，若不 startPlay，其 stream player 为空闲，
     * 即使进了房（LiveListModule.joinLive）也没有画面和声音。
     * 推流端（PUSH_VIEW）由 AtomicPusher / LiveModule.startLive 驱动，无需此步。
     */
    private fun startPlayIfNeeded() {
        if (viewType != AtomicLiveViewType.PLAY_VIEW || !playEnabled || liveID.isEmpty() || playingLiveID == liveID) {
            return
        }
        val targetLiveID = liveID
        playingLiveID = targetLiveID
        Logger.i(TAG + "startPlay liveID:$targetLiveID")
        EngineBridge.invoke(
            "AtomicPlayer.startPlay",
            mapOf("url" to "livekit://liveid=$targetLiveID"),
            targetLiveID
        ) { code, message, _ ->
            Logger.i(TAG + "startPlay result liveID:$targetLiveID, code:$code, message:$message")
            if (code != 0 && playingLiveID == targetLiveID) {
                // 失败（如无权限 / 参数错误）时允许下次 attach / setLiveID 重试
                playingLiveID = ""
            }
        }
    }

    private fun stopPlayIfNeeded() {
        if (playingLiveID.isEmpty()) return
        val targetLiveID = playingLiveID
        playingLiveID = ""
        Logger.i(TAG + "stopPlay liveID:$targetLiveID")
        EngineBridge.invoke("AtomicPlayer.stopPlay", emptyMap(), targetLiveID)
    }

    private fun subscribeEvents() {
        if (subscriptions.isNotEmpty()) return
        val onLayoutChanged = EngineBridge.subscribe(apiName("layoutChanged")) { eventLiveID, _ ->
            mainHandler.post { if (isEventForThisView(eventLiveID)) fetchLayout() }
        }
        val onSeatChanged = EngineBridge.subscribe(apiName("seatInfoChanged")) { eventLiveID, json ->
            runOnMain {
                if (!isEventForThisView(eventLiveID)) return@runOnMain
                @Suppress("UNCHECKED_CAST")
                val seatJson = parseJsonMap(json)?.get("seat") as? Map<String, Any> ?: return@runOnMain
                updateSeat(AtomicSeatLayoutCodec.decodeSeat(seatJson))
            }
        }
        val onVolumeChanged = EngineBridge.subscribe(apiName("userVolumeChanged")) { eventLiveID, json ->
            runOnMain {
                if (!isEventForThisView(eventLiveID)) return@runOnMain
                @Suppress("UNCHECKED_CAST")
                val volumeMap = parseJsonMap(json)?.get("volumeMap") as? Map<String, Any> ?: return@runOnMain
                handleVolumeChanged(volumeMap)
            }
        }
        subscriptions += listOf(onLayoutChanged, onSeatChanged, onVolumeChanged).map { token ->
            { EngineBridge.unsubscribe(token) }
        }
    }

    private fun unsubscribeEvents() {
        subscriptions.forEach { it() }
        subscriptions.clear()
    }

    /**
     * PUSH_VIEW 对应全局单例 AtomicPusher：预览阶段事件 id 为 ""，开播后为 liveID，而 view 的 liveID 可能晚于 startPush 设置，
     * 因此推流视图不按 liveID 过滤；PLAY_VIEW 以 liveID 为作用域，只处理本直播间的事件。
     */
    private fun isEventForThisView(eventLiveID: String): Boolean =
        viewType == AtomicLiveViewType.PUSH_VIEW || eventLiveID == liveID

    private fun handleVolumeChanged(volumeMap: Map<String, Any>) {
        val latestVolumes: MutableMap<String, Int> = linkedMapOf()
        volumeMap.forEach { (userID, value) ->
            val volume = (value as? Number)?.toInt() ?: return@forEach
            latestVolumes[userID] = volume
        }
        userVolumes = latestVolumes
    }

    private fun fetchLayout() {
        if (!hasEngineInstance) return
        try {
            val result = EngineBridge.query(apiName("queryLayout"), emptyMap(), engineID)
            if (result.isNullOrEmpty()) {
                Logger.w(TAG + "fetchLayout: queryLayout returned empty, api:${apiName("queryLayout")}, engineID:$engineID")
                return
            }
            val json = parseJsonMap(result) ?: return
            val layout = AtomicSeatLayoutCodec.decodeLayout(json) ?: return
            applyLayout(layout)
        } catch (e: Throwable) {
            Logger.e(TAG + "fetchLayout failed, engineID:$engineID, error:$e")
        }
    }

    private fun applyLayout(layout: AtomicSeatLayout) {
        Logger.i(
            TAG + "applyLayout mode:${layout.mode}, canvas:${layout.canvas.w}x${layout.canvas.h}, " +
                "seatCount:${layout.seatList.size}, engineID:$engineID"
        )
        mode = layout.mode
        canvas = layout.canvas
        rebuildSeatViews(layout.seatList)
        relayout()
        rebindVideoViews()
    }

    private fun updateSeat(seat: SeatInfo) {
        val seatView = seatViews.firstOrNull { it.seat.atomicSeatKey == seat.atomicSeatKey } ?: return
        seatView.seat = seat
        relayout()
    }

    private fun rebuildSeatViews(seatList: List<SeatInfo>) {
        clearSeatViews()
        for (seat in seatList) {
            val seatView = AtomicSeatView(context, seat)
            canvasView.addView(seatView, frameWrapContentLp())
            seatViews.add(seatView)
        }
    }

    private fun relayout() {
        rootView.requestLayout()
        rootView.invalidate()
        canvasView.layoutMixStreamView()
        canvasView.layoutSeatHoles()
    }

    private fun rebindVideoViews() {
        unbindAll()
        when (mode) {
            AtomicViewListMode.SEI_MIXED -> bind(MIX_STREAM_SEAT_INDEX, mixStreamView)
            AtomicViewListMode.SEAT_SINGLE -> seatViews.forEach { seatView ->
                bind(seatView.seat.atomicSeatKey, seatView.videoView)
            }
        }
    }

    private fun bind(seatIndex: String, view: View) {
        if (!hasEngineInstance) return
        val viewPointer = EngineBridge.nativeViewToPointer(view).toString()
        Logger.i(TAG + "bindView seatIndex:$seatIndex, ptr:$viewPointer, engineID:$engineID")
        EngineBridge.invoke(
            apiName("bindView"),
            mapOf("seatIndex" to seatIndex, "view" to viewPointer),
            engineID
        )
    }

    private fun unbindAll() {
        if (!hasEngineInstance) return
        EngineBridge.invoke(apiName("unbindAllView"), emptyMap(), engineID)
    }

    private fun clearSeatViews() {
        seatViews.forEach { canvasView.removeView(it) }
        seatViews.clear()
    }

    private fun reset() {
        unsubscribeEvents()
        unbindAll()
        stopPlayIfNeeded()
        clearSeatViews()
        canvas = LiveCanvas()
        userVolumes = emptyMap()
        mode = AtomicViewListMode.SEI_MIXED
    }

    private fun currentLayout(): AtomicSeatLayoutSnapshot =
        AtomicSeatLayoutSnapshot(canvas = canvas, seatList = seatViews.map { it.seat })

    private fun isOnSeat(layout: AtomicSeatLayoutSnapshot): Boolean {
        val userID = LoginStore.shared.loginState.loginUserInfo.value?.userID ?: ""
        return layout.seatList.any { it.userInfo.userID == userID }
    }

    private fun isFullCanvas(region: RegionInfo): Boolean = isFullCanvasRegion(region, canvas)

    private fun seatViewsFromBottomToTop(): List<AtomicSeatView> = seatViews.sortedWith(
        compareByDescending<AtomicSeatView> { isFullCanvas(it.seat.region) }
            .thenBy { it.seat.region.zorder }
    )

    private fun isAbove(region: RegionInfo, other: RegionInfo): Boolean =
        if (isFullCanvas(region) != isFullCanvas(other)) isFullCanvas(other) else region.zorder > other.zorder

    private fun seatFrame(
        region: RegionInfo,
        transform: AtomicTransform,
        isOnSeat: Boolean,
        canvasWidth: Int,
        canvasHeight: Int
    ): Rect {
        if (isFullCanvas(region)) return Rect(0, 0, canvasWidth, canvasHeight)
        val width = region.w * transform.scale
        val height = region.h * transform.scale
        val x = if (canvas.templateID == FEATURED_HOST_TEMPLATE_ID && isOnSeat) {
            canvasWidth - width - featuredHostRightMarginPx
        } else {
            region.x * transform.scale - transform.compensateX
        }
        val y = region.y * transform.scale - transform.compensateY
        return Rect(x.roundToInt(), y.roundToInt(), (x + width).roundToInt(), (y + height).roundToInt())
    }

    private fun apiName(method: String): String = "$moduleName.$method"

    private fun runOnMain(block: () -> Unit) {
        if (Looper.myLooper() == Looper.getMainLooper()) block() else mainHandler.post(block)
    }

    private fun exactly(size: Int) =
        View.MeasureSpec.makeMeasureSpec(size.coerceAtLeast(0), View.MeasureSpec.EXACTLY)

    private fun layoutExact(view: View, rect: Rect) {
        view.measure(exactly(rect.width()), exactly(rect.height()))
        view.layout(rect.left, rect.top, rect.right, rect.bottom)
    }

    @SuppressLint("ViewConstructor")
    private inner class RootView(context: Context) : ViewGroup(context) {
        private val canvasRect = Rect()

        override fun onMeasure(widthMeasureSpec: Int, heightMeasureSpec: Int) {
            val width = MeasureSpec.getSize(widthMeasureSpec)
            val height = MeasureSpec.getSize(heightMeasureSpec)
            setMeasuredDimension(width, height)
            layoutCanvas(width, height)
            canvasView.measure(exactly(canvasRect.width()), exactly(canvasRect.height()))
        }

        override fun onLayout(changed: Boolean, l: Int, t: Int, r: Int, b: Int) {
            canvasView.layout(canvasRect.left, canvasRect.top, canvasRect.right, canvasRect.bottom)
        }

        private fun layoutCanvas(width: Int, height: Int) {
            if (canvas.w <= 0 || canvas.h <= 0 || width <= 0 || height <= 0) {
                canvasRect.set(0, 0, width, height)
                return
            }
            val multiplied = calculateCanvasMultiplied(width.toFloat(), height.toFloat(), currentLayout())
            val canvasWidth = width * multiplied.width
            val canvasHeight = height * multiplied.height
            val left = ((width - canvasWidth) / 2f).roundToInt()
            canvasRect.set(left, 0, left + canvasWidth.roundToInt(), canvasHeight.roundToInt())
        }
    }

    @SuppressLint("ViewConstructor")
    private inner class CanvasView(context: Context) : ViewGroup(context) {
        private var drawingOrder: IntArray = IntArray(0)
        private var seatPath: Path? = null

        init {
            isChildrenDrawingOrderEnabled = true
        }

        override fun onMeasure(widthMeasureSpec: Int, heightMeasureSpec: Int) {
            val width = MeasureSpec.getSize(widthMeasureSpec)
            val height = MeasureSpec.getSize(heightMeasureSpec)
            setMeasuredDimension(width, height)
            val wSpec = exactly(width)
            val hSpec = exactly(height)
            (0 until childCount).forEach { getChildAt(it).measure(wSpec, hSpec) }
        }

        override fun onLayout(changed: Boolean, l: Int, t: Int, r: Int, b: Int) {
            val layout = currentLayout()
            val onSeat = isOnSeat(layout)
            val width = r - l
            val height = b - t
            layoutSeatViews(layout, onSeat, width, height)
            layoutMixStreamView()
            layoutSeatHoles()
        }

        override fun getChildDrawingOrder(childCount: Int, drawingPosition: Int): Int =
            if (drawingPosition < drawingOrder.size) drawingOrder[drawingPosition] else drawingPosition

        override fun drawChild(canvas: Canvas, child: View, drawingTime: Long): Boolean {
            val keepPath = seatPath
            if (child !== mixStreamView || keepPath == null) {
                return super.drawChild(canvas, child, drawingTime)
            }
            val saveCount = canvas.save()
            canvas.clipPath(keepPath)
            val result = super.drawChild(canvas, child, drawingTime)
            canvas.restoreToCount(saveCount)
            return result
        }

        private fun layoutSeatViews(layout: AtomicSeatLayoutSnapshot, isOnSeat: Boolean, width: Int, height: Int) {
            if (seatViews.size <= 1 || canvas.w <= 0 || canvas.h <= 0) {
                seatViews.forEach { layoutExact(it, Rect(0, 0, width, height)) }
                updateDrawingOrder(seatViews.toList())
                return
            }
            val transform = calculateVideoTransform(width.toFloat(), height.toFloat(), layout, isOnSeat)
            val sorted = seatViewsFromBottomToTop()
            sorted.forEach {
                layoutExact(it, seatFrame(it.seat.region, transform, isOnSeat, width, height))
            }
            updateDrawingOrder(sorted)
        }

        fun layoutMixStreamView() {
            if (width <= 0 || height <= 0) return
            layoutExact(mixStreamView, Rect(0, 0, width, height))
            val layout = currentLayout()
            val keepRects = if (mode == AtomicViewListMode.SEI_MIXED) {
                calculateSeatedRects(width.toFloat(), height.toFloat(), layout, isOnSeat(layout))
            } else {
                null
            }
            mixStreamView.clipBounds = null
            seatPath = keepRects?.takeIf { it.isNotEmpty() }?.let { rects ->
                Path().apply { rects.forEach { addRect(it, Path.Direction.CW) } }
            }
            postInvalidateOnAnimation()
        }

        private fun updateDrawingOrder(orderedSeats: List<AtomicSeatView>) {
            val ordered = listOf(indexOfChild(mixStreamView)) +
                orderedSeats.map(::indexOfChild) +
                (0 until childCount)
            drawingOrder = ordered.filter { it >= 0 }.distinct().take(childCount).toIntArray()
        }

        fun layoutSeatHoles() {
            val cutOut = mode == AtomicViewListMode.SEI_MIXED && seatViews.size > 1 && canvas.w > 0 && canvas.h > 0
            seatViews.forEach { seatView ->
                val holes = if (cutOut) {
                    seatViews
                        .filter { it.seat.userInfo.userID.isNotEmpty() }
                        .filter { isAbove(it.seat.region, seatView.seat.region) }
                        .map { Rect(it.left, it.top, it.right, it.bottom) }
                        .onEach { it.offset(-seatView.left, -seatView.top) }
                } else {
                    emptyList()
                }
                seatView.setHoles(holes)
            }
        }
    }
}

@SuppressLint("ViewConstructor")
internal class AtomicSeatView(
    context: Context,
    var seat: SeatInfo
) : FrameLayout(context) {
    private var visibleRects: List<Rect>? = null
    private var visiblePath: Path? = null

    val videoView = TUIVideoView(context).also { addView(it, frameMatchParentLp()) }

    init {
        clipChildren = true
    }

    fun setHoles(holes: List<Rect>) {
        val bounds = Rect(0, 0, width, height)
        val rects = holes.takeIf { it.isNotEmpty() }?.let { subtractRects(bounds, it) }
            ?.takeIf { it != listOf(bounds) }
        if (rects == visibleRects) return
        visibleRects = rects
        visiblePath = rects?.let { list ->
            Path().apply {
                list.forEach { addRect(RectF(it), Path.Direction.CW) }
            }
        }
        invalidate()
    }

    override fun dispatchDraw(canvas: Canvas) {
        val path = visiblePath ?: return super.dispatchDraw(canvas)
        val saveCount = canvas.save()
        canvas.clipPath(path)
        super.dispatchDraw(canvas)
        canvas.restoreToCount(saveCount)
    }

    override fun dispatchTouchEvent(ev: MotionEvent): Boolean {
        val rects = visibleRects
        val isDown = ev.actionMasked == MotionEvent.ACTION_DOWN || ev.actionMasked == MotionEvent.ACTION_POINTER_DOWN
        if (rects != null && isDown) {
            val touchX = ev.getX(ev.actionIndex).toInt()
            val touchY = ev.getY(ev.actionIndex).toInt()
            if (rects.none { it.contains(touchX, touchY) }) return false
        }
        return super.dispatchTouchEvent(ev)
    }
}
