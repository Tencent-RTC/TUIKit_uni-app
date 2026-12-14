# uni-app x（客户端）

本文介绍如何在 **uni-app x 业务项目**中集成 [roomkit-uvue](https://ext.dcloud.net.cn/plugin?name=roomkit-uvue)，快速获得开箱即用的多人音视频会议能力（入会、成员管理、屏幕共享、预定会议、会中邀请等）。

## 前提条件
- **IDE**： HBuilderX 版本 ≥ 4.66。

- **项目类型**： **uni-app x**。

- **Node 版本**：Node.js  ≥ 18.0.0。

- **支持平台**： 仅支持打包为 Android / iOS / Harmony App，不支持 H5 和小程序。

- **服务**： 已 [开通服务](https://cloud.tencent.com/document/product/647/104842) 领取 TUIRoomKit 体验版，并获取 SDKAppID、SDKSecretKey。

   > **说明：**
   > 
   > 接入过程中遇到任何卡点或有改进建议，欢迎通过 [视频会议 SDK 接入反馈问卷](https://wj.qq.com/s2/27395009/ac34/)  反馈，官方会及时跟进处理。
   > 

## 集成步骤

### 步骤1：创建项目

打开 HBuilderX，选择 **文件 > 新建 > 项目**，创建一个 **uni-app x** 项目（例如 `room-example`）。

### 步骤2：安装插件
1. 打开 [【官方】腾讯云多人会议组件（roomkit-uvue）](https://ext.dcloud.net.cn/plugin?name=roomkit-uvue)，点击 **下载插件并导入 HBuilderX**，导入到 `room-example`。

### 步骤3：配置原生模块与权限

【Android】

在 `manifest.json` > 安卓 App 配置 > 权限配置。配置以下权限：
``` typescript
<uses-permission android:name=\"android.permission.CAMERA\"/>
<uses-permission android:name=\"android.permission.RECORD_AUDIO\" />
<uses-permission android:name=\"android.permission.INTERNET\"/>
<uses-permission android:name=\"android.permission.ACCESS_NETWORK_STATE\"/>
<uses-permission android:name=\"android.permission.WAKE_LOCK\"/>

```

【iOS】
- 在 `manifest.json` > **iOS App 配置** > **后台运行能力**中。配置 `audio`。

- 在 `manifest.json` > **iOS App 配置** > 隐私信息访问许可描述中。配置 `NSCameraUsageDescription`、`NSMicrophoneUsageDescription`。

> **说明：**
> 
> iOS 切后台后进程会被系统冻结/结束，`UIBackgroundModes` 必须配置，否则后台声音会中断。
> 


``` json
"UIBackgroundModes": ["audio"],
"privacyDescription": {
  "NSCameraUsageDescription": "开启相机以进行音视频通话",
  "NSMicrophoneUsageDescription": "开启麦克风以进行音视频通话"
}
```

【Harmony】

在 `/harmony-configs/entry/src/main/module.json5` 下配置`CAMERA`、`MICROPHONE`、`INTERNET`、`KEEP_BACKGROUND_RUNNING`等权限。

> **说明：**
> 
> 鸿蒙切后台后进程会被系统冻结/结束，`backgroundModes` 必须配置，否则后台声音与屏幕共享会中断。
> 


``` json
"requestPermissions": [
  { "name": "ohos.permission.INTERNET" },
  { "name": "ohos.permission.CAMERA" },
  { "name": "ohos.permission.MICROPHONE" },
  { "name": "ohos.permission.KEEP_BACKGROUND_RUNNING",
    "reason": "$string:permission_background_reason",
    "usedScene": { "abilities": ["EntryAbility"], "when": "always" } }
],
"abilities": [
  { "name": "EntryAbility",
    "backgroundModes": ["audioRecording", "audioPlayback"] }
]
```

### 步骤4：集成 RoomKit 页面

插件提供完整的会议 UI 组件，业务侧只需自建**登录页**与**会议页**两个 `.uvue` 页面：进房、退房、成员管理、屏幕共享、会中邀请等均由组件内部完成，无需拷贝任何示例工程文件。

两种进房方式都通过会议页的 `behavior` 决定：**登录并创建房间**（`CreateAndJoinRoom`）与**登录并加入房间**（`Join`）。下面用登录页的 `mode` 参数区分，业务侧也可换成自己的路由参数。

#### 1. 登录页

新建 `pages/login/login.uvue`，调用 `useLoginState().login` 完成 IM 登录；登录成功后按「创建会议」或「加入会议」入口带上 `mode` 进入会议页：

``` uvue
<template>
  <view class="login-page">
    <input class="login-page__input" placeholder="请输入 userID" @input="handleUserIDInput" />
    <input class="login-page__input" placeholder="请输入会议号" @input="handleRoomIDInput" />
    <view class="login-page__button" @tap="handleCreate">
      <text>创建会议</text>
    </view>
    <view class="login-page__button" @tap="handleJoin">
      <text>加入会议</text>
    </view>
  </view>
</template>

<script setup lang="uts">
import { ref } from 'vue'
import { useLoginState } from '@/uni_modules/tuikit-atomicx-uvue/state/common/LoginState'

const SDK_APP_ID: number = 0       // 您的 SDKAppID
const USER_SIG: string = ''        // 由业务服务端签发的 UserSig

const userID = ref<string>('')
const roomID = ref<string>('')
const login = useLoginState().login

function handleUserIDInput(event: UniInputEvent): void {
  userID.value = event.detail.value
}

function handleRoomIDInput(event: UniInputEvent): void {
  roomID.value = event.detail.value
}

function loginThen(mode: string): void {
  login({
    sdkAppID: SDK_APP_ID,
    userID: userID.value,
    userSig: USER_SIG,
    success: (): void => {
      uni.reLaunch({ url: '/pages/meeting/index?mode=' + mode + '&roomID=' + roomID.value })
    },
    fail: (_code: number, msg: string): void => {
      uni.showToast({ title: msg, icon: 'none' })
    },
  })
}

function handleCreate(): void {
  loginThen('create')
}

function handleJoin(): void {
  loginThen('join')
}
</script>
```

> `USER_SIG` 需替换为业务服务端下发的 UserSig，签发方式参见 [服务端生成 UserSig](https://cloud.tencent.com/document/product/647/17275#formal)。

#### 2. 会议页

新建 `pages/meeting/index.uvue`，引入 `RoomMeeting` 并传入 `roomID`、`behavior`、`config`；`onLoad` 按 `mode` 构造创建或加入的 `behavior`：

``` uvue
<template>
  <RoomMeeting
    ref="meetingRef"
    :roomID="roomID"
    :behavior="behavior"
    :config="config"
    @exit="handleExit"
  />
</template>

<script setup lang="uts">
import { ref } from 'vue'
import { onLoad, onBackPress } from '@dcloudio/uni-app'
import RoomMeeting from '@/uni_modules/roomkit-uvue/components/inroom/views/MeetingView/index.uvue'
import { RoomBehavior, ConnectConfig } from '@/uni_modules/roomkit-uvue/constants/inRoom'
import { CreateRoomOptions } from '@/uni_modules/tuikit-atomicx-uvue/types/room/room'

const roomID = ref<string>('')
const behavior = ref<RoomBehavior>({ type: 'Join', options: null } as RoomBehavior)
const config = ref<ConnectConfig>({
  autoEnableMicrophone: true,
  autoEnableCamera: true,
  autoEnableSpeaker: true,
} as ConnectConfig)
const meetingRef = ref<ComponentPublicInstance | null>(null)

onLoad((options: OnLoadOptions): void => {
  const query = options as UTSJSONObject
  roomID.value = query.getString('roomID') ?? ''
  if (query.getString('mode') == 'create') {
    behavior.value = {
      type: 'CreateAndJoinRoom',
      options: { roomName: roomID.value } as CreateRoomOptions,
    } as RoomBehavior
  } else {
    behavior.value = { type: 'Join', options: null } as RoomBehavior
  }
})

// 非 easycom 组件用 ComponentPublicInstance + $callMethod 调用 defineExpose 暴露的方法
onBackPress((option: OnBackPressOptions): boolean => {
  const target = meetingRef.value
  if (target == null) return false
  return target!.$callMethod('handleBackPress', option) == true
})

function handleExit(): void {
  uni.navigateBack({})
}
</script>
```

|参数|类型|说明|
|---------|---------|---------|
|roomID|string|会议号：创建时作为新会议号，加入时为已有会议号，两种路径都必填|
|behavior|RoomBehavior|`type` 为 `'Join'`（登录并加入房间）或 `'CreateAndJoinRoom'`（登录并创建房间）；后者通过 `options` 传 `CreateRoomOptions`（`roomName`、`password`、`isAllMicrophoneDisabled`、`isAllCameraDisabled`、`isAllScreenShareDisabled` 等）|
|config|ConnectConfig|`autoEnableMicrophone`、`autoEnableCamera`、`autoEnableSpeaker`，控制进房时是否自动开启本地设备|

> 两条路径的差别只在 `behavior`：组件在 `onMounted` 里按 `behavior.type` 分别调用 `createAndJoinRoom` / `joinRoom`，`roomID` 与 `config` 的传法相同。`Join` 时 `options` 传 `null`；`CreateAndJoinRoom` 时 `options` 可只传 `roomName`，其余字段使用默认值。

> 也可直接使用插件内置的 easycom 组件 `<roomkit-uvue :roomID="roomID" :behavior="behavior" :config="config" @exit="handleExit" />`；需要接管 Android 返回键时，请用上面的 `RoomMeeting` + `$callMethod('handleBackPress')` 写法。

`App.uvue` **无需**为 RoomKit 增加初始化代码；若同时使用 CallKit 来电邀请，可在 `onLaunch` 中调用 `useCallLauncher().startWatchingCall()`。

#### 3. 配置页面路由

在 `pages.json` 中注册上述两个页面（保留项目已有页面，追加以下项）：

``` json
{
  "pages": [
    { "path": "pages/login/login", "style": { "navigationStyle": "custom" } },
    { "path": "pages/meeting/index", "style": {
        "navigationStyle": "custom", "disableScroll": true
    } }
  ]
}
```

### 步骤5：配置登录凭证

|参数|类型|说明|
|---------|---------|---------|
|SDKAppID|Number|应用唯一标识，在 [TRTC 控制台 > 应用管理](https://console.cloud.tencent.com/trtc) 获取；不同 SDKAppID 之间天然隔离、互不相通|
|userID|String|用户唯一标识，只能包含大小写字母、数字、下划线和连字符|
|userSig|String|由业务服务端签发，传入 `login()`|

> **安全提示**：SDKSecretKey 只应保存在业务服务端用于签发 UserSig，不应写入客户端；本地跑通阶段如需临时生成，也请勿将密钥提交代码仓库或用于生产环境。

## 运行和测试

### 步骤1：制作自定义基座

点击 **运行 > 运行到手机或模拟器 > 制作自定义调试基座**。首次制作需下载 Gradle 依赖，Android 通常 10～20 分钟、iOS 5～10 分钟，过程中请勿中断。

### 步骤2：登录

在步骤4 自建的登录页输入 `userID` 与会议号，点击 **创建会议** 或 **加入会议**，登录成功后直接进入会议页。

### 步骤3：运行项目

点击 **运行 > 运行到手机或模拟器 > 运行到 Android/iOS/HarmonyOS 基座**，勾选 **使用自定义调试基座** 后运行到真机。两台设备使用同一 SDKAppID 即可互通。

## 高级功能

### 屏幕共享

【Android】

无需额外配置，开箱即用。

【iOS】

**需配置 Broadcast Upload Extension**
1. 在 [Apple Developer](https://developer.apple.com/) 创建 App Group，并为主 App 与 Extension 的 App ID 启用该 App Group，下载对应 Provisioning Profile。

2. 将 `.mobileprovision` 放到 `nativeResources/ios/`，并新建 `ios-extension.json`：

``` json
{
  "ScreenShareExtension.appex": {
    "identifier": "com.yourcompany.yourapp.upload",
    "profile": "ios-screenShareUpload.mobileprovision",
    "entitlements": {}
  }
}
```
3. **重新制作 iOS 自定义调试基座**。

【Harmony】

按 步骤3 配置 `KEEP_BACKGROUND_RUNNING` 与 `backgroundModes` 即可。

## 常见问题

### 该插件是否支持 H5 / 微信小程序？

不支持。RoomKit 基于 uni-app x 与 UTS 插件架构，深度依赖原生渲染与音视频编解码能力，仅支持 Android / iOS / HarmonyOS App。

### 现有 `.vue` 页面项目能直接集成吗？

不能直接混用。RoomKit 的 UI 组件均为 `.uvue`，承载这些组件的页面也必须是 `.uvue`；请将项目升级为 uni-app x，或将会议相关页面独立为 `.uvue` 页面并配置路由。

### 运行时提示原生类找不到 / 缺少插件？

重新制作自定义调试基座并勾选「使用自定义调试基座」；同时确认 `tuikit-atomicx-uvue` 依赖插件已导入。

### 权限被拒绝后无法再弹出系统授权框？

组件在检测到永久拒绝时会引导前往系统设置页开启。Android 需确认 `manifest.json` 中 CAMERA / RECORD_AUDIO 权限已声明，HarmonyOS 需确认 `module.json5` 权限与 `backgroundModes` 一致。

## 联系我们

接入过程中遇到任何卡点或改进建议，欢迎 [提交反馈](https://cloud.tencent.com/document/product/647/19906)；也可通过 [售后支持](https://cloud.tencent.com/act/event/Online_service) 联系腾讯云工程师（7 × 24 小时在线）。

