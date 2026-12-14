package uts.sdk.modules.atomicx.kotlin

import com.tencent.imsdk.v2.V2TIMManager
import io.trtc.tuikit.atomicxcore.api.ExperimentalAPICallback
import io.trtc.tuikit.atomicxcore.api.call.CallStore
import io.trtc.tuikit.atomicxcore.api.room.RoomStore
import io.trtc.tuikit.atomicxcore.engine.EngineBridge
import org.json.JSONObject

private const val TAG = "UTS-ExperimentalApi: "

/**
 * 实验性接口统一入口，全部走 atomicx-core 的 callExperimentalAPI。
 *
 * jsonString 形如 {"api": "...", "params": {...}}。
 */
object ExperimentalApiInvoker {

    // const data = { "api": "setTestEnvironment", "params": { "enableRoomTestEnv": true } } // 设置 IM 测试环境
    // const data = { "api": "setLocalVideoMuteImage", "params": { "image": "filePath" } }   // 设置垫片（新版暂不支持）
    fun callExperimentalAPI(jsonString: String, callback: ((String) -> Unit)?) {
        val api = parseApi(jsonString)
        if (api == "setLocalVideoMuteImage") {
            // atomicx-core 5.3 没有全局的垫片接口，只有 LiveCoreView 实例方法
            Logger.w(TAG + "setLocalVideoMuteImage is not supported by atomicx-core 5.3")
            callback?.invoke("setLocalVideoMuteImage: not supported")
            return
        }
        if (api == "setTestEnvironment") {
            V2TIMManager.getInstance().callExperimentalAPI("setTestEnvironment", true, null)
            return
        }
        RoomStore.shared().callExperimentalAPI(jsonString, object : ExperimentalAPICallback {
            override fun onResult(code: Int, message: String, jsonStr: String) {
                callback?.invoke(jsonStr)
            }
        })
    }

    /** Call 模块的实验性接口（setFramework / setBlurBackground / enableMultiDeviceAbility 等）。 */
    fun callCallExperimentalAPI(jsonString: String) {
        CallStore.shared.callExperimentalAPI(jsonString)
    }

    /**
     * TRTC 进房时的 ReportFrameworkInfo 只从 TUIKitFrameworkInfo 取 framework，
     * 为空则回退上报 native(1)。LoginModule.setFramework → SetTUIKitFrameworkInfo 是唯一写入口。
     */
    fun setFrameworkInfo(component: Int) {
        EngineBridge.invoke("LoginModule.setFramework", mapOf("framework" to 11, "component" to component))
    }

    private fun parseApi(jsonString: String): String {
        return try {
            JSONObject(jsonString).optString("api", "")
        } catch (e: Exception) {
            ""
        }
    }
}
