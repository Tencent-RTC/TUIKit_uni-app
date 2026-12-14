import Foundation

/// 通话渲染层使用的值类型与枚举（对齐 Android `api.call` / `api.device` 中的同名类型）。
///
/// 为避免与 `AtomicXCore` 内公开的 `CallLayoutTemplate` / `VolumeLevel` / `NetworkQuality`
/// 等类型重名，这里统一采用 `Call*` 前缀的独立命名；取值语义与 native 引擎事件载荷
/// （`CallModule.stateChanged` / `DeviceModule.*`，详见 `state/call/CallState.ts`）保持一致。

/// 通话媒体类型（Android `CallMediaType`：Audio=1, Video=2）。
enum CallMediaKind: Int {
    case audio = 1
    case video = 2
}

/// 参与者通话状态（Android `CallParticipantStatus`：None=0, Waiting=1, Accept=2）。
enum CallMemberStatus: Int {
    case none = 0
    case waiting = 1
    case accept = 2
}

/// 网络质量（Android `NetworkQuality`）。
enum CallNetQuality: Int {
    case unknown = 0
    case excellent = 1
    case good = 2
    case poor = 3
    case bad = 4
    case veryBad = 5
    case down = 6
}

/// 麦克风音量等级（Android `VolumeLevel`）。
enum CallMicVolumeLevel {
    case mute
    case low
    case medium
    case high
    case peak
}

/// 设备开关状态（Android `DeviceStatus`：OFF=0, ON=1）。
enum CallDeviceState: Int {
    case off = 0
    case on = 1
}

/// 渲染布局模板（Android `CallLayoutTemplate`）。
enum CallLayoutMode {
    case float
    case grid
    case pip
}

/// 当前活跃通话信息（对齐 Android `CallInfo`）。
struct CallSession: Equatable {
    var callId: String = ""
    var roomId: String = ""
    var inviterId: String = ""
    var inviteeIds: [String] = []
    var chatGroupId: String = ""
    var mediaType: CallMediaKind = .audio
    var startTime: Int = 0
    var duration: Int = 0

    var isEmpty: Bool { callId.isEmpty }
}

/// 单个通话参与者信息（对齐 Android `CallParticipantInfo`）。
struct CallMember: Equatable {
    var id: String = ""
    var name: String = ""
    var avatarURL: String = ""
    var remark: String = ""
    var status: CallMemberStatus = .none
    var isMicrophoneOpened: Bool = false
    var isCameraOpened: Bool = false
}
