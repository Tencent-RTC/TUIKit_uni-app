import DCloudUTSFoundation
import UIKit

/**
 * Base 悬浮横幅（语义中立的通用顶层横幅能力）。
 *
 * 横幅直接加在 keyWindow 顶部，独立于 uni 页面生命周期。原生只负责显示与回调，
 * 数据/文案/图标/配色均由 JS 以 options JSON 下发，不含任何业务（如通话）概念。
 */
class FloatBannerManager: NSObject {

    public static let shared = FloatBannerManager()

    private static let BANNER_HEIGHT: CGFloat = 84
    private static let BANNER_TOP_MARGIN: CGFloat = 8
    private static let BANNER_SIDE_MARGIN: CGFloat = 12

    private var bannerView: UIView?
    private var avatarImageView: UIImageView?
    private var clickCallback: (() -> Void)?
    private var actionCallback: ((String) -> Void)?
    private var avatarToken = 0

    public func show(_ options: String) {
        DispatchQueue.main.async {
            guard let window = self.keyWindow() else { return }
            self.removeImmediately()

            let json = self.parse(options)
            let banner = self.buildBanner(json)
            self.bannerView = banner
            window.addSubview(banner)

            let safeTop = window.safeAreaInsets.top
            banner.frame = CGRect(
                x: FloatBannerManager.BANNER_SIDE_MARGIN,
                y: safeTop + FloatBannerManager.BANNER_TOP_MARGIN,
                width: window.bounds.width - FloatBannerManager.BANNER_SIDE_MARGIN * 2,
                height: FloatBannerManager.BANNER_HEIGHT
            )

            let targetY = banner.frame.origin.y
            banner.frame.origin.y = -FloatBannerManager.BANNER_HEIGHT
            UIView.animate(withDuration: 0.3, delay: 0, options: .curveEaseOut, animations: {
                banner.frame.origin.y = targetY
            }, completion: nil)

            self.loadAvatar(json["avatar"] as? String ?? "")
        }
    }

    public func hide() {
        DispatchQueue.main.async {
            guard let banner = self.bannerView else { return }
            self.bannerView = nil
            self.avatarImageView = nil
            self.avatarToken += 1
            UIView.animate(withDuration: 0.25, delay: 0, options: .curveEaseIn, animations: {
                banner.frame.origin.y = -FloatBannerManager.BANNER_HEIGHT
            }, completion: { _ in
                banner.removeFromSuperview()
            })
        }
    }

    public func setClickListener(_ callback: @escaping () -> Void) {
        clickCallback = callback
    }

    public func setActionListener(_ callback: @escaping (String) -> Void) {
        actionCallback = callback
    }

    public func removeListeners() {
        clickCallback = nil
        actionCallback = nil
    }

    private func buildBanner(_ json: [String: Any]) -> UIView {
        let banner = UIView()
        banner.backgroundColor = UIColor(red: 30.0/255.0, green: 33.0/255.0, blue: 42.0/255.0, alpha: 0.98)
        banner.layer.cornerRadius = 18
        banner.layer.masksToBounds = false
        banner.layer.shadowColor = UIColor.black.cgColor
        banner.layer.shadowOpacity = 0.38
        banner.layer.shadowRadius = 15
        banner.layer.shadowOffset = CGSize(width: 0, height: 6)

        let content = UIView()
        content.layer.cornerRadius = 18
        content.layer.masksToBounds = true
        content.backgroundColor = .clear
        content.translatesAutoresizingMaskIntoConstraints = false
        banner.addSubview(content)
        NSLayoutConstraint.activate([
            content.topAnchor.constraint(equalTo: banner.topAnchor),
            content.bottomAnchor.constraint(equalTo: banner.bottomAnchor),
            content.leadingAnchor.constraint(equalTo: banner.leadingAnchor),
            content.trailingAnchor.constraint(equalTo: banner.trailingAnchor)
        ])

        let tap = UITapGestureRecognizer(target: self, action: #selector(onBannerTap))
        banner.addGestureRecognizer(tap)

        let avatar = UIImageView()
        avatar.contentMode = .scaleAspectFill
        avatar.clipsToBounds = true
        avatar.layer.cornerRadius = 12
        avatar.backgroundColor = UIColor(white: 1.0, alpha: 0.18)
        avatar.translatesAutoresizingMaskIntoConstraints = false
        avatarImageView = avatar
        content.addSubview(avatar)

        let nameLabel = UILabel()
        nameLabel.text = json["title"] as? String ?? ""
        nameLabel.font = UIFont.systemFont(ofSize: 15, weight: .medium)
        nameLabel.textColor = .white
        nameLabel.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(nameLabel)

        let subLabel = UILabel()
        subLabel.text = json["subtitle"] as? String ?? ""
        subLabel.font = UIFont.systemFont(ofSize: 11)
        subLabel.textColor = UIColor(white: 1.0, alpha: 0.82)
        subLabel.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(subLabel)

        let secondary = buildCircleButton(
            json["secondaryIcon"] as? String ?? "",
            colorHex: json["secondaryColor"] as? String ?? "#ED4651",
            iconScale: CGFloat((json["secondaryIconScale"] as? NSNumber)?.doubleValue ?? 1.0),
            action: "secondary"
        )
        content.addSubview(secondary)

        let primary = buildCircleButton(
            json["primaryIcon"] as? String ?? "",
            colorHex: json["primaryColor"] as? String ?? "#51C271",
            iconScale: CGFloat((json["primaryIconScale"] as? NSNumber)?.doubleValue ?? 1.0),
            action: "primary"
        )
        content.addSubview(primary)

        NSLayoutConstraint.activate([
            avatar.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 16),
            avatar.centerYAnchor.constraint(equalTo: content.centerYAnchor),
            avatar.widthAnchor.constraint(equalToConstant: 44),
            avatar.heightAnchor.constraint(equalToConstant: 44),

            primary.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -16),
            primary.centerYAnchor.constraint(equalTo: content.centerYAnchor),
            primary.widthAnchor.constraint(equalToConstant: 44),
            primary.heightAnchor.constraint(equalToConstant: 44),

            secondary.trailingAnchor.constraint(equalTo: primary.leadingAnchor, constant: -12),
            secondary.centerYAnchor.constraint(equalTo: content.centerYAnchor),
            secondary.widthAnchor.constraint(equalToConstant: 44),
            secondary.heightAnchor.constraint(equalToConstant: 44),

            nameLabel.leadingAnchor.constraint(equalTo: avatar.trailingAnchor, constant: 12),
            nameLabel.trailingAnchor.constraint(lessThanOrEqualTo: secondary.leadingAnchor, constant: -8),
            nameLabel.bottomAnchor.constraint(equalTo: content.centerYAnchor, constant: -1),

            subLabel.leadingAnchor.constraint(equalTo: avatar.trailingAnchor, constant: 12),
            subLabel.trailingAnchor.constraint(lessThanOrEqualTo: secondary.leadingAnchor, constant: -8),
            subLabel.topAnchor.constraint(equalTo: content.centerYAnchor, constant: 3)
        ])

