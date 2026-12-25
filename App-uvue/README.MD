# 腾讯云 · TUIKit uni-app 解决方案

<img src="https://qcloudimg.tencent-cloud.cn/raw/ec034fc6e4cf42cae579d32f5ab434a1.png" align="left" width=65 height=65> TUIKit 是腾讯云推出的一款适用于即时通信（Chat）、互动直播（Live）、音视频通话（Call）、视频会议（Room）和在线课堂（Education）场景的 uni-app 解决方案。通过集成本方案，您可以快速为 App 添加聊天、直播、通话、会议、在线课堂等功能。

<br clear="left"/>

## 开始使用

### Step 1：克隆项目

```bash
git clone https://github.com/Tencent-RTC/TUIKit_uni-app.git
```

克隆完成后，项目位于 `TUIKit_uni-app/App-uvue`。

### Step 2：使用 HBuilderX 打开并制作自定义基座

1. 使用 HBuilderX 打开 `TUIKit_uni-app/App-uvue` 目录。
2. 在 HBuilderX 中选择 **运行 → 运行到手机或模拟器 → 制作自定义调试基座**，按提示完成打包并安装到设备。
3. 项目包含 UTS 原生插件，标准基座无法加载这些能力；后续插件或原生配置变更时，需要重新制作自定义基座。

### Step 3：运行项目

连接已安装自定义基座的设备，在 HBuilderX 中选择 **运行 → 运行到手机或模拟器 → 运行到自定义基座**，启动后登录并体验 Chat、Live、Call、Room 和 Education 功能。

## 产品特性

### Chat - 即时通信

<p align="center">
  <img src="https://web.sdk.qcloud.com/component/uni-app/assets/uniapp_chat.png"/>
</p>

- **单聊/群聊**：支持文本、图片、语音、视频、文件等多种消息类型
- **会话管理**：会话列表、消息记录、未读计数、消息搜索
- **联系人管理**：好友管理、黑名单、群组管理
- **消息能力**：消息撤回、转发、引用、@提醒、已读回执

### Live - 互动直播

<p align="center">
  <img src="https://web.sdk.qcloud.com/component/uni-app/assets/clipboard_20250903_054158.png"/>
</p>

- **完善的 UI 交互**：我们提供含 UI 的开源组件 TUILiveKit，可以节省您 90% 开发时间，您只需要花费30分钟就可以拥有一款类似抖音的在线直播应用。
- **多平台互联互通**：我们支持Android、iOS、uni-app 平台，您可以使用不同平台的 TUILiveKit 组件支持在线直播业务，未来我们还计划支持 Flutter、MacOS、Windows等平台。
- **互动弹幕**：我们支持自定义文本，自定义表情，房间信息提醒等多种互动信息展示。
- **互动礼物**：我们支持自定义礼物动画展示，费用自定义结算等功能。

### Call - 音视频通话

<p align="center">
  <img src="https://web.sdk.qcloud.com/component/uni-app/assets/call-integration.jpg"/>
</p>

- **1v1/多人通话**：支持语音与视频呼叫、来电接听与拒绝、挂断，以及通话中邀请成员。
- **完整的通话 UI**：来电横幅与响铃、通话悬浮窗、静音、摄像头与扬声器切换、多人宫格画面。
- **AI 实时字幕**：通话中可开启实时字幕与翻译，支持字号、显示原文和目标语言设置。
- **多平台适配**：面向 Android、iOS、HarmonyOS 的 uni-app x 应用提供统一的通话接入接口。

### Room - 视频会议

<p align="center">
  <img src="https://web.sdk.qcloud.com/component/uni-app/assets/room-integration.jpg"/>
</p>

- **会前与入会**：支持快速会议、加入会议、预约会议、会议列表与邀请入会。
- **会中管控**：支持全体静音、全体禁画、单一成员禁言禁画、设备申请与邀请、角色管理、踢出房间。
- **协作与录制**：支持屏幕共享、会中文字聊天与云端录制，满足内容存档与回顾需求。
- **平台互通**：支持 Android、iOS、Web、Flutter、Harmony、UniApp 等多平台 TUIRoomKit 组件互联互通，跨端沟通无障碍。

### Education - 在线课堂

<p align="center">
  <img src="https://web.sdk.qcloud.com/component/uni-app/assets/room-edu-integration.jpg"/>
</p>

- **课前流程**：提供课程列表与详情、设备检测、课堂信息、邀请链接与进入课堂。
- **课堂画面**：支持 1v1 与 1v6 小班课宫格、横竖屏布局，以及老师画面与白板/屏幕共享主画面。
- **课堂互动**：支持课中聊天与弹幕、奖杯激励、进出课堂提示、网络状态与设备控制。
- **多端体验**：基于 uni-app x 在 Android、iOS、HarmonyOS 上提供一致的在线课堂体验。

## 交流 & 反馈

如果您在使用过程中有遇到什么问题，欢迎提交 [**issue**](https://github.com/Tencent-RTC/TUIKit_uni-app/issues)，欢迎您加入我们的开发者QQ群进行技术交流和反馈问题，QQ群 ID：605115878.
