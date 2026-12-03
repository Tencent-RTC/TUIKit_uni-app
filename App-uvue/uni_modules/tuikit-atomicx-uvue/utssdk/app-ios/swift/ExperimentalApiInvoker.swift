import AtomicXCore
import DCloudUTSFoundation
import Foundation
import ImSDK_Plus

/// 实验性接口统一入口，全部走 atomicx-core 的 callExperimentalAPI，与 Android 侧 `ExperimentalApiInvoker.kt` 对应。
///
/// jsonString 形如 {"api": "...", "params": {...}}。
class ExperimentalApiInvoker {

    static let shared = ExperimentalApiInvoker()

    private static let TAG = "UTS-ExperimentalApi: "

    // const data = { "api": "setTestEnvironment", "params": { "enableRoomTestEnv": true } } // 设置 IM 测试环境
    // const data = { "api": "setLocalVideoMuteImage", "params": { "image": "filePath" } }   // 设置垫片（新版暂不支持）
    // const giftData = { "api": "setCurrentLanguage", "params": { "language" : "en"} }      // 礼物功能设置语言
    func callExperimentalAPI(_ jsonString: String, callback: @escaping (String) -> Void) {
        let api = parseApi(jsonString)
        if api == "setLocalVideoMuteImage" {
            // atomicx-core 没有全局的垫片接口，只有 LiveCoreView 实例方法
            console.warn(Self.TAG, "setLocalVideoMuteImage is not supported by atomicx-core")
            callback("setLocalVideoMuteImage: not supported")
            return
        }
        if api == "setTestEnvironment" {
            V2TIMManager.sharedInstance().callExperimentalAPI(
                api: "setTestEnvironment", param: NSNumber(value: true), succ: nil, fail: nil)
            return
        }
        RoomStore.shared.callExperimentalAPI(jsonStr: jsonString) { _, _, jsonStr in
            callback(jsonStr)
        }
    }

    /// Call 模块的实验性接口（setFramework / setBlurBackground / enableMultiDeviceAbility 等）。
    func callCallExperimentalAPI(_ jsonString: String) {
        CallStore.shared.callExperimentalAPI(jsonStr: jsonString)
    }

    private func parseApi(_ jsonString: String) -> String {
        guard let data = jsonString.data(using: .utf8),
              let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            return ""
        }
        return object["api"] as? String ?? ""
    }
}
