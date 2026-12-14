# uni-app x（客户端）

本文引导您跑通 **RoomKit uni-app x Demo**（`hbuilder_uniappX`），在标准会议中体验音视频互通、屏幕共享、成员管理、预定会议、会中邀请等核心功能。

## 前提条件

### 开通服务

请参考 [开通服务](https://cloud.tencent.com/document/product/647/104842) 领取 **TUIRoomKit 体验版**，并在 [应用管理](https://console.cloud.tencent.com/trtc) 页面获取以下信息：

- **SDKAppID**：App 在控制台获取的 Room 应用的 ID，为应用的唯一标识。
- **SDKSecretKey**：应用密钥。

### 环境准备

| 项目 | 要求 |
| --- | --- |
| IDE | HBuilderX 版本 ≥ 4.66 |
| 项目类型 | **uni-app x**（`uvue` + `UTS`） |
| Node 版本 | Node.js ≥ 18.0.0 |
| 支持平台 | Android / iOS / HarmonyOS App，不支持 H5 和小程序 |
| 设备 | Android 真机、iOS 13.0 及以上设备、HarmonyOS 真机 |

> Demo 同时包含 RoomKit、CallKit、LiveKit、EducationKit 等场景，本文主要关注 **会议（Room）** 场景。

## 操作步骤

### 步骤1：获取 Demo 代码

**github：**

```bash
git clone https://github.com/Tencent-RTC/TUIKit_uni-app.git
cd TUIKit_uni-app/uniapp/hbuilder_uniappX
```

**cnb：**

```bash
git clone https://cnb.cool/tencent/cloud/trtc/TUIKit_uni-app
cd TUIKit_uni-app/uniapp/hbuilder_uniappX
```

Demo 工程目录为 `uniapp/hbuilder_uniappX`，其 `uni_modules` 下已内置 `roomkit-uvue`、`tuikit-atomicx-uvue` 等插件。

### 步骤2：导入项目并配置 AppID

1. 打开 HBuilderX，选择 **文件 > 导入 > 从本地目录导入**，导入 `uniapp/hbuilder_uniappX` 目录。
2. 打开 `manifest.json` > **基础配置**，重新获取 uni-app 的 `AppID`。

### 步骤3：配置 IM 应用信息

uni-app x 版 Demo 的调试凭证写在登录页 `pages/login/login.uvue` 中，将步骤「开通服务」获取的 **SDKAppID**、**SDKSecretKey** 填入对应常量：

```uts
const SDK_APP_ID: number = 0        // 替换为您的 SDKAppID
const SECRET_KEY: string = ''       // 替换为您的 SDKSecretKey
```

登录时由 `debug/GenerateTestUserSig.uts` 的 `genTestUserSig` 本地签发 `userSig`，再调用 `useLoginState().login` 完成 IM 登录。

> **安全提示**：本地 `genTestUserSig` 中的 `SecretKey` 很容易被反编译逆向破解，密钥泄露会导致攻击者盗用您的腾讯云流量。该方法**仅适合本地跑通功能调试**；正式环境必须改由服务端签发 UserSig，参见 [服务端生成 UserSig](https://cloud.tencent.com/document/product/647/17275#formal)。敏感信息不可提交代码仓库或用于生产环境。

### 步骤4：编译并运行 Demo

#### 1. 制作自定义调试基座

在 HBuilderX 顶部菜单栏选择 **运行 > 运行到手机或模拟器 > 制作自定义调试基座**。

首次制作自定义基座需要下载 Gradle 依赖，Android 通常需要 10～20 分钟，iOS 需要 5～10 分钟，过程中请勿中断。

> **为什么要制作自定义调试基座？**
> RoomKit 的音视频采集、原生渲染、屏幕共享等能力由 `tuikit-atomicx-uvue` 的 UTS 插件提供，超出了 HBuilderX 标准基座的能力范围，需要制作一个包含这些原生插件的专属运行环境。

#### 2. 使用自定义基座运行项目

基座制作成功后 HBuilderX 控制台会有提示。再次单击 **运行 > 运行到手机或模拟器**，在弹出的设备选择窗口中**务必勾选「使用自定义调试基座」**，选择真机设备后单击运行。

HarmonyOS 首次运行还需在 `manifest.json` > **app-harmony > distribute > signingConfigs** 中配置您自己的调试证书与 Profile。

### 步骤5：体验您的第一次会议

1. **登录应用**：在登录页输入自定义 `userID`，登录后进入首页。
2. **进入会议场景**：首页选择 **会议**，进入会议入口页。
3. **创建 / 加入会议**：点击 **新建房间** 创建并进入会议，或用另一个设备输入相同 `roomID` 加入。

**注意：**

- `userID` 由您定义，只能包含大小写字母（a-z、A-Z）、数字（0-9）、下划线和连字符。
- **互通场景体验**：两台设备需运行同一项目，且 **SDKAppID 保持一致**。
- 会议页 `pages/room/meeting/index.uvue` 承载 `RoomMeeting`（`roomkit-uvue/components/inroom/views/MeetingView`），页面路由与静态资源均由插件与 Demo 提供，无需额外配置。

## 常见问题

### 运行 Demo 提示签名错误或登录失败？

检查 `pages/login/login.uvue` 中的 `SDK_APP_ID`、`SECRET_KEY` 是否与 [应用管理](https://console.cloud.tencent.com/trtc) 页面一致；同时确认两台设备使用同一个 SDKAppID。

### 运行到手机后提示缺少原生插件 / 类找不到？

说明未使用自定义调试基座，或基座制作时间早于插件更新。重新制作自定义调试基座，并在运行时勾选 **使用自定义调试基座**。

### 摄像头 / 麦克风无法开启？

确认 `manifest.json` 中 Android 权限、iOS `privacyDescription`、HarmonyOS 权限均已配置；真机系统设置中需允许对应权限。权限被永久拒绝时，组件会引导前往系统设置页开启。

### 是否支持 H5 / 小程序？

不支持。RoomKit 基于 uni-app x 与 UTS 原生插件，依赖原生音视频能力，仅支持打包为 Android / iOS / HarmonyOS App。

## 联系我们

- 售前咨询：[在线咨询](https://cloud.tencent.com/online-service?from=sales&source=PRESALE)，或致电 4009100100 转 1（工作日 9:00 - 18:00）。
- 售后支持：[提交工单](https://cloud.tencent.com/act/event/Online_service)，腾讯云工程师 7 × 24 小时在线提供服务；客服咨询 4009100100（7 × 24 小时）。
