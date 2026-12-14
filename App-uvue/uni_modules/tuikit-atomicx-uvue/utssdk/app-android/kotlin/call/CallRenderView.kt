package uts.sdk.modules.atomicx.kotlin

import android.content.Context
import android.os.SystemClock
import android.util.AttributeSet
import android.view.MotionEvent
import androidx.constraintlayout.widget.ConstraintLayout
import com.google.gson.Gson
import com.google.gson.JsonParser
import io.trtc.tuikit.atomicxcore.api.call.CallParticipantStatus
import io.trtc.tuikit.atomicxcore.api.call.CallStore
import io.trtc.tuikit.atomicxcore.api.device.NetworkQuality
import io.trtc.tuikit.atomicxcore.api.view.CallLayoutTemplate
import io.trtc.tuikit.atomicxcore.api.view.VolumeLevel
import java.util.Collections
import java.util.WeakHashMap
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.launch
import uts.sdk.modules.atomicx.kotlin.callview.CallFloatView
import uts.sdk.modules.atomicx.kotlin.callview.CallGridView
import uts.sdk.modules.atomicx.kotlin.callview.CallPipView
import uts.sdk.modules.atomicx.kotlin.callview.CallViewLogger

private const val JSON_UNWRAP_LIMIT = 3

/**
 * uniapp 侧自建的通话渲染核心视图（对齐原生 api.view.CallCoreView + impl.view.call.CallCoreViewImpl）。
 *
 * 不再内嵌 aar 的 CallCoreView，而是自行构建 Float / Grid / Pip 三套渲染容器，订阅 CallStore 做
 * 自动模板切换，并把 uniapp 组件传入的配置（布局模板 / 等待动画 / 音量图标 / 网络图标 / 参与者头像）
 * 下发到当前布局。入参既兼容 JSON string（uniapp 侧 JSON.stringify 后传入），也兼容原生 Map。
 */
