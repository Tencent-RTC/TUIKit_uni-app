//
//  LogUpload.swift
//  Created by reneechai on 2025/9/17.
//
import UIKit
import Foundation
import DCloudUTSFoundation

public class FileModel {
    var fileName: String
    var filePath: String
    
    init(fileName: String, filePath: String) {
        self.fileName = fileName
        self.filePath = filePath
    }
}

public class LogUpload {
    public static let shared = LogUpload()
    private var fileModelArray: [FileModel] = []
    
    public func shareLog(_ row: Int, viewController: UIViewController?) {
        guard row >= 0, row < self.fileModelArray.count else {
            console.log("LogUpload, shareLog invalid row:", row, "count:", self.fileModelArray.count)
            return
        }
        let shareObj = URL(fileURLWithPath: self.fileModelArray[row].filePath)
        console.log("LogUpload, shareObj:", shareObj)

        guard let presenter = topPresentedController(from: viewController) ?? getCurrentWindowViewController() else {
            console.log("LogUpload, shareLog no presenter view controller")
            return
        }
        let activityView = UIActivityViewController(activityItems: [shareObj], applicationActivities: nil)
        if let popover = activityView.popoverPresentationController {
            popover.sourceView = presenter.view
            popover.sourceRect = CGRect(x: presenter.view.bounds.midX, y: presenter.view.bounds.midY, width: 0, height: 0)
            popover.permittedArrowDirections = []
        }
        presenter.present(activityView, animated: true)
    }

    private func topPresentedController(from viewController: UIViewController?) -> UIViewController? {
        var current = viewController
        while let presented = current?.presentedViewController, !presented.isBeingDismissed {
            current = presented
        }
        return current
    }
    
    public func fetchLogfileList() -> [FileModel] {
        var fileArray: [FileModel] = []
        guard let documentsPath = NSSearchPathForDirectoriesInDomains(.documentDirectory, .userDomainMask, true).first
        else { return []}
        
        let logPath = (documentsPath as NSString).appendingPathComponent("log")
        guard let libraryPath = NSSearchPathForDirectoriesInDomains(.libraryDirectory, .userDomainMask, true).first
        else { return []}
        
        let cachePath = (libraryPath as NSString).appendingPathComponent("Caches/com_tencent_imsdk_log")
        let liteAVSDKClogFiles = getFilesFromDirectory(atPath: logPath, withExtension: ".clog")
        fileArray += liteAVSDKClogFiles
        let liteAVSDKXlogFiles = getFilesFromDirectory(atPath: logPath, withExtension: ".xlog")
        fileArray += liteAVSDKXlogFiles
        let imXlogFiles = getFilesFromDirectory(atPath: cachePath, withExtension: ".xlog")
        fileArray += imXlogFiles
        
        fileModelArray = fileArray
        console.log("LogUpload, fileModelArray count:", fileModelArray.count)
        // 打印详细日志
//        printLogFile()
        return fileModelArray
    }
    
    private func printLogFile(){
        if fileModelArray.isEmpty {
           print("LogUpload: fileModelArray 为空，未找到任何日志文件")
        } else {
           print("LogUpload: fileModelArray 共 \(fileModelArray.count) 个日志文件：")
            fileModelArray.enumerated().forEach { index, file in
               print("LogUpload: ：\(file.fileName)")
           }
        }
    }
    
    /// 解析日志文件夹
    private func getFilesFromDirectory(atPath path: String, withExtension fileExtension: String) -> [FileModel] {
        let fileManager = FileManager.default
        var files: [FileModel] = []

        do {
            let contents = try fileManager.contentsOfDirectory(atPath: path)
            for fileName in contents {
               if fileName.hasSuffix(fileExtension) {
                   let filePath = (path as NSString).appendingPathComponent(fileName)
                   let file = FileModel(fileName: fileName, filePath: filePath)
                   files.append(file)
               }
            }
        } catch {
           print("Error: \(error.localizedDescription)")
        }

        return files
    }
    
    /// 获取 iOS 分享面板
    private func getCurrentWindowViewController() -> UIViewController? {
        var keyWindow: UIWindow?
        if #available(iOS 13.0, *) {
            keyWindow = UIApplication.shared.connectedScenes
                .compactMap { $0 as? UIWindowScene }
                .flatMap { $0.windows }
                .first(where: { $0.isKeyWindow })
        }
        if keyWindow == nil {
            keyWindow = UIApplication.shared.windows.first(where: { $0.isKeyWindow })
        }
        guard let rootController = keyWindow?.rootViewController else {
            return nil
        }
        func findCurrentController(from vc: UIViewController?) -> UIViewController? {
            if let nav = vc as? UINavigationController {
                return findCurrentController(from: nav.topViewController)
            } else if let tabBar = vc as? UITabBarController {
                return findCurrentController(from: tabBar.selectedViewController)
            } else if let presented = vc?.presentedViewController {
                return findCurrentController(from: presented)
            }
            return vc
        }
        let viewController = findCurrentController(from: rootController)
        return viewController
    }
}
