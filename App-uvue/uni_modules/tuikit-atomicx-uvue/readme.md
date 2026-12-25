# 腾讯云 · TUIKit AtomicX uni-app 原子能力层
`tuikit-atomicx-uvue` 是腾讯云 TUIKit 面向 uni-app（uvue）平台的**原子能力层**，提供即时通信（Chat）、音视频通话（Call）、互动直播（Live）、视频会议（Room）场景所需的**状态管理（State）与各平台实现层（Native Bridge）**，**不包含任何 UI 组件**。

您可以基于本包自行实现业务 UI；如果希望直接使用腾讯云提供的含 UI 开源组件（TUIChat / TUICallKit / TUILiveKit / TUIRoomKit），请移步下方对应场景的官方接入文档。
<br clear="left"/>


## 包能力范围
本包仅提供以下内容，**不提供任何可直接渲染的 UI 组件 / 页面 / 浮层**：

- **State 层**：直播间、房间、通话、会话、成员、消息、设备、互动等业务事实来源的状态定义与订阅能力。
- **各平台实现层**：对接 Android、iOS、HarmonyOS 等端上原生 SDK 的桥接实现，负责 SDK 调用、回调回主线程、生命周期与资源释放。
- **公共基础能力**：鉴权、登录、日志、错误码等跨场景共享的底层工具。

含 UI 的 TUIChat、TUICallKit、TUILiveKit、TUIRoomKit 组件**不随本包发布**，请按场景查阅对应官方接入文档。


## 场景与接入文档
### Chat - 即时通信
本包提供的 State / 平台实现层能力：
- **会话与消息状态**：会话列表、消息记录、未读计数、草稿等状态订阅
- **联系人与群组状态**：好友、黑名单、群成员等关系链状态
- **消息能力**：发送、撤回、转发、引用、@、已读回执等原子接口

含 UI 的聊天界面请使用 TUIChat 组件：
- [Chat 接入文档](https://cloud.tencent.com/document/product/269/64507)


### Call - 音视频通话
本包提供的 State / 平台实现层能力：
- **通话流程状态**：呼叫、接听、拒接、挂断、超时等生命周期
- **设备与媒体状态**：麦克风、摄像头、扬声器、音视频开关
- **成员状态**：单人 / 多人通话成员加入、离开、角色变更

含 UI 的通话界面请使用 TUICallKit 组件：
- [Call 接入文档](https://cloud.tencent.com/document/product/647/78732)


### Live - 互动直播
本包提供的 State / 平台实现层能力：
- **直播间状态**：开播、结束、观看、房间信息与分页列表
- **推拉流与设备状态**：预览、推流、拉流、美颜、设备控制
- **互动状态**：连麦、评论、点赞、礼物等互动事实来源

含 UI 的直播界面（PusherView / PlayerView / LiveListView 等）请使用 TUILiveKit 组件：
- [Live 接入文档](https://cloud.tencent.com/document/product/647/122989)


### Room - 视频会议
本包提供的 State / 平台实现层能力：
- **房间生命周期状态**：创建、进入、退出、销毁
- **成员与权限状态**：全体静音、全体禁画、单成员禁言禁画、角色管理、踢人等
- **设备与媒体状态**：麦克风、摄像头、扬声器、屏幕分享

含 UI 的会议界面请使用 TUIRoomKit 组件：
- [Room 接入文档](https://cloud.tencent.com/document/product/647/133183)


## 开始使用
### Step 1：获取 SDKAppID 和密钥
前往 [腾讯云控制台](https://console.cloud.tencent.com/im) 创建应用，获取 SDKAppID 和密钥。


### Step 2：选择接入路径
- **希望直接使用含 UI 的开源组件**：按场景跟随上文「Chat / Call / Live / Room 接入文档」集成对应的 TUIChat / TUICallKit / TUILiveKit / TUIRoomKit 组件，这些组件会在内部依赖本包。
- **希望自行实现业务 UI**：直接在项目中引入 `tuikit-atomicx-uvue`，基于本包提供的 State 订阅与平台实现层能力自行搭建界面；UI 结构、交互、素材完全由您自行控制。


### Step 3：运行体验
完成 SDKAppID、密钥与登录鉴权配置后，即可基于本包订阅状态并驱动业务逻辑；如使用上层 UIKit 组件，则按对应接入文档完成页面接入后即可运行体验。


## 交流 & 反馈
如果您在使用过程中有遇到什么问题，欢迎提交 [**issue**](https://github.com/tencentyun/TUILiveRoom/issues)，欢迎您加入我们的开发者QQ群进行技术交流和反馈问题，QQ群 ID：605115878.
