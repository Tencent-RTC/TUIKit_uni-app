import UIKit
import CoreImage

/// 通话背景高斯模糊（对齐 Android `CallBackgroundBlur`）。
///
/// 将头像图片 / 本地文件缩放为 `targetSize` 像素的方图后做高斯模糊，再以 overlay 混合叠加半透明深色遮罩作为通话背景；
/// 资源缺失时不绘制任何内容（对齐 Android 空 ImageView 上的 `setColorFilter` 无可见效果），由下层渐变底兜底。
enum CallBackgroundBlur {

    private static let targetSize: CGFloat = 96
    private static let maxBlurRadius = 16
    private static let radiusDivisor = 4

    private static let maskColor = UIColor(
        red: 0x22 / 255.0, green: 0x26 / 255.0, blue: 0x2E / 255.0, alpha: 0x80 / 255.0)
    private static let context = CIContext(options: nil)

    static func loadBackgroundWithBlur(_ imageView: UIImageView, image: UIImage?, blurRadius: CGFloat = 16) {
        guard let image = image else {
            clear(imageView)
            return
        }
        applyBlur(imageView, image: image, blurRadius: blurRadius)
    }

    static func loadBackgroundWithBlur(_ imageView: UIImageView, avatarPath: String, blurRadius: CGFloat = 16) {
        guard let image = CallImageLoader.loadLocalFile(avatarPath) else {
            clear(imageView)
            return
        }
        applyBlur(imageView, image: image, blurRadius: blurRadius)
    }

    private static func clear(_ imageView: UIImageView) {
        imageView.image = nil
        imageView.backgroundColor = .clear
    }

    private static func applyBlur(_ imageView: UIImageView, image: UIImage, blurRadius: CGFloat) {
        let blurred = blur(image, radius: blurRadius) ?? image
        imageView.image = overlayMask(on: blurred)
        imageView.backgroundColor = .clear
    }

    private static func blur(_ image: UIImage, radius: CGFloat) -> UIImage? {
        let scaled = resize(image, to: CGSize(width: targetSize, height: targetSize))
        guard let ciImage = CIImage(image: scaled),
              let filter = CIFilter(name: "CIGaussianBlur") else {
            return scaled
        }
        filter.setValue(ciImage.clampedToExtent(), forKey: kCIInputImageKey)
        filter.setValue(sigma(for: radius), forKey: kCIInputRadiusKey)
        guard let output = filter.outputImage,
              let cgImage = context.createCGImage(output, from: ciImage.extent) else {
            return scaled
        }
        return UIImage(cgImage: cgImage)
    }

    private static func sigma(for radius: CGFloat) -> CGFloat {
        let effective = max(1, min(Int(radius), maxBlurRadius) / radiusDivisor)
        let window = CGFloat(effective * 2 + 1)
        return ((window * window - 1) / 12).squareRoot()
    }

    private static func pixelFormat() -> UIGraphicsImageRendererFormat {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return format
    }

    private static func resize(_ image: UIImage, to size: CGSize) -> UIImage {
        let renderer = UIGraphicsImageRenderer(size: size, format: pixelFormat())
        return renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
    }

    private static func overlayMask(on image: UIImage) -> UIImage {
        let renderer = UIGraphicsImageRenderer(size: image.size, format: pixelFormat())
        return renderer.image { ctx in
            let rect = CGRect(origin: .zero, size: image.size)
            image.draw(in: rect)
            ctx.cgContext.setBlendMode(.overlay)
            ctx.cgContext.setFillColor(maskColor.cgColor)
            ctx.cgContext.fill(rect)
        }
    }
}
