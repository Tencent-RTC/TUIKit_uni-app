import AVFoundation
import UIKit
import WebKit

public class RoomKitWebViewHelper: NSObject {
  private static var delegateKey = 0

  /// Prompts with the Info.plist usage descriptions the first time; afterwards answers at once.
  public static func requestMediaPermissions(_ completion: @escaping (Bool) -> Void) {
    AVCaptureDevice.requestAccess(for: .video) { isVideoGranted in
      AVCaptureDevice.requestAccess(for: .audio) { isAudioGranted in
        DispatchQueue.main.async {
          completion(isVideoGranted && isAudioGranted)
        }
      }
    }
  }

  public static func prepare(_ webView: WKWebView, _ allowedOrigins: [String]) {
    keepGestureInWebView(webView)
    // Below iOS 15 WKWebView has no media capture delegate, so the page-level prompt stays.
    guard #available(iOS 15.0, *) else {
      return
    }
    if webView.uiDelegate is RoomKitUIDelegate {
      return
    }
    let delegate = RoomKitUIDelegate(wrapped: webView.uiDelegate, allowedOrigins: Set(allowedOrigins))
    objc_setAssociatedObject(webView, &delegateKey, delegate, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
    webView.uiDelegate = delegate
  }

  /// Unloads the page so the web view stops its camera and microphone capture.
  public static func release(_ webView: WKWebView) {
    let load = {
      webView.stopLoading()
      webView.load(URLRequest(url: URL(string: "about:blank")!))
    }
    if Thread.isMainThread {
      load()
    } else {
      DispatchQueue.main.async(execute: load)
    }
  }

  /// The page lays itself out to the viewport, so nothing outside it needs to scroll. A pan on
  /// the web view's own scroll view, or on a scroll container the framework wraps the page in,
  /// moves the whole page under the pen and cancels the stroke. Scroll areas inside the page are
  /// separate scroll views and keep scrolling.
  private static func keepGestureInWebView(_ webView: WKWebView) {
    let scrollView = webView.scrollView
    scrollView.isScrollEnabled = false
    scrollView.contentInsetAdjustmentBehavior = .never
    scrollView.bounces = false
    scrollView.alwaysBounceVertical = false
    scrollView.alwaysBounceHorizontal = false
    var ancestor = webView.superview
    while let view = ancestor {
      if let outerScrollView = view as? UIScrollView {
        outerScrollView.isScrollEnabled = false
        outerScrollView.bounces = false
      }
      ancestor = view.superview
    }
  }
}

/**
 * Grants camera and microphone to pages from the allowed origins (`scheme://host[:port]`) so
 * only the system prompt is shown, and forwards everything else to the delegate the framework
 * installed.
 */
@available(iOS 15.0, *)
class RoomKitUIDelegate: NSObject, WKUIDelegate {
  private weak var wrapped: WKUIDelegate?
  private let allowedOrigins: Set<String>

  init(wrapped: WKUIDelegate?, allowedOrigins: Set<String>) {
    self.wrapped = wrapped
    self.allowedOrigins = allowedOrigins
  }

  func webView(
    _ webView: WKWebView,
    requestMediaCapturePermissionFor origin: WKSecurityOrigin,
    initiatedByFrame frame: WKFrameInfo,
    type: WKMediaCaptureType,
    decisionHandler: @escaping (WKPermissionDecision) -> Void
  ) {
    let port = origin.port == 0 ? "" : ":\(origin.port)"
    if allowedOrigins.contains("\(origin.`protocol`)://\(origin.host)\(port)") {
      decisionHandler(.grant)
      return
    }
    let forwarded: Void? = wrapped?.webView?(
      webView,
      requestMediaCapturePermissionFor: origin,
      initiatedByFrame: frame,
      type: type,
      decisionHandler: decisionHandler
    )
    if forwarded == nil {
      decisionHandler(.prompt)
    }
  }

  override func responds(to aSelector: Selector!) -> Bool {
    return super.responds(to: aSelector) || (wrapped?.responds(to: aSelector) ?? false)
  }

  override func forwardingTarget(for aSelector: Selector!) -> Any? {
    if let target = wrapped, target.responds(to: aSelector) {
      return target
    }
    return super.forwardingTarget(for: aSelector)
  }
}
