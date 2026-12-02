# RTCube WebView 套壳示例（uni-app x）

本示例用 uni-app x 的 `web-view` 组件加载**打包进 App 本地**的 H5 页面。App 启动后进入产品入口页，目前只有 TUIRoomKit 教育（在线课堂），一套代码同时支持 Android、iOS、HarmonyOS NEXT。

- 课堂业务全部在 H5 中实现，壳只负责：申请摄像头/麦克风权限、全屏承载 web-view、打开系统设置，这些都由 `<tuikit-web-view>` 组件完成。
- 壳与 H5 之间只有一条消息：H5 请求打开系统设置（见下文「权限提示」），定制业务只需修改 `h5/roomkit/` 下的 Web 工程。
- H5 从 App 包内加载，不依赖任何 http 服务。

## 目录结构

```
uniappx-webview/
├── h5/                        # 各产品的 Web 工程，每个子目录一个产品
│   └── roomkit/               # RoomKit 教育 Web 工程源码（Vite + Vue3），客户在这里改业务
│       └── src/config/basic-info-config.js   # SDKAPPID / SDKSECRETKEY 配置
├── hybrid/html/<产品>/        # h5 的打包产物，App 从这里加载（由 npm run build:h5 生成，不纳入版本管理）
├── pages/index/               # 入口页：产品卡片（样式同 atomic_uikit hbuilder_uniappX 首页），卡片配置在 home-config.uts
├── pages/roomkit/roomkit.uvue # RoomKit 页面：只放一个 <tuikit-web-view>
├── uni_modules/tuikit-web-view/  # 插件：<tuikit-web-view> 组件 + UTS（媒体权限申请与 WebView 授权、停止采集、横屏系统栏，三端权限声明均在插件内）
├── manifest.json / pages.json
└── package.json               # npm run build:h5
```

## 环境要求

| 项目 | 要求 |
| --- | --- |
| HBuilderX | ≥ 5.25（需要 `uni.requestSystemPermission`） |
| Node.js | ≥ 18（仅修改 H5 时需要） |
| Android | 7.0+（API 24），系统 WebView ≥ 80 |
| iOS | 14.3+（WKWebView 支持 getUserMedia） |
| HarmonyOS | HarmonyOS NEXT |

## 快速开始

### 1. 配置 SDKAppID 和密钥

编辑 `h5/roomkit/src/config/basic-info-config.js`：

```js
export const SDKAPPID = 0;        // 替换为你的 SDKAppID
export const SDKSECRETKEY = '';   // 替换为你的 SDKSecretKey
```

> ⚠️ 该方式在前端计算 UserSig，仅适用于本地调试。正式上线前请改为由业务服务端签发 UserSig，切勿把 SDKSecretKey 打包进客户端。

### 2. 打包 H5（必需）

```bash
npm --prefix h5/roomkit install   # 首次执行
npm run build:h5
```

产物会输出到 `hybrid/html/roomkit/`（每次构建会清空该目录）。仓库中不包含该目录，首次运行 App 前必须执行此步骤；修改配置或 H5 代码后也需要重新执行。

### 3. 运行 App

1. 用 HBuilderX 打开 `uniappx-webview` 目录。
2. 在 `manifest.json` 中填写 `appid`、包名、应用图标等。
3. 本示例包含原生配置（UTS 插件及其中的权限声明），**需要制作自定义调试基座**（或云打包）后再运行到真机，标准基座不会带上这些配置。
4. 运行 → 运行到手机或模拟器 → 选择自定义基座。

启动后进入产品入口页，点击 RoomKit 后申请摄像头和麦克风权限，然后进入 RoomKit EDU 登录页，输入 UserID 即可开课或加入课堂。

## 修改 H5 业务

`h5/roomkit/` 是完整的 Web 工程，在本目录内独立维护：

```bash
cd h5/roomkit
npm install
npm run dev      # 浏览器中调试
npm run build    # 输出到 ../../hybrid/html/roomkit
```

改完后执行 `npm run build:h5`，再在 HBuilderX 中重新运行 App 即可。

`h5/roomkit/vite.config.ts` 中的构建配置是为 `file://` 加载专门调整的，请勿删除：

- `base: './'`：使用相对路径引用资源；
- 单文件 IIFE 输出 + 普通 `<script defer>`：避免 `file://` 下 ES Module 的跨域限制；
- 路由使用 hash 模式。

## 壳的行为说明

