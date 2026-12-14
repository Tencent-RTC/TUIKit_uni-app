import CoreFoundation
import Foundation
import UIKit

/// iOS 屏幕共享协调。引擎和扩展握手均不依赖 App Group。
/// 引擎调用统一走本模块的 `EngineBridge` 包装（swift/EngineBridge.swift），不直接引用 AtomicXCore.EngineBridge。
/// 扩展通过 Darwin 跨进程通知报告广播启动和结束，主 App 收到启动通知后再调用引擎。
public final class ScreenShareCoordinator {

    public static let shared = ScreenShareCoordinator()

    static let apiStartScreenShare = "DeviceModule.startScreenShare"
    static let apiStopScreenShare = "DeviceModule.stopScreenShare"

    private static let apiRoomEnterSet: Set<String> = ["RoomModule.createAndJoinRoom", "RoomModule.joinRoom"]
    private static let apiRoomLeaveSet: Set<String> = ["RoomModule.leaveRoom", "RoomModule.endRoom"]

    private static var broadcastStartedNotificationName: String {
        return broadcastNotificationName(suffix: "screenShare.started")
    }
    private static var broadcastFinishedNotificationName: String {
        return broadcastNotificationName(suffix: "screenShare.finished")
    }
    private static let stopDebounceDelay: TimeInterval = 1.5

    private static func broadcastNotificationName(suffix: String) -> String {
        let bundleID = Bundle.main.bundleIdentifier ?? "com.tencentcloud.tuikit.room"
        return "\(bundleID).\(suffix)"
    }

    /// 仅在主线程读写
    private var screenCapturedObserver: NSObjectProtocol?
    private var isBroadcastObserverRegistered = false
    private var isBroadcastStarted = false
    private var isScreenSharing = false
    private var stopDebounceWorkItem: DispatchWorkItem?

    private static let darwinCallback: CFNotificationCallback = { _, observer, name, _, _ in
        guard let observer = observer, let name = name else { return }
        let coordinator = Unmanaged<ScreenShareCoordinator>.fromOpaque(observer).takeUnretainedValue()
        let notificationName = name.rawValue as String
        DispatchQueue.main.async {
            if notificationName == ScreenShareCoordinator.broadcastStartedNotificationName {
                coordinator.handleBroadcastStarted()
            } else if notificationName == ScreenShareCoordinator.broadcastFinishedNotificationName {
                coordinator.handleBroadcastFinished()
            }
        }
    }

    private init() {}

    // MARK: - Intercept

    /// 返回 true 表示已处理（调用方不再下发引擎）。
    public func intercept(
        _ api: String,
        _ callback: @escaping (_ code: NSNumber, _ message: String, _ data: String) -> Void
    ) -> Bool {
        let handler: (Int, String, String) -> Void = { code, message, data in
            callback(NSNumber(value: code), message, data)
        }
        if api == Self.apiStartScreenShare {
            atomicRunOnMain { self.start(callback: handler) }
            return true
        }
        if api == Self.apiStopScreenShare {
            atomicRunOnMain { self.stop(callback: handler) }
            return true
        }
        return false
    }

    /// 参数用 NSNumber 与 index.uts 的回调参数类型一致，免去 UTS 侧转换。
    public func onRoomLifecycleResult(_ api: String, _ resultCode: NSNumber) {
        guard resultCode.intValue == 0 else { return }
        if Self.apiRoomEnterSet.contains(api) {
            atomicRunOnMain { self.registerScreenCapturedNotification() }
        } else if Self.apiRoomLeaveSet.contains(api) {
            atomicRunOnMain { self.removeScreenCapturedNotification() }
        }
    }

    // MARK: - Start / Stop

    private func start(callback: (Int, String, String) -> Void) {
        registerScreenCapturedNotification()
        BroadcastLauncher.launch()
        callback(0, "", "")
    }

    private func stop(callback: @escaping (Int, String, String) -> Void) {
        isScreenSharing = false
        stopDebounceWorkItem?.cancel()
        stopDebounceWorkItem = nil
        EngineBridge.invoke(
            api: Self.apiStopScreenShare, params: [:], id: "", completion: callback)
    }

    private func startEngineScreenShare() {
        EngineBridge.invoke(api: Self.apiStartScreenShare, params: [:], id: "", completion: nil)
    }

    private func stopEngineScreenShare() {
        EngineBridge.invoke(api: Self.apiStopScreenShare, params: [:], id: "", completion: nil)
    }

    // MARK: - Capture and broadcast notifications

    private func registerScreenCapturedNotification() {
        if screenCapturedObserver == nil {
            screenCapturedObserver = NotificationCenter.default.addObserver(
                forName: UIScreen.capturedDidChangeNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                guard let self = self else { return }
                if UIScreen.main.isCaptured {
                    self.stopDebounceWorkItem?.cancel()
                    self.stopDebounceWorkItem = nil
                } else {
                    self.scheduleStopIfNeeded()
                }
            }
        }
        registerBroadcastNotifications()
    }

    private func removeScreenCapturedNotification() {
        if let observer = screenCapturedObserver {
            NotificationCenter.default.removeObserver(observer)
            screenCapturedObserver = nil
        }
        removeBroadcastNotifications()
        stopDebounceWorkItem?.cancel()
        stopDebounceWorkItem = nil
        isBroadcastStarted = false
        isScreenSharing = false
    }

    private func registerBroadcastNotifications() {
        guard !isBroadcastObserverRegistered else { return }
        let center = CFNotificationCenterGetDarwinNotifyCenter()
        let observer = Unmanaged.passUnretained(self).toOpaque()
        for name in [Self.broadcastStartedNotificationName, Self.broadcastFinishedNotificationName] {
            CFNotificationCenterAddObserver(
                center, observer, Self.darwinCallback, name as CFString, nil, .deliverImmediately)
        }
        isBroadcastObserverRegistered = true
    }

    private func removeBroadcastNotifications() {
        guard isBroadcastObserverRegistered else { return }
        let center = CFNotificationCenterGetDarwinNotifyCenter()
        let observer = Unmanaged.passUnretained(self).toOpaque()
        for name in [Self.broadcastStartedNotificationName, Self.broadcastFinishedNotificationName] {
            CFNotificationCenterRemoveObserver(center, observer, CFNotificationName(name as CFString), nil)
        }
        isBroadcastObserverRegistered = false
    }

    private func handleBroadcastStarted() {
        stopDebounceWorkItem?.cancel()
        stopDebounceWorkItem = nil
        isBroadcastStarted = true
        guard !isScreenSharing else { return }
        isScreenSharing = true
        startEngineScreenShare()
    }

    private func handleBroadcastFinished() {
        isBroadcastStarted = false
        scheduleStopIfNeeded()
    }

    private func scheduleStopIfNeeded() {
        guard isScreenSharing else { return }
        stopDebounceWorkItem?.cancel()
        let workItem = DispatchWorkItem { [weak self] in
            guard let self = self, self.isScreenSharing else { return }
            if !self.isBroadcastStarted || !UIScreen.main.isCaptured {
                self.isScreenSharing = false
                self.stopEngineScreenShare()
            }
        }
        stopDebounceWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.stopDebounceDelay, execute: workItem)
    }
}
