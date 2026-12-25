package uts.sdk.modules.tcGiftplayerUvue.kotlin

import android.content.Context
import android.view.View
import android.view.ViewGroup
import android.widget.FrameLayout
import io.dcloud.uts.console
import io.trtc.uikit.giftplayer.GiftPlaybackEvent
import io.trtc.uikit.giftplayer.GiftPlayer

class TCLiveGiftPlayerView(context: Context) : FrameLayout(context) {
    private val giftPlayer: GiftPlayer = GiftPlayer(context)
    private var eventListener: TCLiveGiftPlayerListener? = null

    init {
        isClickable = false
        isFocusable = false
        TUIEffectPlayerRegistration.ensureRegistered()
        val layoutParams = LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.MATCH_PARENT)
        addView(giftPlayer.view, layoutParams)
    }

    fun setListener(listener: TCLiveGiftPlayerListener?) {
        eventListener = listener
    }

    fun startPlay(url: String) {
        if (url.isEmpty()) {
            console.error("TCLiveGiftPlayerView startPlay: url is empty")
            eventListener?.onFailed("url is empty")
            return
        }
        giftPlayer.play(url) { event ->
            when (event) {
                GiftPlaybackEvent.Started -> eventListener?.onStarted()
                GiftPlaybackEvent.Finished -> eventListener?.onFinished()
                is GiftPlaybackEvent.Failed -> {
                    val message = event.error.message ?: event.error.javaClass.simpleName
                    console.error("TCLiveGiftPlayerView playback failed: $message")
                    eventListener?.onFailed(message)
                }
            }
        }
    }

    fun stopPlay() {
        giftPlayer.stop()
    }

    fun updateBottomInset(insetPx: Int) {
        val view = giftPlayer.view
        val params = view.layoutParams as? LayoutParams ?: return
        val bottom = if (insetPx < 0) 0 else insetPx
        if (params.bottomMargin == bottom) return
        params.bottomMargin = bottom
        view.layoutParams = params
    }

    override fun onDetachedFromWindow() {
        giftPlayer.stop()
        super.onDetachedFromWindow()
    }
}

interface TCLiveGiftPlayerListener {
    fun onStarted()
    fun onFinished()
    fun onFailed(message: String)
}
