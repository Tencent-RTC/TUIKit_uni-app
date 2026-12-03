import Foundation

/// uniapp 侧的参数转换。
///
/// 本类只负责一件事：把 uniapp 传入的 JSON string 参数转换为 EngineBridge 需要的参数 JSON，与 Android 的 `AtomicCoreBridge` 对应。
/// 引擎调用、查询、事件订阅都直接由 `EngineBridge` 完成。
public class AtomicCoreBridge: NSObject {

    private static let apiStartCameraTest = "DeviceModule.startCameraTest"
    private static let paramKeyView = "view"

    private override init() {
        super.init()
    }

    /// 把 JSON string 参数转换为 EngineBridge 的 `params`（JSON string）。
    ///
    /// - 空串返回 `{}`
    /// - `DeviceModule.startCameraTest` 的 `view` 由 JS 传 viewID，这里换成已注册预览视图的 native 指针
    ///
    /// - Parameters:
    ///   - api: API 标识，用于判断是否需要特殊转换
    ///   - paramsJson: JSON string 参数
    public static func parseParams(_ api: String, _ paramsJson: String) -> String {
        if paramsJson.isEmpty {
            return "{}"
        }
        guard api == apiStartCameraTest,
              var params = EngineBridge.parseJSON(paramsJson),
              let viewID = params[paramKeyView] as? String,
              let pointer = CameraTestViewRegistry.shared.resolvePointer(viewID: viewID)
        else {
            return paramsJson
        }
        params[paramKeyView] = pointer
        return EngineBridge.jsonString(from: params)
    }
}
