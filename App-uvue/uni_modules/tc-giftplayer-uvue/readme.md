# tc-giftplayer-uvue

将两端原生礼物播放 SDK 包装成 uni-app x 统一原生组件，用于播放 SVGA 与透明 MP4（VAP）礼物动画。属于 TUIKit 基础能力层插件（HBuilderX 插件 ID 上限 20 字符，命名用 `tc-` 前缀而非 `tuikit-`），和 `tuikit-atomicx-uvue` 并列，供 `livekit-uvue` 等 UI 层插件消费。

| 平台 | 底层 SDK | 来源 |
|---|---|---|
| Android | `io.trtc.uikit.giftplayer.GiftPlayer` | 本仓库 `android/live/tcgiftplayer` |
| iOS | `TCGiftPlayerKit.TCGiftPlayer` | `utssdk/app-ios/Frameworks/` 下 vendor `TCGiftPlayerKit.xcframework`（从本仓库 `ios/live/TCGiftPlayerKit/Binaries/` 拷入）与 `libtcpag.xcframework` / `YTCommonXMagic.xcframework`（动态库）；`utssdk/app-ios/Libs/` 下 vendor `TCEffectPlayerKit` / `TCEffectPlayer` / `TCMediaX`（纯静态 `.a`，MP4 后端）；CocoaPods 依赖 `TUICore` |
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
- iOS: 先调用 `TCEffectPlayerKitRegisterServices()` 完成 TUICore 注册，再透传 `TCGiftPlayer.configureLicense`（最终落到 `TCMediaXBase.setLicenceURL:key:`）。**必须传入有效的 TCMediaX license，否则 MP4 播放返回 `-10009`，客户端在 30 秒窗口内每秒重试后判失败；SVGA 不受影响。**
- Harmony: 空操作

应用启动时调用一次即可（SDK 内部静态），与具体组件实例无关。两端 license 都是腾讯特效（TCMediaX）授权，与 TRTC 的 SDKAppID/UserSig 无关，不能复用 TRTC 的 license。

> 云打包时 `utssdk/app-android/AndroidManifest.xml` 里的 `TUIEffectPlayerProvider` 是 MP4 扩展点的注册入口；若宿主清单裁剪掉该 Provider，播放器初始化时会按幂等逻辑补注册。排查时先看日志里 `TCLiveGiftPlayer license result` 的 code，再确认 `TCLiveGiftPlayerView playback failed` 的具体错误码。

## iOS 集成要求

