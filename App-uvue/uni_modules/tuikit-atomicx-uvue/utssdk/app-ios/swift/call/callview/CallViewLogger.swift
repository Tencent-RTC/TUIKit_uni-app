import DCloudUTSFoundation
import Foundation

/// callview 包内自带的日志工具（对齐 Android `CallViewLogger`）。
///
/// 仅写 console（HBuilderX 控制台），保证渲染层日志可本地排查；不影响 UI 行为。
final class CallViewLogger {

    private static let tag = "CallView"

    private let fileName: String

    private init(_ fileName: String) {
        self.fileName = fileName
    }

    static func getLogger(_ file: String) -> CallViewLogger {
        return CallViewLogger(file)
    }

    func info(_ message: String) {
        console.log(Self.tag, "[\(fileName)] \(message)")
    }

    func warn(_ message: String) {
        console.warn(Self.tag, "[\(fileName)] \(message)")
    }

    func error(_ message: String) {
        console.error(Self.tag, "[\(fileName)] \(message)")
    }
}
