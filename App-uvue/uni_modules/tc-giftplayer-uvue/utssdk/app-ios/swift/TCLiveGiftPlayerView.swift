import UIKit
import DCloudUTSFoundation
import TCGiftPlayerKit

public class TCLiveGiftPlayerView: UIView {
    public weak var delegate: TCLiveGiftPlayerViewDelegate?

    private let giftPlayer = TCGiftPlayer()
    private var pendingURL: String?
    private var bottomInsetPx: CGFloat = 0

    public override init(frame: CGRect) {
        super.init(frame: frame)
        setupPlayerView()
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupPlayerView()
    }

    private func setupPlayerView() {
        TCEffectPlayerKitRegisterServices()
        backgroundColor = .clear
        isUserInteractionEnabled = false
        addSubview(giftPlayer.view)
        applyBottomInset()
    }

    public override func layoutSubviews() {
        super.layoutSubviews()
        giftPlayer.view.frame = CGRect(x: 0, y: 0, width: bounds.width, height: max(bounds.height - bottomInsetPx, 0))
        flushPendingPlayIfReady()
    }

    public override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil {
            flushPendingPlayIfReady()
        } else {
            giftPlayer.stop()
        }
    }

    public func startPlay(_ url: String) {
        guard !url.isEmpty else {
            notifyFailed("url is empty")
            return
        }
        pendingURL = url
        flushPendingPlayIfReady()
    }

    private func flushPendingPlayIfReady() {
        guard let url = pendingURL else { return }
        guard window != nil, bounds.width > 0, bounds.height > 0 else { return }
        pendingURL = nil
        performPlay(url: url)
    }

    public func stopPlay() {
        pendingURL = nil
        giftPlayer.stop()
    }

    public func updateBottomInset(_ insetPx: CGFloat) {
        let value = max(insetPx, 0)
        if value == bottomInsetPx { return }
        bottomInsetPx = value
        applyBottomInset()
        setNeedsLayout()
    }

    private func applyBottomInset() {
        setNeedsLayout()
    }

    private func performPlay(url: String) {
        giftPlayer.play(resourceURL: url) { [weak self] event in
            guard let self = self else { return }
            switch event {
            case .started:
                self.delegate?.tcLiveGiftPlayerDidStart()
            case .finished:
                self.delegate?.tcLiveGiftPlayerDidFinish()
            case .failed(let error):
                print("[TCLiveGiftPlayerView] failed \(error)")
                self.notifyFailed(error.localizedDescription)
            }
        }
    }

    private func notifyFailed(_ message: String) {
        DispatchQueue.main.async { [weak self] in
            self?.delegate?.tcLiveGiftPlayerDidFail(message)
        }
    }

    deinit {
        giftPlayer.stop()
    }
}

public protocol TCLiveGiftPlayerViewDelegate: AnyObject {
    func tcLiveGiftPlayerDidStart()
    func tcLiveGiftPlayerDidFinish()
    func tcLiveGiftPlayerDidFail(_ message: String)
}

public func tcLiveGiftConfigureLicense(_ url: String, _ key: String) {
    TCEffectPlayerKitRegisterServices()
    TCGiftPlayer.configureLicense(url: url, key: key)
}

public func tcLiveGiftFailedDetail(_ message: String) -> [String: Any] {
    return ["message": message]
}
