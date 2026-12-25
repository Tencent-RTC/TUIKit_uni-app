# tc-giftplayer-uvue

将两端原生礼物播放 SDK 包装成 uni-app x 统一原生组件，用于播放 SVGA 与透明 MP4（VAP）礼物动画。属于 TUIKit 基础能力层插件（HBuilderX 插件 ID 上限 20 字符，命名用 `tc-` 前缀而非 `tuikit-`），和 `tuikit-atomicx-uvue` 并列，供 `livekit-uvue` 等 UI 层插件消费。

| 平台 | 底层 SDK | 来源 |
|---|---|---|
| Android | `io.trtc.uikit.giftplayer.GiftPlayer` | 本仓库 `android/live/tcgiftplayer` |
| iOS | `TCGiftPlayerKit.TCGiftPlayer` | `utssdk/app-ios/Frameworks/TCGiftPlayerKit.xcframework`（从本仓库 `ios/live/TCGiftPlayerKit/Binaries/` 拷入），CocoaPods 只保留 `TUICore` |
| HarmonyOS | 占位实现 | 当前版本不支持，`startPlay` 直接回调 `@failed` |

## 对外 API

### 组件

```html
<tc-live-gift-player
  ref="player"
  @started="onStarted"
  @finished="onFinished"
  @failed="onFailed"
/>
```

实例方法（`ref.value.xxx(...)`）：

- `startPlay(url: string)` —— 开始播放。内部按 URL 扩展名识别 SVGA / MP4，由原生 SDK 自动走对应解码后端
- `stopPlay()` —— 停止当前播放；不会再派发 finished/failed
- `updateBottomInset(px: number)` —— 向上抬离底栏（对标 Android `GiftAnimationView.updatePreviewBottomInset`）

事件：

- `@started` —— 准备完成、后端接受播放请求（**非首帧**）
- `@finished` —— 播放结束
- `@failed` —— 播放失败，payload 为 `{ message: string }`

### 全局函数

```ts
import { configureLicense } from '@/uni_modules/tc-giftplayer-uvue'

configureLicense(licenseUrl, licenseKey)
```

- Android: 经 `TUICore` 调 `TUIEffectPlayerService/setLicense`，透传到 `TCMediaXBase.setLicense`。**Android 侧 MP4 走 `TCEffectPlayer`，同样必须配置 license，否则播放返回 `-10009`，客户端重试 30 秒后判失败、SVGA 不受影响**。`url` 或 `key` 为空视为未配置，只打印日志。
- iOS: 透传 `TCGiftPlayer.configureLicense`。**当前 iOS 侧未接 `TCEffectPlayerKit`，MP4 路径直接失败，该调用对 iOS 等价空操作；SVGA 仍可正常播放。**
- Harmony: 空操作

应用启动时调用一次即可（SDK 内部静态），与具体组件实例无关。两端 license 都是腾讯特效（TCMediaX）授权，与 TRTC 的 SDKAppID/UserSig 无关，不能复用 TRTC 的 license。

> 云打包时 `utssdk/app-android/AndroidManifest.xml` 里的 `TUIEffectPlayerProvider` 是 MP4 扩展点的注册入口；若宿主清单裁剪掉该 Provider，播放器初始化时会按幂等逻辑补注册。排查时先看日志里 `TCLiveGiftPlayer license result` 的 code，再确认 `TCLiveGiftPlayerView playback failed` 的具体错误码。

## iOS 集成要求

当前走 vendored xcframework，不再通过 CocoaPods 拉取 `TCGiftPlayerKit` / `TCEffectPlayerKit`：

- `utssdk/app-ios/Frameworks/TCGiftPlayerKit.xcframework`：从本仓库 `ios/live/TCGiftPlayerKit/Binaries/TCGiftPlayerKit.xcframework` 拷入，HBuilderX 云打包在 `config.json.frameworks` 中声明后自动链接
- `config.json.dependencies-pods` 仅保留 `TUICore`（CocoaPods trunk，`TCGiftPlayerKit.xcframework` 的硬依赖）

### 当前能力范围（iOS）

- **SVGA 礼物可播放**：由 `TCGiftPlayerKit` 内置的 `SVGAPlayerView` 后端完成，不依赖任何外部播放器 SDK
- **MP4（VAP）礼物在 iOS 端一律失败**：`TCGiftMP4Backend` 启动时先用 `TUICore.getService("TUIEffectPlayerService")` 查扩展点，未接 `TCEffectPlayerKit` 时查不到，构造直接返回 `nil`，上层通过 `@failed` 回调抛出：
  `MP4 playback backend is unavailable. Check TCEffectPlayerKit integration and service registration.`
- 对应地：`configureLicense` 在 iOS 端是空操作（没有 `TCEffectPlayerKit` 去接收 license）。Android 的 MP4 + license 行为不受此影响

### 需要补 iOS MP4 时

重新引入 `TCEffectPlayerKit/Default` 及其依赖链（`TCMediaX`、`TCEffectPlayer`、`YTCommonXMagic`）即可，`TCGiftPlayerKit` 的运行时服务发现机制会自动切回 MP4 后端。引入路径两选一：

- 通过可用的 HTTPS podspec 把这 4 个 Pod 加回 `dependencies-pods`（需要托管在可达地址，GitHub `Tencent-RTC/TCEffectPlayerKit/releases/latest/download/...podspec` 当前返回 404）
- 把 `TCEffectPlayerKit` 也 vendor 成 xcframework 放入 `Frameworks/`，并在 App 启动期手工把 `TUIEffectPlayerService` / `TCEffectAnimView` 注册到 `TUICore`

补回 MP4 后，App 目标 `Other Linker Flags` 仍需要包含 `$(inherited) -ObjC`（Debug 和 Release 均需），否则 `TCEffectPlayerKit` 的 TUICore `+load` 注册无法完成。

## Android 集成要求

依赖 `io.trtc.uikit:tcgiftplayer`，由本仓库 `android/live/tcgiftplayer` 模块发布。开发期可通过本地 maven / flat 仓库引入；发版需走内源 maven 坐标。

`tcgiftplayer` 不自带 MP4 播放器，它通过 TUICore 扩展点取 `TCEffectAnimView`，因此本插件内联了 `tceffectplayerkit` 的 Provider / Extension / Service（`utssdk/app-android/kotlin/TUIEffectPlayer*.kt`），并在 `config.json` 声明 `TCEffectPlayer` + `TCMediaX` 依赖。MP4 起播要求：

1. Provider 在清单中生效（本插件 `AndroidManifest.xml` 已声明，播放器初始化时另有幂等补注册兜底）；
2. `configureLicense` 传入有效的 TCMediaX license，否则 `-10009`。

## 设计约束

- 单实例单通道：一个组件 = 一个 `GiftPlayer` = 一个活跃请求。队列、插播、重试等编排由上层（`livekit-uvue/components/Common/Gift/GiftPlayer`）负责。
- 主线程 API：所有方法在主线程调用，事件在主线程回调。
- iOS 必须在 view 加入 window 之后再 `startPlay`；组件内部已做"挂窗前缓存播放请求、挂窗后自动起播"的兜底。
