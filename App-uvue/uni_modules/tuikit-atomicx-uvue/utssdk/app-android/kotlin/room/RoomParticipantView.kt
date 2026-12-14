package uts.sdk.modules.atomicx.kotlin

import android.content.Context
import android.graphics.Outline
import android.os.Handler
import android.os.Looper
import android.util.AttributeSet
import android.util.Log
import android.util.TypedValue
import android.view.MotionEvent
import android.view.View
import android.view.ViewOutlineProvider
import android.widget.FrameLayout
import io.trtc.tuikit.atomicxcore.api.room.RoomStore
import io.trtc.tuikit.atomicxcore.api.view.FillMode
import io.trtc.tuikit.atomicxcore.api.view.VideoStreamType
import io.trtc.tuikit.atomicxcore.engine.EngineBridge
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.launch
import kotlin.math.abs
import kotlin.math.sqrt

/**
 * 屏幕共享画面单击回调。用抽象类而不是 Kotlin 函数类型：UTS 组件要像 SVGACallback 那样继承它，
 * 才能在回调里持有组件实例并 `$emit`。
 */
abstract class RoomParticipantTapListener {
    abstract fun onTap()
}

/**
 * 引擎在 leaveRoom/endRoom 成功回调后会 UnInit 该房间模块；此后再对这个房间发 RoomModule 调用（如视图卸载时的 unbindView），
 * 引擎会重新 Init 一个没人销毁的旧模块，进新房间时它仍收到 TRTC 回调并 release 新房间的本地流。
 */
object RoomModuleGuard {
    private val left = java.util.concurrent.ConcurrentHashMap.newKeySet<String>()
    fun markLeft(roomID: String) { left.add(roomID) }
    fun markJoining(roomID: String) { left.remove(roomID) }
    fun isLeft(roomID: String): Boolean = left.contains(roomID)
}

/**
 * 单个参会者的视频渲染 view，与 atomicx-core 的 `RoomParticipantView` + `RoomParticipantViewImpl` 保持一致：
 * 同样的两层结构（外壳负责 requestLayout 重排，内层负责绑定与手势）、同样的 `RoomModule.bindView` 参数、
 * 同样的屏幕共享单击 / 双指缩放（1~5 倍）。
 *
 * 与引擎版本的差异（布局由组件树驱动）：
 * - 入参是 userID / 流类型 / 填充模式的 setter，而不是 Kotlin 的 `RoomParticipant`；
 * - 组件样式不会裁剪原生 view，圆角要在这里自己做（[setCornerRadius]，单位 dp）；
 * - 单击通过 [setOnTapListener] 的函数回调抛出，而不是 `parent.performClick()`。
 */
class RoomParticipantView @JvmOverloads constructor(
    context: Context,
    attrs: AttributeSet? = null,
    defStyleAttr: Int = 0,
) : FrameLayout(context, attrs, defStyleAttr) {

    private val impl = RoomParticipantSurface(context)
    private var measureLayoutRunnable: Runnable? = null
    private var cornerRadiusPx = 0f

    init {
        addView(impl, LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.MATCH_PARENT))
        measureLayoutRunnable = Runnable(::measureAndLayout)
        outlineProvider = object : ViewOutlineProvider() {
            override fun getOutline(view: View, outline: Outline) {
                outline.setRoundRect(0, 0, view.width, view.height, cornerRadiusPx)
            }
        }
        clipToOutline = true
    }

    fun setRoomID(value: Any?) = impl.setRoomID((value as? String).orEmpty())

    fun setUserID(value: Any?) = impl.setUserID((value as? String).orEmpty())

    /** 0 = CAMERA，1 = SCREEN，与 [VideoStreamType.value] 一致 */
    fun setStreamType(value: Any?) = impl.setStreamType(VideoStreamType.parse((value as? Number)?.toInt() ?: 0))

    /** 0 = FILL，1 = FIT，与 [FillMode.value] 一致 */
    fun setFillMode(value: Any?) = impl.setFillMode(FillMode.parse((value as? Number)?.toInt() ?: 0))

    /** false 时停止渲染（如分页时屏幕外的 item），省资源 */
    fun setActive(value: Any?) = impl.setActive(value as? Boolean ?: false)

    fun setCornerRadius(value: Any?) {
        val dp = (value as? Number)?.toFloat() ?: 0f
        cornerRadiusPx = TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, dp, resources.displayMetrics)
        invalidateOutline()
    }

    /** 屏幕共享画面被单击时回调；UTS 组件把它转成 `onTap` 事件。 */
    fun setOnTapListener(listener: RoomParticipantTapListener?) {
        impl.onTap = listener
    }

    // 与引擎一致：每次 requestLayout 后用当前宽高强制重排一次，避免嵌在组件树 / 分页容器里时视频层尺寸滞后
    override fun requestLayout() {
        super.requestLayout()
        val runnable = measureLayoutRunnable ?: return
        post(runnable)
    }

    private fun measureAndLayout() {
        measure(
            MeasureSpec.makeMeasureSpec(width, MeasureSpec.EXACTLY),
            MeasureSpec.makeMeasureSpec(height, MeasureSpec.EXACTLY),
        )
        layout(left, top, right, bottom)
    }
}

