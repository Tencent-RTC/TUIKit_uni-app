import UIKit
import ImageIO

/// callview 包内自带的图片加载器（对齐 Android `CallImageLoader`，基于 Glide 的三种能力）。
///
/// - `load`      ：加载 url 到 `UIImageView`，失败回退占位图；
/// - `cancel`    ：取消某 `UIImageView` 上未完成的请求；
/// - `loadToFile`：仅下载到磁盘并回调本地文件绝对路径（供背景高斯模糊使用）；
/// - `loadLocalFile`：读取本地绝对路径图片（支持 gif 动图），对齐 Android `loadLocalFileToImageView`。
enum CallImageLoader {

    private static let cache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 64
        return cache
    }()

    private static var tasks: [ObjectIdentifier: URLSessionDataTask] = [:]
    private static var fileTasks: [String: URLSessionDownloadTask] = [:]
    private static let session = URLSession(configuration: .default)

    static func load(into imageView: UIImageView?, urlString: String?, placeholder: UIImage?) {
        guard let imageView = imageView else { return }
        guard let urlString = urlString, !urlString.isEmpty, let url = URL(string: urlString) else {
            if let placeholder = placeholder { imageView.image = placeholder }
            return
        }

        let key = urlString as NSString
        if let cached = cache.object(forKey: key) {
            imageView.image = cached
            return
        }
        if let placeholder = placeholder { imageView.image = placeholder }

        cancel(imageView)
        let identifier = ObjectIdentifier(imageView)
        let task = session.dataTask(with: url) { data, _, _ in
            guard let data = data, let image = UIImage(data: data) else { return }
            cache.setObject(image, forKey: key)
            DispatchQueue.main.async {
                guard tasks[identifier] != nil else { return }
                tasks.removeValue(forKey: identifier)
                imageView.image = image
            }
        }
        tasks[identifier] = task
        task.resume()
    }

    static func cancel(_ imageView: UIImageView?) {
        guard let imageView = imageView else { return }
        let identifier = ObjectIdentifier(imageView)
        tasks[identifier]?.cancel()
        tasks.removeValue(forKey: identifier)
    }

    static func loadToFile(_ urlString: String?, onReady: @escaping (String) -> Void) {
        guard let urlString = urlString, !urlString.isEmpty, let url = URL(string: urlString) else { return }

        let fileName = String(abs(urlString.hashValue))
        let destination = NSTemporaryDirectory() + "call_bg_" + fileName
        if FileManager.default.fileExists(atPath: destination) {
            onReady(destination)
            return
        }

        let task = session.downloadTask(with: url) { tempURL, _, _ in
            guard let tempURL = tempURL else { return }
            let destURL = URL(fileURLWithPath: destination)
            try? FileManager.default.removeItem(at: destURL)
            do {
                try FileManager.default.moveItem(at: tempURL, to: destURL)
            } catch {
                return
            }
            DispatchQueue.main.async {
                fileTasks.removeValue(forKey: urlString)
                onReady(destination)
            }
        }
        fileTasks[urlString] = task
        task.resume()
    }

    /// 读取本地绝对路径图片（对齐 Android：仅接受绝对路径，支持 gif 动图）。
    static func loadLocalFile(_ path: String) -> UIImage? {
        let realPath = normalizePath(path)
        guard realPath.hasPrefix("/"), FileManager.default.fileExists(atPath: realPath) else {
            return nil
        }
        if realPath.lowercased().hasSuffix(".gif"), let animated = animatedImage(path: realPath) {
            return animated
        }
        return UIImage(contentsOfFile: realPath)
    }

    private static func normalizePath(_ path: String) -> String {
        if path.hasPrefix("file://"), let url = URL(string: path) {
            return url.path
        }
        return path
    }

    private static func animatedImage(path: String) -> UIImage? {
        guard let data = FileManager.default.contents(atPath: path),
              let source = CGImageSourceCreateWithData(data as CFData, nil) else {
            return nil
        }
        let count = CGImageSourceGetCount(source)
        if count <= 1 {
            return UIImage(contentsOfFile: path)
        }
        var frames: [UIImage] = []
        var totalDuration: Double = 0
        for index in 0..<count {
            guard let cgImage = CGImageSourceCreateImageAtIndex(source, index, nil) else { continue }
            frames.append(UIImage(cgImage: cgImage))
            totalDuration += frameDuration(source: source, index: index)
        }
        if frames.isEmpty { return nil }
        if totalDuration <= 0 { totalDuration = Double(frames.count) * 0.1 }
        return UIImage.animatedImage(with: frames, duration: totalDuration)
    }

    private static func frameDuration(source: CGImageSource, index: Int) -> Double {
        guard let properties = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [String: Any],
              let gifInfo = properties[kCGImagePropertyGIFDictionary as String] as? [String: Any] else {
            return 0.1
        }
        if let unclamped = gifInfo[kCGImagePropertyGIFUnclampedDelayTime as String] as? Double, unclamped > 0 {
            return unclamped
        }
        if let delay = gifInfo[kCGImagePropertyGIFDelayTime as String] as? Double, delay > 0 {
            return delay
        }
        return 0.1
    }
}
