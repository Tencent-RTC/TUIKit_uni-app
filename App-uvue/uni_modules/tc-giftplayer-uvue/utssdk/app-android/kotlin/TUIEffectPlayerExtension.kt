package uts.sdk.modules.tcGiftplayerUvue.kotlin

import android.content.Context
import com.tencent.qcloud.tuicore.interfaces.ITUIExtension
import com.tencent.qcloud.tuicore.interfaces.TUIExtensionInfo
import com.tencent.tcmediax.tceffectplayer.api.TCEffectAnimView
import com.tencent.tcmediax.tceffectplayer.api.TCEffectPlayerConstant

object TUIEffectPlayerExtension : ITUIExtension {
    override fun onGetExtension(extensionID: String, param: Map<String, Any>?): List<TUIExtensionInfo> {
        if (extensionID != TUIEffectPlayerRegistration.EXTENSION_ID || param?.containsKey("TCEffectAnimView") != true) return emptyList()
        val context = param["context"] as? Context ?: return emptyList()
        val view = TCEffectAnimView(context)
        view.setScaleType(TCEffectPlayerConstant.ScaleType.CENTER_CROP)
        return listOf(TUIExtensionInfo().apply { data = mapOf("TCEffectAnimView" to view) })
    }
}
