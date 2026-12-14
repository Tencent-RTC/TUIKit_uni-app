import AtomicXCore
import Foundation
import UIKit

public class EduParticipantRenderView: UIView {

    private var roomID = ""
    private var userID = ""
    private var userName = ""
    private var avatarURL = ""
    private var nameCard = ""
    private var hasStream = false
    private var streamType: VideoStreamType = .camera
    private var fillMode: FillMode = .fill
    private var isActive = false

    private var renderer: RoomParticipantView?
    private var boundKey = ""
    private var lastTrace = ""

    override init(frame: CGRect = .zero) {
        super.init(frame: frame)
        backgroundColor = .clear
        clipsToBounds = true
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        backgroundColor = .clear
        clipsToBounds = true
    }

    public override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil {
            refresh()
        } else {
            releaseRenderer()
        }
    }

    public override func layoutSubviews() {
        super.layoutSubviews()
        layoutRenderer()
        updateActive()
    }

    /// 渲染器是在数据到达后才 addSubview 的，`didMoveToWindow` 又早于首轮 `layoutSubviews`，
    /// 绑定时 bounds 可能仍为零。autoresizingMask 从零尺寸起算是退化的，不会自行恢复，
    /// 这里每轮布局按自身 bounds 显式对齐，否则渲染器停在 0 尺寸、引擎绑定不到有效画布。
    private func layoutRenderer() {
        guard let view = renderer else { return }
        guard bounds.width > 0, bounds.height > 0 else { return }
        if view.frame == bounds { return }
        view.frame = bounds
    }

    public func setRoomID(_ value: Any) {
        let next = value as? String ?? ""
        if next == roomID { return }
        roomID = next
        releaseRenderer()
        refresh()
    }

    public func setUserID(_ value: Any) {
        let next = value as? String ?? ""
        if next == userID { return }
        userID = next
        refresh()
    }

    public func setUserName(_ value: Any) {
        let next = value as? String ?? ""
        if next == userName { return }
        userName = next
    }

    public func setAvatarURL(_ value: Any) {
        let next = value as? String ?? ""
        if next == avatarURL { return }
        avatarURL = next
    }

    public func setNameCard(_ value: Any) {
        let next = value as? String ?? ""
        if next == nameCard { return }
        nameCard = next
    }

    public func setHasStream(_ value: Any) {
        let next = (value as? NSNumber)?.boolValue ?? false
        if next == hasStream { return }
        hasStream = next
        refresh()
    }

    public func setStreamType(_ value: Any) {
        let next: VideoStreamType = (value as? NSNumber)?.intValue == 1 ? .screen : .camera
        if next == streamType { return }
        streamType = next
        refresh()
    }

    public func setFillMode(_ value: Any) {
        let next: FillMode = (value as? NSNumber)?.intValue == 1 ? .fit : .fill
        if next == fillMode { return }
        fillMode = next
        renderer?.setFillMode(next == .fit ? 1 : 0)
    }

    public func setActive(_ value: Any) {
        let next = (value as? NSNumber)?.boolValue ?? false
        if next == isActive { return }
        isActive = next
        updateActive()
    }

    public func setCornerRadius(_ value: Any) {
        layer.cornerRadius = CGFloat((value as? NSNumber)?.doubleValue ?? 0)
        layer.masksToBounds = true
    }

    // MARK: - Rendering

    private func trace(_ message: String) {
        if message == lastTrace { return }
        lastTrace = message
        NSLog("[EduParticipantView] [%@|%@|%@] %@", roomID, userID, streamType == .screen ? "SCREEN" : "CAMERA", message)
    }

    private func refresh() {
        guard window != nil else { return }
        if userID.isEmpty || !hasStream {
            trace("no stream, userID=\(userID) hasStream=\(hasStream) size=\(Int(bounds.width))x\(Int(bounds.height)) active=\(isActive)")
            releaseRenderer()
            return
        }
        bind()
    }

    private func bind() {
        if renderer == nil {
            let created = RoomParticipantView()
            created.isUserInteractionEnabled = streamType == .screen
            created.frame = bounds
            created.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            addSubview(created)
            renderer = created
            boundKey = ""
        }
        guard let view = renderer else { return }
        let key = "\(roomID)|\(userID)|\(streamType)"
        if boundKey != key {
            boundKey = key
            view.setRoomID(roomID)
            view.setUserID(userID)
            view.setStreamType(streamType == .screen ? 1 : 0)
            layoutRenderer()
        }
        view.setFillMode(fillMode == .fit ? 1 : 0)
        updateActive()
        trace("bound, size=\(Int(bounds.width))x\(Int(bounds.height)) active=\(isActive)")
    }

    private func updateActive() {
        guard let view = renderer else { return }
        let rendererSize = view.bounds
        let ready = isActive && window != nil && bounds.width > 0 && bounds.height > 0
            && rendererSize.width > 0 && rendererSize.height > 0
        view.setActive(ready)
        if !ready {
            trace("renderer inactive, active=\(isActive) attached=\(window != nil) host=\(Int(bounds.width))x\(Int(bounds.height)) renderer=\(Int(rendererSize.width))x\(Int(rendererSize.height))")
        }
    }

    private func releaseRenderer() {
        guard let view = renderer else { return }
        view.setActive(false)
        view.removeFromSuperview()
        renderer = nil
        boundKey = ""
    }
}
