import AtomicXCore
import Foundation

/// 可观察值容器（对齐 Android Kotlin 的 `StateFlow`）。
///
/// - `value`：当前快照，可同步读取（对齐 `StateFlow.value`）。
/// - `observe`：注册观察者，注册即以当前值回调一次（对齐 `StateFlow.collect` 首次发射当前值），
///   返回 token 用于 `remove`。
/// - `set`：仅当值变化时才通知（去重，对齐 CallState.ts 的 fingerprint 去重）。
///
/// 线程约定：所有读写均在主线程发生（引擎事件经 `EngineBridge` 回到主线程，视图亦在主线程），
/// 因此内部不额外加锁。
final class CallObservable<T: Equatable> {

    private(set) var value: T
    private var observers: [UUID: (T) -> Void] = [:]

    init(_ value: T) {
        self.value = value
    }

    @discardableResult
    func observe(_ handler: @escaping (T) -> Void) -> UUID {
        let token = UUID()
        observers[token] = handler
        handler(value)
        return token
    }

    func remove(_ token: UUID?) {
        guard let token = token else { return }
        observers.removeValue(forKey: token)
    }

    var hasObservers: Bool { !observers.isEmpty }

    func set(_ newValue: T) {
        if newValue == value { return }
        value = newValue
        let snapshot = Array(observers.values)
        for handler in snapshot {
            handler(newValue)
        }
    }
}

/// 通话渲染层的状态事实来源（对齐 Android `CallStore.shared.observerState` + `DeviceStore.shared().deviceState`）。
///
/// 这里通过 `EngineBridge` 订阅与 JS 状态层（`state/call/CallState.uts` / `state/common/DeviceState.uts`）
/// 完全相同的引擎事件，自行维护一份可同步读取 + 可观察的快照；SDK 的 `CallStore.shared.state`
/// 在插件依赖的 AtomicXCore 5.3.6 中同样公开，后台画中画刷新直接订阅它（见 `ExperimentalApiInvoker.swift`）：
///
/// - `CallModule.stateChanged`：callInfo / selfInfo / allParticipants / speakerVolumes / networkQualities
/// - `DeviceModule.stateChanged` + `onCameraStateChanged` / `onMicrophoneStateChanged`：摄像头 / 麦克风开关
///
/// 单例在首次访问时安装订阅并常驻（随 app 生命周期），不主动反订阅；native 模块由 JS 侧
/// `useCallState()` 创建，事件经引擎统一 fan-out 给所有订阅者，故本 store 能收到同一份推送。
final class CallStateStore {

    static let shared = CallStateStore()

    let activeCall = CallObservable<CallSession>(CallSession())
    let selfInfo = CallObservable<CallMember>(CallMember())
    let allParticipants = CallObservable<[CallMember]>([])
    let speakerVolumes = CallObservable<[String: Int]>([:])
    let networkQualities = CallObservable<[String: CallNetQuality]>([:])
    let cameraStatus = CallObservable<CallDeviceState>(.off)
    let microphoneStatus = CallObservable<CallDeviceState>(.off)

    /// 按 userId 的参与者快照（对齐官方 iOS 引擎的 `StatePublisherSelector` + `removeDuplicates`）。
    /// 引擎每次 `CallModule.stateChanged` 推整份状态，直接广播 `allParticipants` 会让所有格子一起重绘；
    /// 这里只把「自己那一条」的变化推给对应视图，且由 `CallObservable` 去重。
    private var memberObservables: [String: CallObservable<CallMember>] = [:]

    private var subscriptionTokens: [String] = []
    private var isInstalled = false

    private init() {
        install()
    }

    /// 触发单例初始化（安装引擎订阅）。供视图在使用前显式调用，确保尽早开始累积状态。
    func ensureStarted() {}

    private func install() {
        if isInstalled { return }
        isInstalled = true

        subscriptionTokens.append(EngineBridge.subscribe("CallModule.stateChanged") { [weak self] _, jsonData in
            atomicRunOnMain { self?.handleCallStateChanged(jsonData) }
        })
        subscriptionTokens.append(EngineBridge.subscribe("DeviceModule.stateChanged") { [weak self] _, jsonData in
            atomicRunOnMain { self?.handleDeviceStateChanged(jsonData) }
        })
        subscriptionTokens.append(EngineBridge.subscribe("DeviceModule.onCameraStateChanged") { [weak self] _, jsonData in
            atomicRunOnMain { self?.handleCameraStateChanged(jsonData) }
        })
        subscriptionTokens.append(EngineBridge.subscribe("DeviceModule.onMicrophoneStateChanged") { [weak self] _, jsonData in
            atomicRunOnMain { self?.handleMicrophoneStateChanged(jsonData) }
        })
    }

