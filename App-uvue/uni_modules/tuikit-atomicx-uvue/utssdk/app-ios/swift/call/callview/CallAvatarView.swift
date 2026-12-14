import UIKit

/// 通话头像视图（对齐 Android `CallAvatarView`）。
///
/// 优先使用显式 `avatarURL`，缺省时回退 [CallViewAssets.defaultAvatarImage] 占位；
/// 支持注入本地绝对路径图片（对齐 Android `loadLocalFileToImageView` 直写）。
///
/// 说明：Android 在 `avatarURL` 为空时会按 userID 向 IMSDK 拉取资料头像；iOS 侧参与者
/// 信息（`CallMember.avatarURL`）已由 native 通话模块从 IM 填充，故此处直接采用 `avatarURL`，
/// 不再单独访问 IMSDK，缺省时走默认占位，与 Android 的最终呈现一致。
final class CallAvatarView: UIImageView {

    var round: CGFloat = 0 {
        didSet { applyCorner() }
    }

    private var currentUserID: String = ""
    private var currentAvatarURL: String = ""

    override init(frame: CGRect = .zero) {
        super.init(frame: frame)
        setupUI()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupUI()
    }

    convenience init(userID: String) {
        self.init(frame: .zero)
        setUser(userID: userID)
    }

    private func setupUI() {
        contentMode = .scaleAspectFill
        clipsToBounds = true
        image = CallViewAssets.defaultAvatarImage
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        applyCorner()
    }

    private func applyCorner() {
        layer.cornerRadius = round
        layer.masksToBounds = round > 0 || clipsToBounds
    }

    func setUser(userID: String, avatarURL: String = "") {
        if currentUserID == userID && currentAvatarURL == avatarURL && image != nil { return }
        currentUserID = userID
        currentAvatarURL = avatarURL
        CallImageLoader.cancel(self)
        if avatarURL.isEmpty {
            image = CallViewAssets.defaultAvatarImage
            return
        }
        CallImageLoader.load(into: self, urlString: avatarURL, placeholder: CallViewAssets.defaultAvatarImage)
    }

    /// 本地绝对路径头像直写，同时使旧 URL 请求失效（对齐 Android `invalidateAvatarRequests` + 直写）。
    func setLocalImage(path: String) {
        invalidateAvatarRequests()
        if let local = CallImageLoader.loadLocalFile(path) {
            image = local
        } else {
            image = CallViewAssets.defaultAvatarImage
        }
    }

    func invalidateAvatarRequests() {
        CallImageLoader.cancel(self)
        currentUserID = ""
        currentAvatarURL = ""
    }
}
