package uts.sdk.modules.tcGiftplayerUvue.kotlin

import android.content.Context
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import com.tencent.qcloud.tuicore.interfaces.ITUIService
import com.tencent.qcloud.tuicore.interfaces.TUIServiceCallback
import com.tencent.tcmediax.api.TCMediaXBase
import com.tencent.tcmediax.tceffectplayer.api.TCEffectAnimView
import java.util.concurrent.atomic.AtomicBoolean

class TUIEffectPlayerService : ITUIService {
    private val mainHandler = Handler(Looper.getMainLooper())

    override fun onCall(method: String, param: Map<String, Any>?): Any? = onCall(method, param, null)

    override fun onCall(method: String, param: Map<String, Any>?, callback: TUIServiceCallback?): Any? {
        if (param == null) return null
        if (method == "setLicense") {
            val context = (param["context"] as? Context)?.applicationContext ?: return null
            val url = param["licenseUrl"] as? String ?: return null
            val key = param["licenseKey"] as? String ?: return null
            TCMediaXBase.getInstance().setLicense(context, url, key) { code, message ->
                mainHandler.post { callback?.onServiceCallback(code, message, null) }
            }
            return null
        }
        val view = param["view"] as? TCEffectAnimView ?: return null
        when (method) {
            "startPlay" -> {
                val url = param["playUrl"] as? String ?: return null
                val completed = AtomicBoolean(false)
                view.setPlayListener(object : TCEffectAnimView.IAnimPlayListener {
                    private fun finish(code: Int) {
                        if (completed.compareAndSet(false, true)) {
                            mainHandler.post { callback?.onServiceCallback(code, "", null) }
                        }
                    }
                    override fun onPlayStart() = Unit
                    override fun onPlayEnd() = finish(0)
                    override fun onPlayError(code: Int) = finish(code)
                    override fun onPlayEvent(event: Int, bundle: Bundle?) = Unit
                })
                view.startPlay(url)
            }
            "stopPlay" -> {
                view.setPlayListener(null)
                view.stopPlay(param["clearLastFrame"] == true)
            }
        }
        return null
    }
}
