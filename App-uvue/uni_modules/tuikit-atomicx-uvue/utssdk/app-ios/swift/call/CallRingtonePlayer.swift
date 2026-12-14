import Foundation

#if canImport(TXLiteAVSDK_TRTC)
import TXLiteAVSDK_TRTC
#elseif canImport(TXLiteAVSDK_Professional)
import TXLiteAVSDK_Professional
#endif

/// 通话铃声播放器（iOS）
///
/// 问题背景：
///   主叫开麦后，TRTC 接管 AVAudioSession（playAndRecord + voiceChat 模式），
///   uni-app 的 InnerAudioContext 播放的音频会被系统抑制，导致"在播放但无声"。
///
/// 解决方案（对齐 TUICallKit 官方 CallingBellFeature.startPlayMusicByTRTCPlayer）：
///   通过 TRTC 单例 `TRTCCloud.sharedInstance()`（通话引擎内部持有的就是同一个实例）的音效混音器
///   TXAudioEffectManager.startPlayMusic 播放铃声，与麦克风采集共用同一个
///   TRTC 音频引擎 / AVAudioSession，彻底避免冲突。
@objc public final class CallRingtonePlayer: NSObject {

    @objc public static let shared = CallRingtonePlayer()

    /// 铃声占用的音乐 ID
    private let musicID: Int32 = 48

    private var isPlaying = false
    /// 当前正在播放的文件路径，用于去重，避免重复调用叠加播放导致断断续续
    private var currentPath: String = ""
    /// 播放代际，stop 或重新 play 后递增，用于忽略迟到的 onStart 失败回调
    private var playbackGeneration = 0

    private override init() {
        super.init()
    }

    /// 获取通话引擎使用的 TRTC 音效管理器
    private func audioEffectManager() -> TXAudioEffectManager {
        return TRTCCloud.sharedInstance().getAudioEffectManager()
    }

    /// 将可能是 file:// URL 的路径转换为 TRTC 需要的纯文件系统路径
    private func normalizePath(_ path: String) -> String {
        if path.hasPrefix("file://") {
            if let url = URL(string: path) {
                return url.path
            }
            // 兜底：直接去掉前缀
            return String(path.dropFirst("file://".count))
        }
        return path
    }

    /// 播放铃声
    /// - Parameters:
    ///   - path: 铃声文件路径（支持 file:// URL 或纯路径）
    ///   - fallbackPath: path 播放失败时改播的铃声路径，空串表示不回退（对齐原生 Ringtone.startTone）
    ///   - loop: 是否循环
    @objc public func play(_ path: String, fallbackPath: String, loop: Bool) {
        let realPath = normalizePath(path)
        guard !realPath.isEmpty else {
            NSLog("[CallRingtonePlayer] play skipped: empty path")
            return
        }
        // 去重：同一铃声正在播放时忽略重复调用，避免叠加导致断断续续
        if isPlaying && currentPath == realPath {
            NSLog("[CallRingtonePlayer] already playing same ringtone, skip")
            return
        }
        let manager = audioEffectManager()
        if isPlaying {
            manager.stopPlayMusic(musicID)
        }
        playbackGeneration += 1
        let generation = playbackGeneration
        let realFallbackPath = normalizePath(fallbackPath)
        let param = TXAudioMusicParam()
        param.id = musicID
        param.path = realPath
        param.isShortFile = true
        param.loopCount = loop ? Int(Int32.max) : 0
        param.publish = false
        isPlaying = true
        currentPath = realPath
        manager.setMusicPlayoutVolume(musicID, volume: 100)
        manager.startPlayMusic(param, onStart: { [weak self] code in
            NSLog("[CallRingtonePlayer] startPlayMusic onStart code=\(code) path=\(realPath)")
            guard code != 0 else { return }
            DispatchQueue.main.async {
                guard let self = self, self.playbackGeneration == generation else { return }
                self.isPlaying = false
                self.currentPath = ""
                if !realFallbackPath.isEmpty && realFallbackPath != realPath {
                    self.play(realFallbackPath, fallbackPath: "", loop: loop)
                }
            }
        }, onProgress: { _, _ in })
    }

    /// 停止铃声
    @objc public func stop() {
        playbackGeneration += 1
        guard isPlaying else { return }
        isPlaying = false
        currentPath = ""
        audioEffectManager().stopPlayMusic(musicID)
    }
}
