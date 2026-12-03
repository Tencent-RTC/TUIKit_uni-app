import AtomicXCore
import Foundation
import UIKit

func atomicRunOnMain(_ block: @escaping () -> Void) {
    if Thread.isMainThread {
        block()
    } else {
        DispatchQueue.main.async(execute: block)
    }
}

func atomicRunOnMainSync<T>(_ block: () -> T) -> T {
    if Thread.isMainThread {
        return block()
    }
    return DispatchQueue.main.sync(execute: block)
}

/// 对应 Android 的 `io.trtc.tuikit.atomicxcore.engine.EngineBridge`：uniapp 插件与 atomicx-core 引擎的统一入口。
///
/// 底层承接 AtomicXCore 公开的 `AtomicXCore.EngineBridge`（`public`，二进制中有实现符号），
/// API 与 Android 的 EngineBridge 一一对应：
///
/// - `invoke` / `query`：入参为 JSON string，内部转成 `[String: Any]` 交给引擎；参数的业务转换由
///   `AtomicCoreBridge.parseParams` 在上游完成，本类不做任何业务判断
/// - `subscribe` / `unsubscribe`：引擎返回 `SubscriptionToken`（struct），这里映射成字符串 subscriptionID
///   供 UTS 侧持有，与 Android 的 `atomicUnsubscribers` 表同构
/// - `nativeViewToPointer`：UIView 的指针字符串，用于 `bindView` / `startCameraTest`
public final class EngineBridge: NSObject {

    private static let lock = NSLock()
    private static var tokens: [String: AtomicXCore.SubscriptionToken] = [:]
    private static var sequence: UInt64 = 0

    private override init() {
        super.init()
    }

    // MARK: - Invoke

    /// 调用 engine API（UTS 入口）。回调在主线程触发，`code == 0` 表示成功，`data` 为 JSON string（可能为空串）。
    public static func invoke(
        _ api: String,
        _ paramsJson: String,
        _ id: String,
        _ callback: @escaping (_ code: NSNumber, _ message: String, _ data: String) -> Void
    ) {
        invoke(api: api, jsonParam: paramsJson, id: id) { code, message, data in
            callback(NSNumber(value: code), message, data)
        }
    }

    static func invoke(
        api: String,
        params: [String: Any],
        id: String = "",
        completion: ((Int, String, String) -> Void)?
    ) {
        AtomicXCore.EngineBridge.invoke(
            api: api,
            params: params,
            resultHandler: { code, message, data in
                guard let completion = completion else { return }
                atomicRunOnMain {
                    completion(code, message, data ?? "")
                }
            },
            id: id
        )
    }

    private static func invoke(
        api: String,
        jsonParam: String,
        id: String,
        completion: ((Int, String, String) -> Void)?
    ) {
        invoke(api: api, params: parseJSON(jsonParam) ?? [:], id: id, completion: completion)
    }

    // MARK: - Query

    /// 同步查询 engine 状态（UTS 入口）；无结果返回空串。
    public static func query(_ api: String, _ paramsJson: String, _ id: String) -> String {
        return query(api: api, jsonParam: paramsJson, id: id) ?? ""
    }

    static func query(api: String, params: [String: Any] = [:], id: String = "") -> String? {
        return atomicRunOnMainSync { () -> String? in
            let result = AtomicXCore.EngineBridge.query(api: api, params: params, id: id)
            guard let result = result, !result.isEmpty else { return nil }
            return result
        }
    }

    private static func query(api: String, jsonParam: String, id: String) -> String? {
        return query(api: api, params: parseJSON(jsonParam) ?? [:], id: id)
    }

    // MARK: - Subscribe

    /// 订阅 engine 事件，返回 subscriptionID，用于 `unsubscribe`。回调在主线程触发。
    public static func subscribe(
        _ event: String,
        _ handler: @escaping (_ id: String, _ jsonData: String) -> Void
    ) -> String {
        let token = AtomicXCore.EngineBridge.subscribe(event: event) { id, jsonData in
            atomicRunOnMain {
                handler(id, jsonData)
            }
        }
        lock.lock()
        sequence += 1
        let subscriptionID = "sub_\(sequence)"
        tokens[subscriptionID] = token
        lock.unlock()
        return subscriptionID
    }

    public static func unsubscribe(_ subscriptionID: String) {
        lock.lock()
        let token = tokens.removeValue(forKey: subscriptionID)
        lock.unlock()
        guard let token = token else { return }
        AtomicXCore.EngineBridge.unsubscribe(token)
    }

    // MARK: - Helpers

    /// 视图的 native 指针字符串，对应 Android 的 `EngineBridge.nativeViewToPointer`。
    static func nativeViewToPointer(_ view: UIView) -> String {
        return String(UInt(bitPattern: Unmanaged.passUnretained(view).toOpaque()))
    }

    static func jsonString(from dict: [String: Any]) -> String {
        guard JSONSerialization.isValidJSONObject(dict),
              let data = try? JSONSerialization.data(withJSONObject: dict, options: []) else {
            return "{}"
        }
        return String(data: data, encoding: .utf8) ?? "{}"
    }

    static func parseJSON(_ jsonString: String) -> [String: Any]? {
        guard !jsonString.isEmpty, let data = jsonString.data(using: .utf8) else { return nil }
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }
}
