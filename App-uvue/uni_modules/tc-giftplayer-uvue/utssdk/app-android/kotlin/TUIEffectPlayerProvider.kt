package uts.sdk.modules.tcGiftplayerUvue.kotlin

import android.content.ContentProvider
import android.content.ContentValues
import android.content.Context
import android.database.Cursor
import android.net.Uri
import android.os.Bundle
import com.tencent.qcloud.tuicore.TUICore
import com.tencent.qcloud.tuicore.interfaces.TUIServiceCallback
import io.dcloud.uts.console

class TUIEffectPlayerProvider : ContentProvider() {
    override fun onCreate(): Boolean {
        TUIEffectPlayerRegistration.ensureRegistered()
        return true
    }
    override fun query(uri: Uri, projection: Array<String>?, selection: String?, selectionArgs: Array<String>?, sortOrder: String?): Cursor? = null
    override fun getType(uri: Uri): String? = null
    override fun insert(uri: Uri, values: ContentValues?): Uri? = null
    override fun delete(uri: Uri, selection: String?, selectionArgs: Array<String>?): Int = 0
    override fun update(uri: Uri, values: ContentValues?, selection: String?, selectionArgs: Array<String>?): Int = 0
}

object TUIEffectPlayerRegistration {
    const val SERVICE_ID = "TUIEffectPlayerService"
    const val EXTENSION_ID = "TUIEffectPlayerExtension"

    fun ensureRegistered() {
        if (TUICore.getService(SERVICE_ID) == null) {
            TUICore.registerService(SERVICE_ID, TUIEffectPlayerService())
        }
        TUICore.registerExtension(EXTENSION_ID, TUIEffectPlayerExtension)
    }
}

class TCEffectLicense {
    fun setLicense(context: Context, licenseUrl: String, licenseKey: String) {
        if (licenseUrl.isEmpty() || licenseKey.isEmpty()) {
            console.log("TCLiveGiftPlayer license skipped: empty url or key, MP4 gifts stay unavailable")
            return
        }
        TUIEffectPlayerRegistration.ensureRegistered()
        TUICore.callService(
            TUIEffectPlayerRegistration.SERVICE_ID,
            "setLicense",
            mapOf(
                "context" to context.applicationContext,
                "licenseUrl" to licenseUrl,
                "licenseKey" to licenseKey,
            ),
            object : TUIServiceCallback() {
                override fun onServiceCallback(errorCode: Int, errorMessage: String?, bundle: Bundle?) {
                    console.log("TCLiveGiftPlayer license result: code=$errorCode, message=$errorMessage")
                }
            },
        )
    }
}
