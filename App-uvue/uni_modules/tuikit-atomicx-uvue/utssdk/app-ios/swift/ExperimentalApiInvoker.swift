import AtomicXCore
import Combine
import DCloudUTSFoundation
import Foundation
import ImSDK_Plus
import UIKit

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

    /// TRTC 进房时的 ReportFrameworkInfo 只从 TUIKitFrameworkInfo 取 framework，
    /// 为空则回退上报 native(1)。LoginModule.setFramework → SetTUIKitFrameworkInfo 是唯一写入口。
    func setFrameworkInfo(_ component: Int) {
        EngineBridge.invoke(
            api: "LoginModule.setFramework",
            params: ["framework": 11, "component": component],
            completion: nil)
    }

    private func parseApi(_ jsonString: String) -> String {
        guard let data = jsonString.data(using: .utf8),
              let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            return ""
        }
        return object["api"] as? String ?? ""
    }
}

/// 后台系统画中画的 region 刷新器，订阅源与原生 iOS `PictureInPictureFeature` 一致。
///
/// JS 运行时在 iOS 退到后台后会被挂起，`CallLauncher` 的音量 watcher 不再触发
/// `configPictureInPicture`；`CallStateStore` 依赖 `EngineBridge` 的 stateChanged 转发，
/// 后台同样收不到。这里直接订阅 SDK 的 `CallStore.shared.state`（Combine 发布者，
/// 原生工程同款），复用 JS 最近一次下发的配置模板，只替换真实 region 的 userId 与头像后重发。
/// 前台不发配置，仍由 JS 作为唯一配置持有方。
final class CallPictureInPictureRefresher {

    static let shared = CallPictureInPictureRefresher()

    private enum Const {
        static let apiName = "configPictureInPicture"
        static let speakingVolume = 10
        static let minSpeakerDisplayInterval: TimeInterval = 5
    }

    private static let TAG = "[CallPiP]"

    private var template: [String: Any]?
    private var showingUserId = ""
    private var lastRequest = ""
    private var lastSpeakerSwitchUptime: TimeInterval?
    private var requestedAvatarURLs = Set<String>()
    private var cancellables = Set<AnyCancellable>()
    private var isInstalled = false
    private var didLogFirstEvent = false

    private init() {}

    func onConfig(_ paramsJson: String) {
        guard let outer = EngineBridge.parseJSON(paramsJson),
              let jsonStr = outer["jsonStr"] as? String,
              let request = EngineBridge.parseJSON(jsonStr),
              (request["api"] as? String) == Const.apiName,
              let params = request["params"] as? [String: Any] else { return }
        guard (params["enable"] as? Bool) == true,
              let regions = params["regions"] as? [[String: Any]],
              let userId = regions.last?["userId"] as? String else {
            template = nil
            showingUserId = ""
            lastRequest = ""
            lastSpeakerSwitchUptime = nil
            console.log(Self.TAG, "[CallPiPRefresher] config cleared")
            return
        }
        template = request
        showingUserId = userId
        lastRequest = jsonStr
        console.log(Self.TAG, "[CallPiPRefresher] config user=", userId)
        install()
    }

    private func install() {
        if isInstalled { return }
        isInstalled = true
        CallStore.shared.state
            .subscribe(StatePublisherSelector { state -> String in
                let members = state.allParticipants
                    .map { "\($0.id)_\($0.status.rawValue)" }
                    .joined(separator: ",")
                return "\(state.activeCall.callId)|\(state.selfInfo.id)|\(state.selfInfo.status.rawValue)|"
                    + "\(state.activeCall.inviteeIds.joined(separator: ","))|\(members)"
            })
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.onStateChanged() }
            .store(in: &cancellables)
        CallStore.shared.state
            .subscribe(StatePublisherSelector(keyPath: \CallState.speakerVolumes))
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.onStateChanged() }
            .store(in: &cancellables)
        _ = CallStateStore.shared.speakerVolumes.observe { [weak self] _ in self?.onStateChanged() }
        console.log(Self.TAG, "[CallPiPRefresher] CallStore subscribed")
    }

    private func onStateChanged() {
        if !didLogFirstEvent && UIApplication.shared.applicationState != .active {
            didLogFirstEvent = true
            let state = CallStore.shared.state.value
            console.log(Self.TAG, "[CallPiPRefresher] state event appState=\(UIApplication.shared.applicationState.rawValue)",
                        "callId=\(state.activeCall.callId)",
                        "members=\(state.allParticipants.count)",
                        "volumes=\(state.speakerVolumes.count)")
        }
        refresh()
    }

    private func refresh() {
        guard UIApplication.shared.applicationState != .active,
              var request = template,
              var params = request["params"] as? [String: Any],
              var regions = params["regions"] as? [[String: Any]],
              regions.count >= 2 else { return }
        let state = CallStore.shared.state.value
        guard !state.activeCall.callId.isEmpty,
              state.selfInfo.status != .none,
              state.allParticipants.count > 2,
              let picked = selectSpeaker(), !picked.isEmpty else { return }
        let previous = showingUserId
        if picked != previous {
            let now = ProcessInfo.processInfo.systemUptime
            if let lastSwitch = lastSpeakerSwitchUptime,
               now - lastSwitch < Const.minSpeakerDisplayInterval { return }
            lastSpeakerSwitchUptime = now
            showingUserId = picked
        }
        if let path = avatarPath(for: picked) {
            for index in regions.indices { regions[index]["backgroundImage"] = "file://" + path }
        } else if picked != previous {
            for index in regions.indices { regions[index].removeValue(forKey: "backgroundImage") }
        }
        regions[regions.count - 1]["userId"] = picked
        params["regions"] = regions
        request["params"] = params
        let jsonStr = EngineBridge.jsonString(from: request)
        guard jsonStr != lastRequest else { return }
        lastRequest = jsonStr
        ExperimentalApiInvoker.shared.callCallExperimentalAPI(jsonStr)
        console.log(Self.TAG, "[CallPiPRefresher] background refresh user=", picked)
    }

    private func selectSpeaker() -> String? {
        let volumes = CallStore.shared.state.value.speakerVolumes
        let candidate = volumes.keys.sorted().first { (volumes[$0] ?? 0) > Const.speakingVolume }
        return candidate?.isEmpty == false ? candidate : showingUserId
    }

    private func avatarPath(for userId: String) -> String? {
        let state = CallStore.shared.state.value
        var url = ""
        if let member = state.allParticipants.first(where: { $0.id == userId }) {
            url = member.avatarURL
        } else if state.selfInfo.id == userId {
            url = state.selfInfo.avatarURL
        }
        guard !url.isEmpty else { return nil }
        let path = NSTemporaryDirectory() + "call_bg_" + String(abs(url.hashValue))
        if FileManager.default.fileExists(atPath: path) { return path }
        if !requestedAvatarURLs.contains(url) {
            requestedAvatarURLs.insert(url)
            CallImageLoader.loadToFile(url) { [weak self] _ in self?.refresh() }
        }
        return nil
    }
}
