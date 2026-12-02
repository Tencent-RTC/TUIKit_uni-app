# 腾讯云 · TUIKit H5 音视频 web-view 组件

`tuikit-web-view` 是腾讯云推出的 uni-app x 组件，用于在 App 内承载 TUIKit H5 页面（如 TUIRoomKit 在线课堂），让 H5 在 web-view 中正常使用摄像头和麦克风。

## 功能特性

- **媒体权限**：加载页面前申请一次摄像头、麦克风系统权限；Android、iOS 15+ 自动授予 `allowed-origins` 中页面的媒体请求，不再弹网页级授权。
- **引导开启权限**：组件在页面地址后追加 `tuikit_host=uniapp-x`，TUIKit H5 据此在未授权时提示并引导「前往系统设置」，组件收到 `{ action: 'openAppSettings' }` 后调用 `uni.openAppAuthorizeSetting()`。
- **关闭页面停止采集**：返回键、iOS 侧滑关闭页面时，组件让 web-view 加载 `about:blank`，摄像头和麦克风立即停止采集。
- **横屏全屏**：横屏时隐藏状态栏和导航栏，竖屏时恢复。
- **自动播放**：Android 关闭 `mediaPlaybackRequiresUserGesture`，无需点击即可播放远端声音。
- **权限声明内置**：插件自带 Android、iOS、HarmonyOS 的摄像头和麦克风权限声明，打包时自动合并。

## 环境要求

| 项目 | 要求 |
| --- | --- |
| HBuilderX | ≥ 5.25 |
| 项目类型 | uni-app x（不支持 uni-app 兼容模式） |
| Android | 7.0+（API 24），系统 WebView ≥ 80 |
| iOS | 14.3+ |
| HarmonyOS | HarmonyOS NEXT |

> 插件包含原生代码和权限声明，需要**制作自定义调试基座**或云打包后运行，标准基座不生效。

## 快速使用

1. 将插件导入项目的 `uni_modules` 目录。
2. 在页面中放一个 `<tuikit-web-view>`（easycom 自动引入，无需 import）：

   ```vue
   <template>
     <tuikit-web-view style="flex: 1" src="/hybrid/html/roomkit/index.html" :fullscreen-in-landscape="true"></tuikit-web-view>
   </template>
   ```

3. 在 `pages.json` 中为该页面设置 `"navigationStyle": "custom"`；需要横屏时设置 `"pageOrientation": "auto"`。
4. 制作自定义基座，运行到真机。

组件只作用于自己的 web-view，不修改全局配置。屏幕常亮会影响整个 App，组件不处理，需要时自行调用 `uni.setKeepScreenOn`。

## 组件属性

| 属性 | 类型 | 默认值 | 说明 |
| --- | --- | --- | --- |
| `src` | `string` | 必填 | H5 页面地址，支持 App 内本地页面和 https 地址 |
| `allowed-origins` | `string[]` | `['file://']` | 自动授予媒体权限的页面来源，格式 `scheme://host[:port]`。H5 部署在自有域名时加入该域名，如 `['https://edu.example.com']`。Android、iOS 15+ 生效 |
| `background-color` | `string` | 不设置 | Android WebView 底色，避免键盘弹起时闪白，建议与 H5 底色一致 |
| `fullscreen-in-landscape` | `boolean` | `false` | 横屏时隐藏状态栏和导航栏（Android / 鸿蒙；iOS 由系统处理） |

## 组件事件

| 事件 | 说明 |
| --- | --- |
| `message` | H5 发来的消息，同 web-view 的 `@message`。`openAppSettings` 已由组件处理，仍会转出 |
| `error` | 同 web-view 的 `@error` |

## UTS API

组件已封装以下 API。如需在自己的 `<web-view>` 上使用，可从 `@/uni_modules/tuikit-web-view` 引入：

| API | 说明 |
| --- | --- |
| `prepareWebView(elementId, options, callback)` | 申请摄像头、麦克风权限并设置 web-view，在设置 `src` 前调用；`callback(isGranted)` 返回授权结果 |
| `reapplyWebView(elementId, options)` | 在 web-view 的 `load` 事件中重新设置（Android 加载时可能替换 client） |
| `releaseWebView(elementId)` | 在页面 `onUnload` 中调用，加载 `about:blank` 以停止采集 |
| `setSystemBarsHidden(hidden)` | 隐藏或显示状态栏和导航栏（iOS 无操作） |

`options` 为 `{ allowedOrigins?: string[], backgroundColor?: string }`，含义同组件属性。

## 已知限制

- **HarmonyOS**：媒体授权由 ArkWeb 框架处理，`allowed-origins` 不生效；H5 部署在 https 域名时请自行验证能否开启摄像头和麦克风。
- **iOS 14.x**：没有接管网页媒体授权的接口，WKWebView 可能在每次启动后首次采集时再弹一次网页级授权。
- **iOS 自动播放**：插件不修改 WKWebView 的播放策略，远端声音可能需要用户点击一次后才能播放。
- **Android 7.x**：读取 WebView 原有 `WebChromeClient` 需要 API 26，Android 7.x 上不接管网页媒体授权。
- **屏幕分享**：移动端 WebView 不支持 `getDisplayMedia`。
- **后台**：App 切到后台后，系统可能暂停 WebView 的音视频采集。

## 示例工程

完整示例（uni-app x 承载 TUIRoomKit 在线课堂 H5）见 RTCube `uniappx-webview` 示例工程。

## 交流与反馈

使用中遇到问题，欢迎加入开发者 QQ 群交流反馈：605115878。

## 隐私、权限声明

1. 本插件需要申请的系统权限：摄像头、麦克风。
2. 本插件不采集任何数据，也不向任何服务器发送数据。摄像头和麦克风仅由 web-view 中加载的 H5 页面使用。
3. 本插件不包含广告。

## 许可协议

MIT 协议