private const val ENGINE_STREAM_CAMERA = 0
private const val ENGINE_STREAM_SCREEN = 2
private const val CLICK_ACTION_MAX_MOVE_DISTANCE = 10
private const val DETACH_RELEASE_DELAY_MS = 300L
private const val TAG = "RoomParticipantView"
private const val SCALE_MAX = 5.0f
private const val SCALE_MIN = 1.0f

private class RoomParticipantSurface(context: Context) : FrameLayout(context), View.OnTouchListener {

    private data class ViewBinding(
        val roomID: String,
        val userID: String,
        val streamType: VideoStreamType,
        val fillMode: FillMode,
    )

    var onTap: RoomParticipantTapListener? = null

    private val videoView = TUIVideoView(context.applicationContext)
    private var videoViewPointer = 0L

    private var roomID = ""
    private var userID = ""
    private var streamType = VideoStreamType.CAMERA
    private var fillMode = FillMode.FILL
    private var isActive = false

    private var binding: ViewBinding? = null
    private var currentRoomJob: Job? = null

    // 页面被瞬时 detach 再 attach（swiper 增删 item、翻页重建）时，立刻解绑会让视频重连闪一下，
    // 所以先挂起释放，真正离开窗口一段时间后才释放
    private val detachHandler = Handler(Looper.getMainLooper())
    private val releaseAfterDetach = Runnable {
        Log.d(TAG, "releaseAfterDetach userID=$userID isAttached=$isAttachedToWindow")
        if (isAttachedToWindow) {
            return@Runnable
        }
        currentRoomJob?.cancel()
        currentRoomJob = null
        releaseBinding()
        releaseViewPointer()
    }

    private var pressedPoint1X = 0f
    private var pressedPoint2X = 0f
    private var pressedPoint1Y = 0f
    private var pressedPoint2Y = 0f
    private var distBeforeMove = 0.0
    private var touchDownPointX = 0f
    private var touchDownPointY = 0f
    private var isClickAction = false

    init {
        addView(videoView)
        setOnTouchListener(this)
    }

    override fun onAttachedToWindow() {
        super.onAttachedToWindow()
        Log.d(TAG, "attached userID=$userID streamType=$streamType")
        detachHandler.removeCallbacks(releaseAfterDetach)
        if (currentRoomJob == null) {
            currentRoomJob = CoroutineScope(Dispatchers.Main.immediate).launch {
                RoomStore.shared().state.currentRoom.collect { updateBinding() }
            }
        }
        post(::ensureLaidOut)
    }

    // 首次挂到窗口时尺寸可能还是 0（bindView 会带上 viewWidth/viewHeight），沿父级链强制布局一次
    private fun ensureLaidOut() {
        val hasViewSize = width > 0 && height > 0
        if (!isAttachedToWindow || hasViewSize) {
            return
        }
        var view: View? = this
        while (view != null) {
            view.forceLayout()
            view = view.parent as? View
        }
        rootView.requestLayout()
    }