class CallRenderView(
    context: Context,
    attrs: AttributeSet? = null,
) : ConstraintLayout(context, attrs) {

    private val logger = CallViewLogger.getLogger("CallRenderView")
    private val gson = Gson()

    private var callFloatView: CallFloatView? = null
    private var callGridView: CallGridView? = null
    private var callPipView: CallPipView? = null
    private var currentLayoutTemplate: CallLayoutTemplate? = null
    // 外部显式指定的模板（悬浮窗场景会设为 Pip）；initView 据此决定是否强制 Pip 而非随 activeCall 回落
    private var requestedTemplate: CallLayoutTemplate? = null
    private var isViewInitialized = false

    private var templateSwitchJob: Job? = null
    private var templateObservedCallId: String = ""
    private var templateWasOneToOne: Boolean? = null

    private var viewTapListener: CallViewTapListener? = null
    private var captionTopListener: CallCaptionTopListener? = null

    private var avatarsPath: Map<String, String> = mapOf()
    private var waitingAnimationPath: String = ""
    private var waitingText: String = ""
    private var volumeLevelIconPath: Map<VolumeLevel, String> = mapOf()
    private var networkQualityIconPath: Map<NetworkQuality, String> = mapOf()

    init {
        activeViews[this] = true
    }

    override fun onAttachedToWindow() {
        super.onAttachedToWindow()
        logger.info("onAttachedToWindow")
        if (!isViewInitialized) {
            initView()
            isViewInitialized = true
        }
        subscribeTemplateSwitch()
    }

    override fun onDetachedFromWindow() {
        logger.info("onDetachedFromWindow")
        templateSwitchJob?.cancel()
        templateSwitchJob = null
        activeViews.remove(this)
        super.onDetachedFromWindow()
    }

    // region public setters（uniapp 组件调用，入参为 Any?）

    fun setLayoutTemplate(layoutTemplate: Any?) {
        val template = parseLayoutTemplate(layoutTemplate) ?: return
        logger.info("setLayoutTemplate: $template")
        requestedTemplate = template
        if (isViewInitialized) {
            setLayoutTemplateInternal(template)
        } else if (template == CallLayoutTemplate.Pip) {
            // 悬浮窗（Pip）场景对齐原生「构造即建」语义：在 setLayoutTemplate 时立即建好 Pip
            // 视图树，而非等 onAttachedToWindow。这样 show() 触发 attach 时即可一次性完成绑流，
            // 缩短与通话页销毁(onDetachedFromWindow -> stopRemoteView)之间的竞争窗口，
            // 降低切换悬浮窗时概率性透明/黑屏的发生率。
            initView()
            isViewInitialized = true
        } else {
            currentLayoutTemplate = template
        }
    }

    fun setWaitingAnimation(animationPath: Any?) {
        if (animationPath !is String) return
        waitingAnimationPath = animationPath
        callGridView?.setWaitingAnimation(animationPath)
    }

    fun setWaitingText(text: Any?) {
        if (text !is String) return
        waitingText = text
        callPipView?.setWaitingText(text)
    }

    fun setVolumeLevelIcons(icons: Any?) {
        val map = parseVolumeLevelIcons(icons)
        volumeLevelIconPath = map
        callPipView?.setVolumeLevelIcons(map)
        callGridView?.setVolumeLevelIcons(map)
    }

    fun setNetworkQualityIcons(icons: Any?) {
        val map = parseNetworkQualityIcons(icons)
        networkQualityIconPath = map
        callPipView?.setNetworkQualityIcons(map)
        callGridView?.setNetworkQualityIcons(map)
    }

    fun setParticipantAvatars(avatars: Any?) {
        val map = parseStringMap(avatars)
        avatarsPath = map
        callFloatView?.setParticipantsAvatar(map)
        callGridView?.setParticipantsAvatar(map)
        callPipView?.setParticipantsAvatar(map)
    }

    // 注册渲染区点击回调（方案 C）：由 callcoreview.vue 在 NVLoad 时注入，用于把原生
    // Grid 空隙 / Float 大窗点击转成 viewtap 事件上抛给 uniapp 宿主切换控制栏显隐。
    fun setViewTapListener(listener: CallViewTapListener) {
        this.viewTapListener = listener
    }

    // 注册字幕区上沿回调：Grid 几何变化（大小窗切换 / 人数变化）时上抛逻辑 px，由 callcoreview.vue
    // 转成 captiontopchange 事件，宿主据此让字幕区高度跟随画面下沿。
    fun setCaptionTopListener(listener: CallCaptionTopListener) {
        this.captionTopListener = listener
        callGridView?.onCaptionTopChanged = { top -> captionTopListener?.onCaptionTopChanged(top) }
    }

    // nvue 的 JS 层控制面板盖在本原生 view 之上，weex 不支持触摸穿透到 z-order 下方的原生兄弟 view，
    // 导致点击「被面板压住的画面」无法到达原生做格子聚焦/大小窗切换。宿主在面板空隙点击时把坐标
    // （pageX/pageY，逻辑 px）转发到这里，由本 view 自己合成 down/up 事件走原生 hitTest，等价于直接
    // 点在原生画面上：命中格子→格子 OnClickListener（聚焦），命中空隙→onViewTap（上抛切控制栏）。
    fun dispatchTapAt(x: Any?, y: Any?) {
        val xLogical = (x as? Number)?.toFloat() ?: return
        val yLogical = (y as? Number)?.toFloat() ?: return
        // JS 逻辑 px → Android 物理 px
        val density = resources.displayMetrics.density
        val loc = IntArray(2)
        getLocationOnScreen(loc)
        // pageX/pageY 相对页面(全屏通话页≈屏幕)，减去本 view 屏幕原点得到相对本 view 的坐标
        val relX = xLogical * density - loc[0]
        val relY = yLogical * density - loc[1]
        if (relX < 0f || relY < 0f || relX > width || relY > height) {
            logger.warn("dispatchTapAt out of bounds: ($relX, $relY)")
            return
        }
        val now = SystemClock.uptimeMillis()
        val down = MotionEvent.obtain(now, now, MotionEvent.ACTION_DOWN, relX, relY, 0)
        val up = MotionEvent.obtain(now, now, MotionEvent.ACTION_UP, relX, relY, 0)
        dispatchTouchEvent(down)
        dispatchTouchEvent(up)
        down.recycle()
        up.recycle()
    }

    // endregion

    // region core logic（对齐 CallCoreViewImpl）

    private fun initView() {
        val activeCall = CallStore.shared.observerState.activeCall.value
        logger.info("initView inviterId=${activeCall.inviterId}, inviteeIds=${activeCall.inviteeIds}, mediaType=${activeCall.mediaType}")

        // 整层重建时保持远端订阅：旧格子不发 stop，新格子由绑定表走 updateRemoteView 接管渲染
        markParticipantViewsReparenting()
        removeAllViews()
        val layoutParams = LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.MATCH_PARENT)
        // 悬浮窗等显式指定 Pip 的场景：直接构建 Pip，不随 activeCall 回落到 Grid/Float
        //（对齐原生 CallCoreView「构造即建 + setLayoutTemplate 立即生效」的语义）
        if (requestedTemplate == CallLayoutTemplate.Pip) {
            val pip = CallPipView(context)
            pip.setParticipantsAvatar(avatarsPath)
            pip.setWaitingText(waitingText)
            pip.setVolumeLevelIcons(volumeLevelIconPath)
            pip.setNetworkQualityIcons(networkQualityIconPath)
            addView(pip, layoutParams)
            callPipView = pip
            currentLayoutTemplate = CallLayoutTemplate.Pip
            return
        }
        if (activeCall.chatGroupId.isNotEmpty() || activeCall.inviteeIds.size > 1) {
            val grid = CallGridView(context)
            grid.setWaitingAnimation(waitingAnimationPath)
            grid.setParticipantsAvatar(avatarsPath)
            grid.setVolumeLevelIcons(volumeLevelIconPath)
            grid.setNetworkQualityIcons(networkQualityIconPath)
            grid.onViewTap = { viewTapListener?.onViewTap() }
            grid.onCaptionTopChanged = { top -> captionTopListener?.onCaptionTopChanged(top) }
            addView(grid, layoutParams)
            callGridView = grid
            currentLayoutTemplate = CallLayoutTemplate.Grid
        } else {
            val float = CallFloatView(context)
            float.setParticipantsAvatar(avatarsPath)
            float.onViewTap = { viewTapListener?.onViewTap() }
            addView(float, layoutParams)
            callFloatView = float
            currentLayoutTemplate = CallLayoutTemplate.Float
        }
    }

    private fun subscribeTemplateSwitch() {
        templateSwitchJob?.cancel()
        templateSwitchJob = CoroutineScope(Dispatchers.Main).launch {
            CallStore.shared.observerState.activeCall.collect { call ->
                if (call.callId.isEmpty()) {
                    CallFloatView.viewReversed = false
                    templateObservedCallId = ""
                    templateWasOneToOne = null
                    return@collect
                }
                if (templateObservedCallId != call.callId) {
                    templateObservedCallId = call.callId
                    templateWasOneToOne = null
                }
                val isOneToOne = call.chatGroupId.isEmpty() && call.inviteeIds.size <= 1
                val previous = templateWasOneToOne
                templateWasOneToOne = isOneToOne
                if (previous == null) {
                    // Core 被复用到新会话时解除上一次模板；多人等待仍保留 Float，接通后进入 Grid。
                    if (isOneToOne && currentLayoutTemplate == CallLayoutTemplate.Grid) {
                        setLayoutTemplateInternal(CallLayoutTemplate.Float)
                    } else if (!isOneToOne && currentLayoutTemplate == CallLayoutTemplate.Float
                        && CallStore.shared.observerState.selfInfo.value.status == CallParticipantStatus.Accept
                    ) {
                        setLayoutTemplateInternal(CallLayoutTemplate.Grid)
                    }
                    return@collect
                }
                if (previous != isOneToOne) {
                    if (currentLayoutTemplate == CallLayoutTemplate.Pip) {
                        return@collect
                    }
                    if (isOneToOne && currentLayoutTemplate == CallLayoutTemplate.Grid) {
                        return@collect
                    }
                    setLayoutTemplateInternal(
                        if (isOneToOne) CallLayoutTemplate.Float else CallLayoutTemplate.Grid
                    )
                }
            }
        }
    }

    private fun setLayoutTemplateInternal(template: CallLayoutTemplate) {
        logger.info("setLayoutTemplateInternal layout=$template")
        val layoutParams = LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.MATCH_PARENT)
        val state = CallStore.shared.observerState
        val activeCall = state.activeCall.value
        val isMultiCall = activeCall.chatGroupId.isNotEmpty() || activeCall.inviteeIds.size > 1
        val isRinging = state.selfInfo.value.status == CallParticipantStatus.Waiting
        if (template == CallLayoutTemplate.Float && isMultiCall && !isRinging) {
            logger.error("setLayoutTemplate fail. The Float layout type only supports a single invited participant.")
            return
        }
        if (currentLayoutTemplate == template) {
            logger.warn("setLayoutTemplate ignored, layout=$template already attached")
            return
        }

        // 模板切换时先打标，避免全员 detach → stopRemoteView、attach → startRemoteView 等首帧
        markParticipantViewsReparenting()
        removeAllViews()
        callFloatView = null
        callGridView = null
        callPipView = null
        when (template) {
            CallLayoutTemplate.Float -> {
                val float = CallFloatView(context)
                float.setParticipantsAvatar(avatarsPath)
                float.onViewTap = { viewTapListener?.onViewTap() }
                addView(float, layoutParams)
                callFloatView = float
                currentLayoutTemplate = CallLayoutTemplate.Float
            }
            CallLayoutTemplate.Grid -> {
                val grid = CallGridView(context)
                grid.setWaitingAnimation(waitingAnimationPath)
                grid.setParticipantsAvatar(avatarsPath)
                grid.setVolumeLevelIcons(volumeLevelIconPath)
                grid.setNetworkQualityIcons(networkQualityIconPath)
                grid.onViewTap = { viewTapListener?.onViewTap() }
                grid.onCaptionTopChanged = { top -> captionTopListener?.onCaptionTopChanged(top) }
                addView(grid, layoutParams)
                callGridView = grid
                currentLayoutTemplate = CallLayoutTemplate.Grid
            }
            CallLayoutTemplate.Pip -> {
                val pip = CallPipView(context)
                pip.setParticipantsAvatar(avatarsPath)
                pip.setWaitingText(waitingText)
                pip.setVolumeLevelIcons(volumeLevelIconPath)
                pip.setNetworkQualityIcons(networkQualityIconPath)
                addView(pip, layoutParams)
                callPipView = pip
                currentLayoutTemplate = CallLayoutTemplate.Pip
            }
        }
    }

    // endregion

    // region param parsing

    private fun parseLayoutTemplate(value: Any?): CallLayoutTemplate? {
        if (value !is String) return null
        return when (value) {
            "Float", "float" -> CallLayoutTemplate.Float
            "Grid", "grid" -> CallLayoutTemplate.Grid
            "Pip", "pip" -> CallLayoutTemplate.Pip
            else -> CallLayoutTemplate.Grid
        }
    }

    private fun decodeJsonObject(text: String): Map<*, *>? {
        var current = text
        for (depth in 0 until JSON_UNWRAP_LIMIT) {
            if (current.isEmpty()) return null
            val element = try {
                JsonParser.parseString(current)
            } catch (e: Exception) {
                logger.error("decodeJsonObject failed: ${e.message}")
                return null
            }
            if (element.isJsonObject) return gson.fromJson(element, Map::class.java)
            if (element.isJsonPrimitive && element.asJsonPrimitive.isString) {
                current = element.asString
                continue
            }
            return null
        }
        return null
    }

    private fun parseStringMap(value: Any?): Map<String, String> {
        val raw: Map<*, *> = when (value) {
            is Map<*, *> -> value
            is String -> decodeJsonObject(value) ?: return emptyMap()
            else -> return emptyMap()
        }
        val result = mutableMapOf<String, String>()
        raw.forEach { (k, v) ->
            val key = k as? String ?: return@forEach
            val stringValue = v as? String ?: return@forEach
            result[key] = stringValue
        }
        return result
    }

    private fun parseVolumeLevelIcons(value: Any?): Map<VolumeLevel, String> {
        val result = mutableMapOf<VolumeLevel, String>()
        parseStringMap(value).forEach { (key, path) ->
            val level = when (key) {
                "Mute", "mute" -> VolumeLevel.Mute
                "Low", "low" -> VolumeLevel.Low
                "Medium", "medium" -> VolumeLevel.Medium
                "High", "high" -> VolumeLevel.High
                "Peak", "peak" -> VolumeLevel.Peak
                else -> null
            }
            if (level != null) result[level] = path
        }
        return result
    }

    private fun parseNetworkQualityIcons(value: Any?): Map<NetworkQuality, String> {
        val result = mutableMapOf<NetworkQuality, String>()
        parseStringMap(value).forEach { (key, path) ->
            val quality = when (key) {
                "UNKNOWN", "unknown" -> NetworkQuality.UNKNOWN
                "EXCELLENT", "excellent" -> NetworkQuality.EXCELLENT
                "GOOD", "good" -> NetworkQuality.GOOD
                "POOR", "poor" -> NetworkQuality.POOR
                "BAD", "bad" -> NetworkQuality.BAD
                "VERY_BAD", "veryBad", "very_bad" -> NetworkQuality.VERY_BAD
                "DOWN", "down" -> NetworkQuality.DOWN
                else -> null
            }
            if (quality != null) result[quality] = path
        }
        return result
    }

    fun markParticipantViewsReparenting() {
        callFloatView?.markParticipantViewsReparenting()
        callGridView?.markParticipantViewsReparenting()
        callPipView?.markParticipantViewsReparenting()
    }

    companion object {
        private val activeViews = Collections.synchronizedMap(WeakHashMap<CallRenderView, Boolean>())

        fun markAllParticipantViewsReparenting() {
            synchronized(activeViews) {
                activeViews.keys.forEach { it.markParticipantViewsReparenting() }
            }
        }
    }

    // endregion
}

/**
 * 通话渲染区点击回调（方案 C）：原生 Grid 空隙 / Float 大窗点击时触发，
 * 由 callcoreview.vue 转成 viewtap 事件上抛，驱动 uniapp 宿主切换控制栏显隐。
 */
interface CallViewTapListener {
    fun onViewTap()
}

/**
 * 字幕区上沿回调：Grid 几何变化时触发，参数为逻辑 px，由 callcoreview.vue 转成 captiontopchange 事件，
 * 驱动 uniapp 宿主让字幕区高度跟随画面下沿动态变化。
 */
interface CallCaptionTopListener {
    fun onCaptionTopChanged(topLogicalPx: Float)
}