走 vendored 二进制，不再通过 CocoaPods 拉取 `TCGiftPlayerKit` / `TCEffectPlayerKit`。按二进制形态分两个目录存放，**不能混放**：HBuilderX 云打包对 `Frameworks/` 目录下纯静态归档形态的 xcframework 存在已知缺陷——链接阶段不会把它们加入链接输入，导致符号 `Undefined`；只有真正的动态库（dylib）放在 `Frameworks/` 才会被正确链接，纯静态库必须按 `.a + 头文件` 规范放 `Libs/`（详见 [uts for iOS 文档](https://doc.dcloud.net.cn/uni-app-x/plugin/uts-for-ios.html) 3.4.2 节）。

动态库（`utssdk/app-ios/Frameworks/`，**由云打包自动添加到插件工程，不在 `config.json` 声明**）：

- `TCGiftPlayerKit.xcframework`：从本仓库 `ios/live/TCGiftPlayerKit/Binaries/TCGiftPlayerKit.xcframework` 拷入
- `libtcpag.xcframework` / `YTCommonXMagic.xcframework`：腾讯官方手动集成方式下载后放入（版本 3.3.256 / 1.3.1），隐私合规 bundle 放在 `utssdk/app-ios/Resources/`

纯静态库（`utssdk/app-ios/Libs/`，每个库单独建文件夹，`.a` + 平铺头文件，**不在 `config.json` 声明，OC 库使用时也无需 `import`**）：

- `Libs/TCEffectPlayerKit/libTCEffectPlayerKit.a`：由 `ios/TCEffectPlayerKit` 的 `TUIEffectPlayerExtension` / `TUIEffectPlayerService` 源码编译打包，提供 MP4（VAP）播放后端；主头文件 `TCEffectPlayerKit.h` 由原 umbrella header 改名而来
- `Libs/TCEffectPlayer/libTCEffectPlayer.a`、`Libs/TCMediaX/libTCMediaX.a`：腾讯官方手动集成方式下载后放入；原头文件里框架风格的 `#import <TCEffectPlayer/xxx.h>` / `#import <TCMediaX/xxx.h>` 已改写为同目录相对 `#import "xxx.h"`，适配 `Libs/` 平铺目录要求

以上二进制均已**剔除模拟器 slice**（`ios-arm64_x86_64-simulator` 目录及 `Info.plist` 中对应条目），仅保留真机 slice 以压缩云打包体积；本地用模拟器调试需另行补回。

`config.json` 中：`dependencies-pods` 仅保留 `TUICore`（trunk）；`frameworks` **只声明系统库**——三个 podspec 明确要求的 `Security`、`AVFoundation`、`libz`、`libresolv`、`libstdc++`、`libc++`。按[制作 UTS 插件文档](https://doc.dcloud.net.cn/uni-app-x/native/use/iosuts.html)，`frameworks` 字段语义是"插件依赖的系统库，在主工程中搜索并添加该列表中的系统依赖库"，而 `Frameworks/` 目录是"插件依赖的三方库(framework/xcframework)，将目录下的依赖库添加到插件工程中"；[uts for iOS 文档](https://doc.dcloud.net.cn/uni-app-x/plugin/uts-for-ios.html) 3.4.1 也写明"云端打包时会将此目录中所有的依赖库添加到工程中"。因此**不要把本地 `.xcframework` 名称写进 `frameworks` 字段**，否则会被当作系统库重复生成链接引用，导致 `unimoduleTcGiftplayerUvue` 的 `Ld` 阶段失败（本地 buildFramework 流程还表现为 CocoaPods `no parent for object libtcpag.xcframework` 一致性错误）。

### TUICore 注册与 license

`TCGiftPlayerKit` 二进制不依赖 `TCEffectPlayerKit`，MP4 后端靠 `TUICore.getService("TUIEffectPlayerService")` + `getExtensionList("TCEffectAnimView")` 运行时发现。`TCEffectPlayerKit` 原本靠 OC `+load` 自动注册，需要 App 目标 `Other Linker Flags` 含 `-ObjC`；UTS 插件 `config.json` 不暴露该配置项，因此改由 `TCLiveGiftPlayerView.swift` 在视图初始化和 `tcLiveGiftConfigureLicense` 中显式调用 `TCEffectPlayerKitRegisterServices()`（内部 `dispatch_once`，重复调用安全，同时产生链接期符号引用避免静态库对象被裁掉）。该函数由 `Libs/TCEffectPlayerKit`（纯 OC 静态库）提供，Swift 侧无需 `import` 即可直接调用。

App 启动时调用一次 `configureLicense(licenseUrl, licenseKey)`：两端 license 都是腾讯特效（TCMediaX）授权，与 TRTC 的 SDKAppID/UserSig 无关。

### 当前能力范围（iOS）

- SVGA 由 `TCGiftPlayerKit` 内置的 `SVGAPlayerView` 后端完成，不需要 license
- MP4（VAP）走 `TCGiftMP4Backend` → `TUIEffectPlayerService` → `TCEffectAnimView`；素材须为 VAP 格式透明 MP4（右侧 alpha、`AspectFill`），URL 扩展名按 `.mp4` 分流

## Android 集成要求

依赖 `io.trtc.uikit:tcgiftplayer`，由本仓库 `android/live/tcgiftplayer` 模块发布。开发期可通过本地 maven / flat 仓库引入；发版需走内源 maven 坐标。

`tcgiftplayer` 不自带 MP4 播放器，它通过 TUICore 扩展点取 `TCEffectAnimView`，因此本插件内联了 `tceffectplayerkit` 的 Provider / Extension / Service（`utssdk/app-android/kotlin/TUIEffectPlayer*.kt`），并在 `config.json` 声明 `TCEffectPlayer` + `TCMediaX` 依赖。MP4 起播要求：

1. Provider 在清单中生效（本插件 `AndroidManifest.xml` 已声明，播放器初始化时另有幂等补注册兜底）；
2. `configureLicense` 传入有效的 TCMediaX license，否则 `-10009`。

## 设计约束

- 单实例单通道：一个组件 = 一个 `GiftPlayer` = 一个活跃请求。队列、插播、重试等编排由上层（`livekit-uvue/components/Common/Gift/GiftPlayer`）负责。
- 主线程 API：所有方法在主线程调用，事件在主线程回调。
- iOS 必须在 view 加入 window 之后再 `startPlay`；组件内部已做"挂窗前缓存播放请求、挂窗后自动起播"的兜底。