    override fun onDetachedFromWindow() {
        Log.d(TAG, "detached userID=$userID streamType=$streamType")
        detachHandler.removeCallbacks(releaseAfterDetach)
        detachHandler.postDelayed(releaseAfterDetach, DETACH_RELEASE_DELAY_MS)
        super.onDetachedFromWindow()
    }

    override fun onSizeChanged(w: Int, h: Int, oldw: Int, oldh: Int) {
        super.onSizeChanged(w, h, oldw, oldh)
        val current = binding ?: return
        EngineBridge.invoke(
            "RoomModule.updateViewSize",
            mapOf(
                "view" to videoViewPointer.toString(),
                "viewWidth" to w,
                "viewHeight" to h,
            ),
            current.roomID,
        )
    }

    fun setRoomID(roomID: String) {
        this.roomID = roomID
        updateBinding()
    }

    fun setUserID(userID: String) {
        this.userID = userID
        updateBinding()
    }

    fun setStreamType(streamType: VideoStreamType) {
        this.streamType = streamType
        updateBinding()
    }

    fun setFillMode(fillMode: FillMode) {
        this.fillMode = fillMode
        updateBinding()
    }

    fun setActive(isActive: Boolean) {
        this.isActive = isActive
        updateBinding()
    }

    private fun updateBinding() {
        val target = makeTargetBinding()
        if (target == binding) {
            return
        }
        if (target == null) {
            releaseBinding()
            return
        }
        // 同一个 view 换绑到另一个用户 / 流类型前，先解绑旧的
        releaseBinding()
        bind(target)
    }

    private fun makeTargetBinding(): ViewBinding? {
        if (userID.isEmpty() || !isActive || !isAttachedToWindow) {
            return null
        }
        val targetRoomID = roomID.ifEmpty { currentRoomID().orEmpty() }
        if (targetRoomID.isEmpty()) {
            return null
        }
        return ViewBinding(targetRoomID, userID, streamType, fillMode)
    }

    private fun releaseBinding() {
        val current = binding ?: return
        binding = null
        if (current.roomID != currentRoomID() || RoomModuleGuard.isLeft(current.roomID)) {
            return
        }
        EngineBridge.invoke(
            "RoomModule.unbindView",
            mapOf("view" to videoViewPointer.toString()),
            current.roomID,
        )
    }

    private fun bind(target: ViewBinding) {
        binding = target
        EngineBridge.invoke(
            "RoomModule.bindView",
            mapOf(
                "userId" to target.userID,
                "streamType" to engineStreamType(target.streamType),
                "fillMode" to target.fillMode.value,
                "view" to ensureViewPointer().toString(),
                "viewWidth" to width,
                "viewHeight" to height,
            ),
            target.roomID,
        )
    }

    private fun currentRoomID(): String? {
        val roomID = RoomStore.shared().state.currentRoom.value?.roomID
        return if (roomID.isNullOrEmpty()) null else roomID
    }

    private fun engineStreamType(streamType: VideoStreamType): Int {
        return when (streamType) {
            VideoStreamType.CAMERA -> ENGINE_STREAM_CAMERA
            VideoStreamType.SCREEN -> ENGINE_STREAM_SCREEN
        }
    }

    private fun ensureViewPointer(): Long {
        if (videoViewPointer == 0L) {
            videoViewPointer = EngineBridge.nativeViewToPointer(videoView)
        }
        return videoViewPointer
    }

    private fun releaseViewPointer() {
        if (videoViewPointer == 0L) {
            return
        }
        EngineBridge.nativeReleaseViewPointer(videoViewPointer)
        videoViewPointer = 0L
    }

    private fun performTap() {
        val listener = onTap
        if (listener != null) {
            listener.onTap()
        } else {
            (parent as? View)?.performClick()
        }
    }

