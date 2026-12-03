package uts.sdk.modules.atomicx.kotlin

import android.content.Context
import android.graphics.Outline
import android.util.AttributeSet
import android.util.Log
import android.util.TypedValue
import android.view.View
import android.view.ViewOutlineProvider
import android.widget.FrameLayout
import io.trtc.tuikit.atomicxcore.api.device.DeviceStatus
import io.trtc.tuikit.atomicxcore.api.room.RoomParticipant
import io.trtc.tuikit.atomicxcore.api.view.FillMode
import io.trtc.tuikit.atomicxcore.api.view.RoomParticipantView
import io.trtc.tuikit.atomicxcore.api.view.VideoStreamType

private const val TAG = "EduParticipantView"

class EduParticipantRenderView(
    context: Context,
    attrs: AttributeSet? = null,
) : FrameLayout(context, attrs) {

    private var roomID: String = ""
    private var userID: String = ""
    private var userName: String = ""
    private var avatarURL: String = ""
    private var nameCard: String = ""
    private var hasStream: Boolean = false
    private var streamType: VideoStreamType = VideoStreamType.CAMERA
    private var fillMode: FillMode = FillMode.FILL
    private var isActive: Boolean = false
    private var cornerRadiusPx: Float = 0f

    private var renderer: RoomParticipantView? = null
    private var boundKey: String = ""
    private var lastTrace: String = ""

    init {
        outlineProvider = object : ViewOutlineProvider() {
            override fun getOutline(view: View, outline: Outline) {
                outline.setRoundRect(0, 0, view.width, view.height, cornerRadiusPx)
            }
        }
        clipToOutline = true
    }

    override fun onAttachedToWindow() {
        super.onAttachedToWindow()
        refresh()
    }

    override fun onDetachedFromWindow() {
        releaseRenderer()
        super.onDetachedFromWindow()
    }

    override fun onSizeChanged(w: Int, h: Int, oldw: Int, oldh: Int) {
        super.onSizeChanged(w, h, oldw, oldh)
        layoutRenderer()
        post {
            layoutRenderer()
            updateActive()
        }
    }

    override fun onLayout(changed: Boolean, left: Int, top: Int, right: Int, bottom: Int) {
        super.onLayout(changed, left, top, right, bottom)
        layoutRenderer()
    }

    /**
     * 渲染器是在数据到达后才 addView 的，此时宿主的首轮布局已经结束，uni-app x 不保证会重新测量子视图。
     * 这里按自身尺寸显式测量并布局，否则渲染器会停留在 0 尺寸，引擎绑定不到有效的画布大小。
     */
    private fun layoutRenderer() {
        val view = renderer ?: return
        val w = width
        val h = height
        if (w <= 0 || h <= 0) return
        if (view.width == w && view.height == h) return
        view.measure(
            MeasureSpec.makeMeasureSpec(w, MeasureSpec.EXACTLY),
            MeasureSpec.makeMeasureSpec(h, MeasureSpec.EXACTLY)
        )
        view.layout(0, 0, w, h)
    }

    private fun trace(message: String) {
        if (message == lastTrace) return
        lastTrace = message
        Log.i(TAG, "[$roomID|$userID|${streamType.name}] $message")
    }

    fun setRoomID(value: Any?) {
        val next = value as? String ?: ""
        if (next == roomID) return
        roomID = next
        releaseRenderer()
        refresh()
    }

    fun setUserID(value: Any?) {
        val next = value as? String ?: ""
        if (next == userID) return
        userID = next
        refresh()
    }

    fun setUserName(value: Any?) {
        val next = value as? String ?: ""
        if (next == userName) return
        userName = next
        updateParticipantOnly()
    }

    fun setAvatarURL(value: Any?) {
        val next = value as? String ?: ""
        if (next == avatarURL) return
        avatarURL = next
        updateParticipantOnly()
    }

    fun setNameCard(value: Any?) {
        val next = value as? String ?: ""
        if (next == nameCard) return
        nameCard = next
        updateParticipantOnly()
    }

    fun setHasStream(value: Any?) {
        val next = value as? Boolean ?: false
        if (next == hasStream) return
        hasStream = next
        refresh()
    }

    fun setStreamType(value: Any?) {
        val next = if ((value as? Number)?.toInt() == 1) VideoStreamType.SCREEN else VideoStreamType.CAMERA
        if (next == streamType) return
        streamType = next
        refresh()
    }

    fun setFillMode(value: Any?) {
        val next = if ((value as? Number)?.toInt() == 1) FillMode.FIT else FillMode.FILL
        if (next == fillMode) return
        fillMode = next
        renderer?.setFillMode(next)
    }

    fun setActive(value: Any?) {
        val next = value as? Boolean ?: false
        if (next == isActive) return
        isActive = next
        updateActive()
    }

    fun setCornerRadius(value: Any?) {
        val dp = (value as? Number)?.toFloat() ?: 0f
        cornerRadiusPx = TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, dp, resources.displayMetrics)
        invalidateOutline()
    }

    /**
     * RoomParticipantView 的 init / updateParticipant 只接受完整的 RoomParticipant 对象，
     * 这里用 UI 层下传的字段拼出渲染所需的最小对象，不再自行订阅引擎查成员列表。
     */
    private fun buildParticipant(): RoomParticipant {
        val participant = RoomParticipant()
        participant.userID = userID
        participant.userName = userName
        participant.avatarURL = avatarURL
        participant.nameCard = nameCard
        val status = if (hasStream) DeviceStatus.ON else DeviceStatus.OFF
        if (streamType == VideoStreamType.SCREEN) {
            participant.screenShareStatus = status
        } else {
            participant.cameraStatus = status
        }
        return participant
    }

    private fun refresh() {
        if (!isAttachedToWindow) return
        if (userID.isEmpty() || !hasStream) {
            trace("no stream, userID=$userID hasStream=$hasStream size=${width}x$height active=$isActive")
            releaseRenderer()
            return
        }
        bind()
    }

    private fun bind() {
        val key = "$roomID|$userID|${streamType.name}"
        val current = renderer
        if (current != null && boundKey == key) {
            current.updateParticipant(buildParticipant())
            current.setFillMode(fillMode)
            updateActive()
            return
        }
        releaseRenderer()
        try {
            val view = RoomParticipantView(context)
            view.setActive(false)
            addView(view, LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.MATCH_PARENT))
            view.setFillMode(fillMode)
            view.init(streamType, buildParticipant())
            renderer = view
            boundKey = key
            layoutRenderer()
            updateActive()
            post {
                layoutRenderer()
                updateActive()
            }
            trace("bound, size=${width}x$height active=$isActive")
        } catch (e: Throwable) {
            Log.w(TAG, "bind failed, roomID:$roomID userID:$userID error:$e")
            releaseRenderer()
        }
    }

    private fun updateParticipantOnly() {
        val view = renderer ?: return
        view.updateParticipant(buildParticipant())
    }

    private fun updateActive() {
        val view = renderer ?: return
        val ready = isActive && isAttachedToWindow && width > 0 && height > 0
        view.setActive(ready)
        if (!ready) {
            trace("renderer inactive, active=$isActive attached=$isAttachedToWindow size=${width}x$height")
        }
    }

    private fun releaseRenderer() {
        val view = renderer ?: return
        view.setActive(false)
        removeView(view)
        renderer = null
        boundKey = ""
    }
}