    /// 取（或创建）某个 userId 的独立可观察快照，供单个 `CallParticipantView` 订阅。
    func observeMember(_ id: String) -> CallObservable<CallMember> {
        if let observable = memberObservables[id] { return observable }
        let member = allParticipants.value.first { $0.id == id } ?? CallMember()
        let observable = CallObservable<CallMember>(member)
        memberObservables[id] = observable
        return observable
    }

    private func syncMemberObservables() {
        guard !memberObservables.isEmpty else { return }
        var current: [String: CallMember] = [:]
        for member in allParticipants.value where !member.id.isEmpty {
            current[member.id] = member
        }
        for (id, observable) in memberObservables {
            // 成员暂时不在名单里时保留上一份快照，视图的增删由布局层负责，不在此处清空状态。
            if let member = current[id] { observable.set(member) }
            if !observable.hasObservers { memberObservables.removeValue(forKey: id) }
        }
    }

    // MARK: - Call state

    private func handleCallStateChanged(_ jsonData: String) {
        guard let payload = EngineBridge.parseJSON(jsonData) else { return }

        if let callInfo = payload["callInfo"] as? [String: Any] {
            let previousCallId = activeCall.value.callId
            activeCall.set(Self.parseCallInfo(callInfo))
            if activeCall.value.callId != previousCallId { CallRemoteViewBindings.clear() }
        }
        if let self_ = payload["selfInfo"] as? [String: Any] {
            selfInfo.set(Self.parseMember(self_))
        }
        if let list = payload["allParticipants"] as? [[String: Any]] {
            allParticipants.set(list.map { Self.parseMember($0) })
            syncMemberObservables()
        }
        if let volumes = payload["speakerVolumes"] as? [String: Any] {
            speakerVolumes.set(Self.parseIntMap(volumes))
        }
        if let qualities = payload["networkQualities"] as? [String: Any] {
            var result: [String: CallNetQuality] = [:]
            for (key, value) in Self.parseIntMap(qualities) {
                result[key] = CallNetQuality(rawValue: value) ?? .unknown
            }
            networkQualities.set(result)
        }
    }

    // MARK: - Device state

    private func handleDeviceStateChanged(_ jsonData: String) {
        guard let payload = EngineBridge.parseJSON(jsonData),
              let property = payload["property"] as? String else { return }
        switch property {
        case "cameraStatus":
            cameraStatus.set(Self.int(payload["cameraStatus"]) == 1 ? .on : .off)
        case "microphoneStatus":
            microphoneStatus.set(Self.int(payload["microphoneStatus"]) == 1 ? .on : .off)
        default:
            break
        }
    }

    private func handleCameraStateChanged(_ jsonData: String) {
        guard let payload = EngineBridge.parseJSON(jsonData),
              let isOpen = payload["isOpen"] as? Bool else { return }
        cameraStatus.set(isOpen ? .on : .off)
    }

    private func handleMicrophoneStateChanged(_ jsonData: String) {
        guard let payload = EngineBridge.parseJSON(jsonData),
              let isOpen = payload["isOpen"] as? Bool else { return }
        microphoneStatus.set(isOpen ? .on : .off)
    }

    // MARK: - Parsing（对齐 CallState.ts 的 normalizeCallInfo / normalizeParticipant）

    private static func parseCallInfo(_ raw: [String: Any]) -> CallSession {
        let strRoomId = string(raw["strRoomId"])
        var session = CallSession()
        session.callId = string(raw["callId"])
        session.roomId = strRoomId.isEmpty ? string(raw["roomId"]) : strRoomId
        session.inviterId = string(raw["inviter"])
        session.inviteeIds = (raw["inviteeList"] as? [Any])?.map { string($0) } ?? []
        session.chatGroupId = string(raw["groupId"])
        session.mediaType = int(raw["mediaType"]) == 2 ? .video : .audio
        session.startTime = int(raw["startTime"])
        session.duration = int(raw["duration"])
        return session
    }

    private static func parseMember(_ raw: [String: Any]) -> CallMember {
        var member = CallMember()
        member.id = string(raw["id"])
        member.name = string(raw["name"])
        member.avatarURL = string(raw["avatarUrl"])
        let status = int(raw["status"])
        member.status = status == 2 ? .accept : (status == 1 ? .waiting : .none)
        member.isMicrophoneOpened = (raw["isMicrophoneOpened"] as? Bool) == true
        member.isCameraOpened = (raw["isCameraOpened"] as? Bool) == true
        return member
    }

    private static func parseIntMap(_ raw: [String: Any]) -> [String: Int] {
        var result: [String: Int] = [:]
        for (key, value) in raw {
            result[key] = int(value)
        }
        return result
    }

    private static func string(_ value: Any?) -> String {
        if let s = value as? String { return s }
        if let n = value as? NSNumber { return n.stringValue }
        return ""
    }

    private static func int(_ value: Any?) -> Int {
        if let n = value as? NSNumber { return n.intValue }
        if let i = value as? Int { return i }
        if let d = value as? Double { return Int(d) }
        if let s = value as? String, let i = Int(s) { return i }
        return 0
    }
}
