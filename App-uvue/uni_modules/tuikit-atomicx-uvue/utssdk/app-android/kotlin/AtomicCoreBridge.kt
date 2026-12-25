package uts.sdk.modules.atomicx.kotlin

import com.google.gson.Gson
import com.google.gson.GsonBuilder
import com.google.gson.ToNumberPolicy
import com.google.gson.reflect.TypeToken
import org.json.JSONObject

/**
 * uniapp 侧的参数转换。
 *
 * 本对象只负责一件事：把 uniapp 传入的 JSON string 参数转换为 EngineBridge 需要的 `Map<String, Any>`。
 */
object AtomicCoreBridge {

    private const val API_START_CAMERA_TEST = "DeviceModule.startCameraTest"
    private const val PARAM_KEY_VIEW = "view"

    // LONG_OR_DOUBLE：保证 20 不会被解析成 20.0 后再序列化给 native
    private val paramsGson: Gson = GsonBuilder()
        .setObjectToNumberStrategy(ToNumberPolicy.LONG_OR_DOUBLE)
        .create()

    private val paramsMapType = object : TypeToken<Map<String, Any>>() {}.type

    /**
     * 把 JSON string 参数转换为 EngineBridge 的 `params`。
     *
     * - 空串或解析失败返回空 Map
     * - `DeviceModule.startCameraTest` 的 `view` 由 JS 传 viewID，这里换成已注册预览视图的 native 指针
     *
     * @param api API 标识，用于判断是否需要特殊转换
     * @param paramsJson JSON string 参数
     */
    @JvmStatic
    fun parseParamsMap(api: String, paramsJson: String): Map<String, Any> {
        if (paramsJson.isEmpty()) return emptyMap()
        val params: Map<String, Any> = try {
            paramsGson.fromJson<Map<String, Any>>(paramsJson, paramsMapType) ?: emptyMap()
        } catch (e: Exception) {
            Logger.w("AtomicCoreBridge parseParamsMap failed, api:$api, error:$e")
            emptyMap()
        }
        if (api == API_START_CAMERA_TEST) {
            val viewID = params[PARAM_KEY_VIEW] as? String
            val pointer = viewID?.let { CameraTestViewRegistry.resolvePointer(it) }
            if (pointer != null) {
                return params + (PARAM_KEY_VIEW to pointer)
            }
        }
        return params
    }

    /** 把证书 JSON 转成 LoginStore.setCertificateID 要求的 `Map<String, String>`。 */
    @JvmStatic
    fun parseCertificateMap(json: String): Map<String, String> {
        val result = mutableMapOf<String, String>()
        try {
            val obj = JSONObject(json)
            val keys = obj.keys()
            while (keys.hasNext()) {
                val key = keys.next()
                result[key] = obj.get(key).toString()
            }
        } catch (e: Exception) {
            Logger.w("AtomicCoreBridge parseCertificateMap failed, error:$e")
        }
        return result
    }
}