    // 仅屏幕共享流处理触摸：单击回调，双指缩放；摄像头流不拦截，触摸交给上层（翻页 / 点击舞台）
    override fun onTouch(view: View, event: MotionEvent): Boolean {
        if (streamType != VideoStreamType.SCREEN) {
            return false
        }
        val pointerCount = event.pointerCount
        when (event.action and MotionEvent.ACTION_MASK) {
            MotionEvent.ACTION_DOWN -> {
                if (pointerCount == 1) {
                    touchDownPointX = event.x
                    touchDownPointY = event.y
                    isClickAction = true
                    parent?.requestDisallowInterceptTouchEvent(true)
                }
            }

            MotionEvent.ACTION_UP -> {
                if (isClickAction) {
                    performTap()
                }
                if (pointerCount == 2) {
                    resetPressedPoints()
                }
                parent?.requestDisallowInterceptTouchEvent(false)
            }

            MotionEvent.ACTION_MOVE -> {
                if (pointerCount == 1) {
                    updateClickAction(event)
                    if (!isClickAction) {
                        parent?.requestDisallowInterceptTouchEvent(false)
                    }
                }
                if (pointerCount == 2) {
                    applyPinch(view, event)
                }
            }

            MotionEvent.ACTION_POINTER_DOWN -> {
                if (pointerCount == 2) {
                    parent?.requestDisallowInterceptTouchEvent(true)
                    pressedPoint1X = event.getX(0)
                    pressedPoint2X = event.getX(1)
                    pressedPoint1Y = event.getY(0)
                    pressedPoint2Y = event.getY(1)
                    distBeforeMove = spacing(event)
                }
            }

            MotionEvent.ACTION_POINTER_UP -> {
                if (pointerCount == 2) {
                    parent?.requestDisallowInterceptTouchEvent(false)
                }
            }

            MotionEvent.ACTION_CANCEL -> {
                parent?.requestDisallowInterceptTouchEvent(false)
                if (pointerCount == 2) {
                    resetPressedPoints()
                }
            }
        }
        return true
    }

    private fun updateClickAction(event: MotionEvent) {
        val xDistance = abs(event.x - touchDownPointX)
        val yDistance = abs(event.y - touchDownPointY)
        if (xDistance >= CLICK_ACTION_MAX_MOVE_DISTANCE || yDistance >= CLICK_ACTION_MAX_MOVE_DISTANCE) {
            isClickAction = false
        }
    }

    private fun resetPressedPoints() {
        pressedPoint1X = 0f
        pressedPoint1Y = 0f
        pressedPoint2X = 0f
        pressedPoint2Y = 0f
    }

    private fun applyPinch(view: View, event: MotionEvent) {
        if (scaleX > 1) {
            val lessX = ((event.getX(0) - pressedPoint1X) / 2 + (event.getX(1) - pressedPoint2X) / 2)
            val lessY = ((event.getY(0) - pressedPoint1Y) / 2 + (event.getY(1) - pressedPoint2Y) / 2)
            setSelfPivot(-lessX, -lessY)
        }
        val space = spacing(event) - distBeforeMove
        val scale = (scaleX + space / view.width).toFloat().coerceIn(SCALE_MIN, SCALE_MAX)
        scaleX = scale
        scaleY = scale
    }

    private fun setSelfPivot(lessX: Float, lessY: Float) {
        var pivotXValue = pivotX + lessX
        var pivotYValue = pivotY + lessY
        when {
            pivotXValue < 0 && pivotYValue < 0 -> {
                pivotXValue = 0f
                pivotYValue = 0f
            }

            pivotXValue > 0 && pivotYValue < 0 -> {
                pivotYValue = 0f
                pivotXValue = pivotXValue.coerceAtMost(width.toFloat())
            }

            pivotXValue < 0 && pivotYValue > 0 -> {
                pivotXValue = 0f
                pivotYValue = pivotYValue.coerceAtMost(height.toFloat())
            }

            else -> {
                pivotXValue = pivotXValue.coerceAtMost(width.toFloat())
                pivotYValue = pivotYValue.coerceAtMost(height.toFloat())
            }
        }
        pivotX = pivotXValue
        pivotY = pivotYValue
    }

    private fun spacing(event: MotionEvent): Double {
        if (event.pointerCount != 2) {
            return 0.0
        }
        val x = event.getX(0) - event.getX(1)
        val y = event.getY(0) - event.getY(1)
        return sqrt((x * x + y * y).toDouble())
    }
}