        return banner
    }

    // reject / accept 图标按整圆尺寸切图（图形仅占画布 43%~49%，自带留白），
    // 图标框需与圆等大（iconScale = 1）才能还原设计稿；cam 这类铺满画布的图标传更小的 iconScale。
    private func buildCircleButton(_ iconPath: String, colorHex: String, iconScale: CGFloat, action: String) -> UIView {
        let button = UIButton(type: .custom)
        button.translatesAutoresizingMaskIntoConstraints = false
        button.backgroundColor = parseColor(colorHex, fallback: .gray)
        button.layer.cornerRadius = 22
        button.layer.masksToBounds = true
        button.imageView?.contentMode = .scaleAspectFit
        let inset = 22 * (1 - min(max(iconScale, 0.1), 1))
        button.contentEdgeInsets = UIEdgeInsets(top: inset, left: inset, bottom: inset, right: inset)
        if let image = loadLocalImage(iconPath) {
            button.setImage(image.withRenderingMode(.alwaysOriginal), for: .normal)
        }
        if action == "primary" {
            button.addTarget(self, action: #selector(onPrimaryTap), for: .touchUpInside)
        } else {
            button.addTarget(self, action: #selector(onSecondaryTap), for: .touchUpInside)
        }
        return button
    }

    @objc private func onBannerTap() {
        clickCallback?()
    }

    @objc private func onPrimaryTap() {
        actionCallback?("primary")
    }

    @objc private func onSecondaryTap() {
        actionCallback?("secondary")
    }

    private func loadAvatar(_ path: String) {
        if path.isEmpty { return }
        if !path.hasPrefix("http") {
            if let image = loadLocalImage(path) {
                avatarImageView?.image = image
            }
            return
        }
        avatarToken += 1
        let token = avatarToken
        guard let url = URL(string: path) else { return }
        URLSession.shared.dataTask(with: url) { data, _, _ in
            guard let data = data, let image = UIImage(data: data) else { return }
            DispatchQueue.main.async {
                if token == self.avatarToken {
                    self.avatarImageView?.image = image
                }
            }
        }.resume()
    }

    private func loadLocalImage(_ path: String) -> UIImage? {
        if path.isEmpty { return nil }
        return UIImage(contentsOfFile: path)
    }

    private func removeImmediately() {
        guard let banner = bannerView else { return }
        bannerView = nil
        avatarImageView = nil
        avatarToken += 1
        banner.removeFromSuperview()
    }

    private func parse(_ options: String) -> [String: Any] {
        guard !options.isEmpty, let data = options.data(using: .utf8) else { return [:] }
        let json = try? JSONSerialization.jsonObject(with: data, options: [])
        return (json as? [String: Any]) ?? [:]
    }

    private func parseColor(_ hex: String, fallback: UIColor) -> UIColor {
        var str = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if str.hasPrefix("#") { str.removeFirst() }
        guard str.count == 6, let value = UInt32(str, radix: 16) else { return fallback }
        let r = CGFloat((value & 0xFF0000) >> 16) / 255.0
        let g = CGFloat((value & 0x00FF00) >> 8) / 255.0
        let b = CGFloat(value & 0x0000FF) / 255.0
        return UIColor(red: r, green: g, blue: b, alpha: 1.0)
    }

    private func keyWindow() -> UIWindow? {
        if #available(iOS 13.0, *) {
            for scene in UIApplication.shared.connectedScenes {
                if let ws = scene as? UIWindowScene {
                    for w in ws.windows where w.isKeyWindow {
                        return w
                    }
                }
            }
            for scene in UIApplication.shared.connectedScenes {
                if let ws = scene as? UIWindowScene, let w = ws.windows.first {
                    return w
                }
            }
        }
        return UIApplication.shared.keyWindow
    }
}