| 能力 | 说明 |
| --- | --- |
| 权限 | 三端一致：加载页面前由 `<tuikit-web-view>` 申请一次摄像头、麦克风（iOS 文案见插件内 `utssdk/app-ios/Info.plist`）。之后采集不再弹系统授权：已授权则直接使用（Android 和 iOS 15+ 由插件授予 `allowedOrigins` 中页面的媒体请求，不弹网页级授权），未授权则在开启设备时由 RoomKit 按当前语言提示并引导前往系统设置。 |
| 权限提示 | `<tuikit-web-view>` 打开页面时在地址后追加 `tuikit_host=uniapp-x`，RoomKit 读到该参数后按 App 处理设备异常，H5 无需额外代码：未授权时提示「无法使用麦克风 · 需要在系统设置中允许本 App 访问麦克风」，按钮为「前往系统设置 / 暂不开启」，不会出现「刷新页面 / 无痕模式 / 其他浏览器」等浏览器提示。点击「前往系统设置」时 RoomKit 向组件发送 `{ action: 'openAppSettings' }`，组件调用 `uni.openAppAuthorizeSetting()`。在系统设置中开启后返回，再次点击麦克风或摄像头即可使用。 |
| 页面 | 隐藏导航栏，随设备横竖屏自动旋转。竖屏适配安全区；横屏隐藏状态栏和底部导航栏全屏显示（从屏幕边缘滑动可临时唤出），回到竖屏后恢复（组件属性 `fullscreen-in-landscape`；Android / 鸿蒙由插件处理，iOS 由系统处理）。 |
| 自动播放 | Android 由插件关闭 `mediaPlaybackRequiresUserGesture`，进入课堂后直接听到远端声音。iOS 不修改 WKWebView 的播放策略，远端音频被拦截时 RoomKit 弹出「点击继续」，点一次即恢复全部远端声音。 |
| 关闭页面 | 返回键、iOS 侧滑关闭 RoomKit 页面时，H5 收不到离开通知，web-view 也可能晚于页面销毁。组件在页面 `onUnload` 时让 web-view 加载 `about:blank`，浏览器卸载文档时停止摄像头和麦克风采集。 |
| 屏幕常亮 | 壳页面加载后调用 `uni.setKeepScreenOn({ keepScreenOn: true })`，App 在前台期间屏幕不会自动熄灭。 |
| 返回键 | Android / 鸿蒙：关闭 RoomKit 页面回到入口页（H5 的大厅和课堂是同一个路由，没有可后退的页面）；在入口页按返回键由 `App.uvue` 处理“再按一次退出”。 |

## 已知限制

- **不支持后台保活**：App 切到后台后，系统可能暂停 WebView 的音视频采集。
- **iOS 进入课堂需点击一次**：受 WKWebView 自动播放策略限制，远端声音需用户点击 RoomKit 的「点击继续」后播放。
- **HarmonyOS 媒体授权由框架处理**：插件在鸿蒙上不接管 ArkWeb 的媒体授权，`allowedOrigins` 不生效；H5 部署在 https 域名时请自行验证能否开启摄像头和麦克风。
- **离开课堂无二次确认**：在课堂中按返回键会直接关闭 RoomKit 页面。
- **关闭页面不保证正常退房**：关闭 RoomKit 页面时只保证停止采集，离开房间的请求不一定发得出去，其他成员可能要等服务端心跳超时后才看到你离开。
- **屏幕分享**：移动端 WebView 不支持 `getDisplayMedia`，入口保持 Web 版原样，点击后无法共享。
- **暗色主题**：H5 固定使用暗色主题（`h5/roomkit/src/main.ts` 中 `setUIConfig({ theme: 'dark' })`），以下位置的背景色已同步为 `#1c1c1c`，换主题时请一起修改：壳页面 `pages/roomkit/roomkit.uvue`、页面容器和虚拟按键区域 `pages.json`（`backgroundColorContent`、`androidThreeButtonNavigationBackgroundColor`）、H5 页面底色 `h5/roomkit/src/styles/base.scss`、Android WebView 底色（`pages/roomkit/roomkit.uvue` 中 `<tuikit-web-view>` 的 `background-color`）。
- **iOS 14.x 权限弹窗**：iOS 15 以下没有接管网页媒体授权的接口，系统授权之外，WKWebView 可能在每次启动后首次采集时再弹一次网页级授权。
- **iOS 修改权限后 App 会重启**：在系统设置中关闭已授予的摄像头/麦克风权限时，iOS 会结束 App，返回后从启动页重新进入。
- **Android 7.x**：读取 WebView 原有 `WebChromeClient` 的接口要求 API 26，Android 7.x 上插件不会接管 WebView 的媒体授权，如遇无法开启摄像头请升级系统或将 `minSdkVersion` 调整为 26。
- **远程静态资源**：H5 本身从本地加载，但头像、表情等部分素材仍来自 `web.sdk.qcloud.com`，需要设备联网。

## 常见问题

**白屏**

- 确认已执行 `npm run build:h5` 且 `hybrid/html/roomkit/index.html` 存在；修改 H5 后需重新打包。
- Android 系统 WebView 版本过低（< 80）时无法运行，请在应用商店升级 “Android System WebView”。
- 可在 `h5/roomkit/src/main.ts` 中引入 vConsole 查看页面日志。

**摄像头 / 麦克风无法打开**

- 到系统设置中检查 App 的摄像头、麦克风权限。
- 确认运行的是自定义基座，而不是标准基座。

## 集成到已有 uni-app x 项目

1. 从 [DCloud 插件市场](https://ext.dcloud.net.cn/plugin?name=tuikit-web-view) 导入 `tuikit-web-view` 插件到你的项目（插件页单击「下载插件并导入HBuilderX」）。插件自带三端摄像头、麦克风权限声明，打包时自动合并，无需修改项目的 `Info.plist` 或 `AndroidManifest.xml`。插件更新时，在 HBuilderX 中右键 `uni_modules/tuikit-web-view`，选择「从插件市场更新」。
2. 拷贝 `h5/roomkit/` 到你的项目根目录（保持 `h5/roomkit/` 这一层级，产物会输出到项目的 `hybrid/html/roomkit/`），按「快速开始」配置 `basic-info-config.js` 后，在项目根目录打包：

   ```bash
   npm --prefix h5/roomkit install
   npm --prefix h5/roomkit run build
   ```

3. 在页面中放一个 `<tuikit-web-view>`（easycom 自动引入，无需 import）。在 `pages.json` 中为该页面设置 `"navigationStyle": "custom"`、`"pageOrientation": "auto"`：

   ```vue
   <template>
     <tuikit-web-view style="flex: 1" src="/hybrid/html/roomkit/index.html" :fullscreen-in-landscape="true"></tuikit-web-view>
   </template>
   ```

4. 重新制作自定义基座。

权限申请、WebView 媒体授权、打开系统设置、安全区、关闭页面时停止采集都在组件内完成，页面不需要写脚本。屏幕常亮会影响整个 App，组件不处理，需要时在页面中调用 `uni.setKeepScreenOn`（参考 `pages/roomkit/roomkit.uvue`）。

组件不修改全局配置，只作用于自己的 web-view，不影响项目中的其他 WebView。

### 组件属性

| 属性 | 默认值 | 说明 |
| --- | --- | --- |
| `src` | 必填 | H5 页面地址。组件会追加 `tuikit_host=uniapp-x`，RoomKit 据此按 App 处理设备异常 |
| `allowed-origins` | `['file://']` | 自动授予媒体权限的页面来源，格式 `scheme://host[:port]`。H5 部署在自有域名时加入该域名，如 `['https://edu.example.com']`。Android、iOS 15+ 生效 |
| `background-color` | 不设置 | Android WebView 底色，避免键盘弹起时闪白，建议与 H5 底色一致 |
| `fullscreen-in-landscape` | `false` | 横屏时隐藏状态栏和导航栏（Android / 鸿蒙；iOS 由系统处理） |

### 组件事件

| 事件 | 说明 |
| --- | --- |
| `message` | H5 发来的消息，同 web-view 的 `@message`。`openAppSettings` 已由组件处理，仍会转出 |
| `error` | 同 web-view 的 `@error` |

## 真机验证清单

修改壳或插件后，在 Android、iOS、鸿蒙真机（自定义基座）上逐项确认：

- 首次启动弹出摄像头、麦克风系统授权；允许后进入课堂可直接开启摄像头和麦克风，不再弹网页级授权（iOS 14.x 除外）。
- 拒绝授权后进入课堂开启设备，RoomKit 按当前语言提示，点击「前往系统设置」可跳转。
- 进入课堂能听到远端声音（iOS 点击「点击继续」后）。
- 白板连续画线不中断。
- 横屏全屏、竖屏恢复系统栏；iPad 横竖屏都显示移动端布局。
- 返回键：回到入口页；在入口页「再按一次退出」。
- 在课堂中开启摄像头和麦克风后，退出 RoomKit 页面（返回键、iOS 侧滑），采集指示灯立即熄灭。
