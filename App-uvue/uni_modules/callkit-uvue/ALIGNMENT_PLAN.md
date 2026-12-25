# 通话能力 uni-app x 迁移计划

源：`uniapp/hbuilderx` — `uni_modules/tuikit-call`（181 文件：121 非资源 + 60 资源）+ `pages/scenes/call`（21 文件）+ `tuikit-atomic-x` 的 `state/call`、`state/ai`、`types/call`、`utils/callPermission`。

目标：`uniapp/hbuilder_uniappX` — 新增 `uni_modules/callkit-uvue`、宿主 `pages/call`，并在 `uni_modules/tuikit-atomicx-uvue` 补齐通话 Store 与 native 渲染组件。

文件对应关系见 [FILE_MAP.md](./FILE_MAP.md)。本文件只维护决策、阶段、进度与验证。

## 一、已经核实的事实

影响排期和做法，写在最前面。

| 事实 | 影响 |
|---|---|
| `tuikit-atomicx-uvue` 没有 `state/call`、`state/ai`、`types/call`、`types/ai` | 通话 Store 与 AI 字幕 Store 必须从头迁，是全部 UI 的前置 |
| `tuikit-atomicx-uvue` 没有 `utils/callPermission` | 新增；可复用已有 `utils/permission.uts` 的 `ensureMediaPermission` |
| 目标端只有 Android 的 `utssdk/app-android/callcoreview.vue` + `kotlin/call/CallRenderView.kt`；源端有 Android 与 iOS（iOS `swift/call/CallRenderView.swift` 13.7KB），源端没有 `app-harmony` | iOS 可移植源端，鸿蒙需从零写。三端并行后这两块不能省 |
| 源端 `CallControlPanel/index.nvue` 的全部视觉是一个 native `call-control-view`（`panelData` 入、`buttontap` / `surfacetap` / `insetchange` 出），对应 `CallControlView.kt` 17.3KB 与 `CallControlView.swift` 17.4KB；目标端没有该组件 | 底部控制面板不是 uvue 能直接搬的界面，见决策 7 |
| `showFloatBanner` / `hideFloatBanner` / `addFloatBannerClickListener` / `addFloatBannerActionListener` / `removeFloatBannerListeners` 源端存在；源端 Android 实现在 `kotlin/FloatBannerManager.kt`（10KB，加到 `activity.window.decorView`），iOS 在 `swift/FloatBannerManager.swift`（11.2KB，加到 keyWindow） | P4 已把 Android 与 iOS 的实现和桥接补齐；鸿蒙 P4 已用挂窗口 overlay 的 ArkTS `FloatBannerManager` 补齐。它本来就是应用内原生视图，不是系统级悬浮窗 |
| 决策时鸿蒙 `playCallRingtone` / `stopCallRingtone` / `startVibrating` / `stopVibrating` / `initCallEngine` 是空实现 `{}`；`startFloatView` / `stopFloatView` / `addFloatViewListener` 也只打印 `not implemented yet`，其中 `startFloatView` 直接回调 `(-1, 'harmony stub not implemented')` | 决策 5 与 7 要求鸿蒙也出 native。P4 已补 ArkTS 铃声、震动、横幅、控制面板与渲染；`initCallEngine` 改显式日志；系统级浮窗按「二点二」明确降级，详见「P4 鸿蒙 ArkTS 落地」 |
| `playCallRingtone` / `stopCallRingtone` / `initCallEngine` 决策时三端都是空实现（iOS 注释明确写「通话铃声能力已下线」） | 铃声不能用桥接，已改用 `uni.createInnerAudioContext()`，资源放 `callkit-uvue/static/ringtones/`；P4 给鸿蒙补了 AVPlayer 兼容兜底，Android / iOS 仍为空实现；`initCallEngine` 由 `CallModule.createModule` 起，不阻塞 |
| `startVibrating` / `stopVibrating` 在 Android 走 `VibratorFeature`（主线程），iOS 走 `VibratorFeature`（`DispatchQueue.main`），决策时鸿蒙是空实现 | P4 已给鸿蒙补 `CallDeviceFeature` 的 vibrator 周期震动；Android 与 iOS 不补 |
| `setCallFramework`、`setVirtualBackground`、`enableMultiDeviceAbility`、`startAudioForegroundService`、Android 与 iOS 的 `startFloatView` 系列已有实现 | 这些不需要补 |
| 源端 `CallState.bindEvent()` 第 677 行调用 `warmUpCallDevice()`，P2 初版误读为「未调用」并改用 `useDeviceState()` | P4 已补齐三端桥接并把 `CallState` 改回 `warmUpCallDevice()`，与源端一致 |
| `initCallEngine` Android / iOS 是空实现，鸿蒙 P4 改为显式日志；源端 `CallState` 从未调用它，通话引擎由 `CallModule.createModule` 起 | 不阻塞 P2；若后续真机发现能力缺失再定位 |
| 目标端 `startFloatView(options: string, listener: (code, message) => void)` 的第二参数必填，源端 `startFloatWindow` 的 callback 可选 | P2 把 `startFloatWindow` 的 callback 改为必填，调用方必须传处理函数 |
| 目标端 `state/chat` 只有消息相关 Store，`types/chat` 只有 `message.uts`；无 `ContactState`、`GroupMemberState` | 决策 3 要求选人页与邀请成员进首版，故新增 P3 联系人层 |

## 二、决策

| # | 决策点 | 结论 | 状态 |
|---|---|---|---|
| 1 | 平台范围 | Android、iOS、鸿蒙并行推进，不按平台分批交付 | 已确认 |
| 2 | AI 字幕 | 放到最后做，排在全部通话功能之后 | 已确认 |
| 3 | 选人页与邀请成员 | 不推迟，进首版。需先补齐联系人数据来源 | 已确认 |
| 4 | 模块命名 | `callkit-uvue` | 已确认 |
| 5 | 来电悬浮条 | 做 native `FloatBannerManager`，Android、iOS、鸿蒙三端各实现一份 | 已确认 |
| 6 | 铃声资源 | 复用源端音频文件，放 `callkit-uvue/static/ringtones/` | 已确认 |
| 7 | 底部控制面板 | 三端统一 native：Android、iOS 移植 `CallControlView`，鸿蒙新写 ArkTS 版。理由与护栏见「二点一」 | 已确认 |

### 二点零、决策 5 的三端落法

悬浮条不是系统级悬浮窗。源端两份实现都已核实：

- Android：`activity.window.decorView.addView(banner, params)`，随 Activity 存活，不需要 `SYSTEM_ALERT_WINDOW`。
- iOS：`keyWindow.addSubview(banner)`，随 keyWindow 存活。
- 鸿蒙：决策时 `app-harmony/arkts` 下只有 `common`、`education`、`live` 三个目录，`index.uts` 里的浮窗函数全是 stub，因此要求新写 ArkTS 版挂 `WindowStage` overlay。现已在 `arkts/call/` 落地：`window.getLastWindow` 取 `UIContext`，用 `ComponentContent` 挂窗口 overlay，见「P4 鸿蒙 ArkTS 落地」。

因此三端各出一份「应用内顶层原生横幅」：Android 与 iOS 移植源端，鸿蒙新写。接口与源端 `interface.uts` 已有的 `showFloatBanner` / `hideFloatBanner` / `addFloatBannerClickListener` / `addFloatBannerActionListener` / `removeFloatBannerListeners` 保持同名同签名。`CallLauncher` 侧逻辑不用改，只是目标端把缺失的桥接补上。

`CallLauncher` 现有约束要原样保留：资料没就绪时最多等 800ms（`BANNER_PROFILE_WAIT_MS`）再弹，因为原生横幅弹出即定稿，没有更新接口，先弹再改只能整条重建并再滑入一次。

### 二点一、决策 7 的理由

先看事实。源端 `CallControlView.kt` 文件头写的是：

> uniapp 侧自建的通话控制面板原生容器（替换原 nvue `CallControlPanel`，解决 nvue 过渡掉帧）。

也就是说，这块面板本来就先是 nvue 写的，因为动画掉帧才改成 native。所以「必须 native」不是一个先验结论，而是 nvue 时代的性能结论。这一点必须说清楚，因为 uvue 和 nvue 的渲染管线不同，这条动机会不会继续成立，要实测。

**支持 Android 与 iOS 移植 native 的理由：**

1. 复杂度集中在动画，不在布局。源 Kotlin 实现了四类原生动画：沉浸态滑出淡出、收起↔展开、单排↔双排、按钮点按反馈。uvue 重写等于在没有调参记录的情况下重做这四类曲线，只能肉眼对齐，返工概率高。
2. 安全区数据源在 native。`insetchange` 由 native 上报导航栏高度，`getNavigationBarInset` 也是 native 桥接；uvue 侧只能读窗口安全区，Android 手势导航与首启场景会读到 0。源端为此写了 7 档重试（`RETRY_DELAYS_MS = [0, 50, 150, 300, 600, 1000, 2000]`）并取两路最大值。重写要把这套兜底重新解一遍。
3. 面板是通话里点击最频繁的区域，挂断按钮就在里面。移植是搬已上线代码，重写是造新代码，出错面不同。
4. 鸿蒙改为 native 后，这一条从「省成本」翻转为「增成本」。原判断是 ArkTS 重写 17KB 不比 uvue 省且能力不确定；现在要求三端一致，代价是必须新写一份 ArkTS `CallControlView`，而 `app-harmony/arkts` 下没有任何 call 目录可参考。这项是本轮改动里唯一净增的工作量，见「二点二」。

**这个决策的代价，必须用护栏压住：**

1. 三份 native 实现（Kotlin、Swift、ArkTS）。护栏：`panelData` 的字段、按钮 `key`、图标映射、动画时长与曲线抽成 `callkit-uvue/constants/controlPanel.uts` 一份描述，三处只读这份描述，禁止各自硬编码常量。
2. 图标路径协议要重定。源端 native 面板的图标由 nvue 侧经 `getStaticResourcePath` 传入；uni-app x 的静态资源解析规则与 nvue 不同，这条协议必须先在 P4 门禁里验通，否则三端图标全空。
3. 每次 UI 调整要改三处 native。这是已知债务，记在 `FILE_MAP.md`，新增按钮时必须三处同时改，并在真机对照一次。

**原 uvue 面板可行性验证已取消。** 该验证的前提是「可能用 uvue 重写」，决策 7 定为三端全 native 后这个前提不存在，不再执行。保留这条记录，是为了说明当初的取舍依据，避免以后又回到同一讨论。

### 二点二、鸿蒙 native 的净增成本

决策 5 与 7 都要求鸿蒙出 native，鸿蒙因此承担五块新代码，全部没有源端可移植：

| 项 | 源端状态 | 鸿蒙需要做的 |
|---|---|---|
| 通话横幅 | 无 | 新写 ArkTS 横幅，挂 `WindowStage` overlay，接口对齐 `interface.uts` |
| 控制面板 | 无 | 新写 ArkTS `CallControlView`，读同一份 `panelData` 描述 |
| 视频渲染 | 无 | 新写 ArkTS `CallRenderView`，能力以鸿蒙侧 AtomicXCore 实际提供为准 |
| 铃声、震动 | 无（stub） | 补 ArkTS 音频与震动实现，否则来电只有视觉提示 |
| 悬浮窗 | 无（stub，且直接回 -1） | 若沿用后退到后台的浮窗，需补 ArkTS 或明确降级 |

结论：鸿蒙不再是「uvue 兜底、能力打折」的定位，而是三端等价的第三个 native 实现。排期上它不能与前两端并行结束，但可以并行开工。若后续要压缩，这里是最先暴露成本的地方，取舍必须回到本表重记。

## 三、阶段与进度

状态：待办 / 进行中 / 完成（未编译）/ 完成（已编译）/ 完成（已真机验证）/ 阻塞。

编译通过不等于迁移完成。通话流程必须以真机通话验证为准，未跑过的记为「未验证」。

| 编号 | 内容 | 交付物 | 状态 |
|---|---|---|---|
| P0 | 摸底与脚手架 | 模块目录、`package.json`、`index.uts` 空壳、`FILE_MAP.md`、本文件 | 完成（未编译） |
| P1 | SDK 类型层（通话） | `tuikit-atomicx-uvue/types/call/*.uts` | 完成（未编译） |
| P2 | SDK Store 层（通话） | `state/call/CallState.uts`、`utils/callPermission.uts` | 完成（未编译） |
| P3 | SDK 联系人层 | `types/chat/contact.uts`、`types/chat/group.uts`、`state/chat/ContactState.uts`、`state/chat/GroupMemberState.uts` | 完成（未编译） |
| P4 | 原生渲染、控制面板与来电横幅（三端并行） | `callcoreview`、`callcontrolview`、`FloatBannerManager` 三端各一份 | 完成（未编译；鸿蒙音量/网络角标与图标路径协议待 P9 真机接入） |
| P5 | 模块基础件 | `utils/*.uts`、`CallKitConfig`、`Ringtone`、`Common/*`、`static/` | 完成（未编译） |
| P6 | 通话界面 | `CallView/*` 全部 | 完成（未编译，AI 字幕视图按决策 2 留在 P10） |
| P7 | 启动器与通话页 | `CallLauncher`、`pages/call/index.uvue`、`pages.json` | 完成（未编译，P8-1 已在 `App.uvue` 接上 `startWatchingCall()`） |
| P8 | 宿主入口页与选人 | `TUICallKit.uts`、`pages/call/*`、`friendPicker`、`pages.json`、首页卡片、`App.uvue` | 完成（未编译，P8-1～P8-4 全部落地，待 P9 真机验证） |
| P9 | 验证与文档 | 三端真机记录、`FILE_MAP` 状态回填 | 待办 |
| P10 | AI 字幕（最后） | `state/ai`、`types/ai`、`AITranscriber/*` | 完成（未编译，待 P9 真机验证） |

## 四、阶段任务

### P0 摸底与脚手架

- 建 `uniapp/hbuilder_uniappX/uni_modules/callkit-uvue/`，含 `package.json`、`index.uts`、`components/`、`pages/call/`、`utils/`、`static/`。
- `package.json` 依赖声明 `tuikit-atomicx-uvue`，平台声明参照 `livekit-uvue/package.json`。
- 核实 `uni.navigateTo` 的 `events` / `eventChannel`、`defineExpose`、`uni.onAppShow`、`uni.getSystemInfoSync().safeArea`、`getCurrentPages` 在 uni-app x 的可用性与替代写法，结论写进 `FILE_MAP.md` 的「已知转换点」。
- 额外核实 `plus.screen`、`plus.android`、`plus.io`、`uni.$lastPage`、`page.$page.fullPath`、`InnerAudioContext`，以及三端铃声与震动桥接状态。

门禁：结论已齐备并写入 `FILE_MAP.md` 第七节与本文档事实表，P1 放行。`call-control-view` 的使用位置已核实（`CallControlPanel`），不再属于 P0。

### P1 SDK 类型层

- `types/call/call.uts`：四个枚举、`CallInfo`、`CallParticipant`、`RecentCall`、`NetworkQualityInfo`、`CallParams`、九组 Options、`ICallListener`。
- `types/call/enumValues.uts`：四组数字常量。UTS 枚举编译到 Kotlin 后不是 `Number` 子类，原生回包的数字不能 `as` 成枚举，桥接出参一律用这里的数字常量；枚举只与枚举比较。
- 去掉源端 `Record`、`any`，改为 `Map`、`UTSJSONObject` 与 `type` 字面量类型。
- 不建 `types/call/index.uts`：目标端 `types/chat`、`types/live` 都按单文件直接引用，全仓没有 `export * from` 或 `export { ... } from` 的先例（`locales/index.uts` 的 `export { a, b }` 是纯本地符号重导出，不带 `from`）。引用统一写 `@/uni_modules/tuikit-atomicx-uvue/types/call/call`。
- `ICallListener` 定为 `(params: string) => void`，与 `HybridEventListener = (eventData: string) => void` 一致，替代源端的 `(params?: any) => void`。

验收：能被 `state/call` 与其他模块 import，HBuilderX 无类型错误。当前只做了离线文档语法核对，未编译。

### P2 SDK Store 层

已完成，以下为实际落法与相对源端的变化。

- `state/call/CallState.uts`：模块级 `ref` 与监听器表替代 `uni[KEY]` 全局状态；`bindEvent()` 只执行一次，创建 `CallModule` 后订阅 `stateChanged` 与 `event`；`ensureCallFramework()` 只设一次。
- 原生回包用显式 payload type（`CallInfoPayload`、`CallParticipantPayload`、`RecentCallRow`、`CallStateChangedPayload`）解析，不用 `any`；`normalizeCallInfo`、`normalizeParticipant`、各类 fingerprint 保留，避免重复 set 触发渲染。
- 枚举与数字双向转换走 `types/call/enumValues.uts`，不把原生数字 `as` 成枚举。
- `utils/callPermission.uts`：删掉 `plus.ios.import`、`plus.nativeUI.confirm`；Android 用 `ensureAndroidPermission`，其余平台用 `isMediaPermissionDenied`（`uni.getAppAuthorizeSetting()`）判断是否明确拒绝，弹窗用 `uni.showModal`，跳设置用 `uni.openAppAuthorizeSetting()`。
- 设备预热调用 `warmUpCallDevice()`（勘误：P2 初版误判为源端未调用，P4 补齐桥接后已改回，与源端 `CallState.ts` 第 677 行一致）。

**需要在后续 UI 迁移时跟进的接口差异：**

| 变化 | 影响 |
|---|---|
| `accept` / `reject` / `hangup` / `queryRecentCalls` 的可选参数改为 `T \| null` | 调用方必须显式传 `null`，不能无参调用 |
| `startFloatWindow(options, callback)` 的 callback 改为必填 | `CallLauncher` 必须传处理结果的函数 |
| `addCallListener` / `removeCallListener` 的 `listenerID` 改为 `string`，空串表示未指定 | 不传 ID 时不再按函数引用去重；`CallLauncher` 要显式传 ID 或接受追加语义 |
| `ICallListener` 参数固定为 `string` | 监听器收到完整 payload 的 JSON 字符串，与源端一致 |
| `CallPermissionKind` 联合字面量类型不再导出，函数签名收为 `string[]` | 传中英文权限名都兼容 |
| iOS 不再主动弹系统授权框，只判断「已明确拒绝」 | `requestCallPermissions` 在非 Android 平台只返回当前授权态，系统弹窗由设备调用触发 |
| 权限工具的 `mediaType` 仍是 `0=语音 / 1=视频`，不是 `CallMediaType` 的 `1/2` | 入口页传值时不能混用枚举 |

验收：用 `debug/` 下的调试页面手工调用 `useCallState()`，能拿到 `activeCall` 并在两账号间走通「呼叫 → 接通 → 挂断」。当前只做了静态核对，未编译、未真机运行。

### P3 SDK 联系人层（决策 3 新增）

已完成。按实际调用点收敛范围，没有整包迁移 60KB。核实到的真实依赖只有：

| 调用方 | 用到的能力 |
|---|---|
| `pages/scenes/call/friendPicker` | `useContactState()` → `friendList`、`loadFriends`；`ContactInfo` |
| `InviteMemberSheet` | `useContactState('tuicallkit-invite')` → `friendList`、`loadFriends`、`getContactInfo`、`destroyStore`；`useGroupMemberState({ groupID })` → `memberList`、`loadMembers` |
| `utils/contactProfiles.ts` | `useContactState('tuicallkit-profile')` → `getContactInfo` |

**交付：**

- `types/chat/contact.uts`：`ContactInfo`、`ContactInfoListPayload`。
- `types/chat/group.uts`：`GroupMember`、`GroupMemberRole`、`GroupMemberFilterRole`。
- `state/chat/ContactState.uts`：按 `instanceId` 建实例，`createStore` → `bindEvent` → `loadFriends`；`friendList` 监听、`getContactInfo`、`destroyStore`。
- `state/chat/GroupMemberState.uts`：按 `groupID` 建实例，`memberList` / `hasMoreMembers` 监听、`loadMembers`（`roleList=[0]`）、`destroyStore`。
- 桥接沿用目标端已有的 `callAPI` / `addListener` / `removeListener`，与源端签名一致，不需要新增 SDK 接口。

**有意的范围收敛，都是源端有但本模块没有使用方的部分：**

| 未迁 | 原因 |
|---|---|
| `types/chat/search.uts` | 选人页与邀请页都只做本地过滤或按 ID 查资料，没有任何文件 import `search.ts` |
| `ContactState` 的黑名单、好友申请、未读数、登录态 watch 与重试 | 通话模块只读 `friendList`；`friendPicker` 和 `InviteMemberSheet` 显示时会主动 `loadFriends()`，不需要登录态自动重拉 |
| `GroupMemberState` 的 `loadMoreMembers`、`getMemberInfo`、`addMember` 等 8 个方法、角色筛选参数 | 邀请面板只列一次全部成员 |
| `useGroupMemberState` 的 `role` 参数 | 调用方没有传 |

`createStoreParams` 的 JSON 字符串协议原样保留：`useContactState()` 生成 `{"storeName":"Contact"}`，带 ID 时追加 `instanceId`；群成员实例生成 `{"storeName":"GroupMember","groupID":"...","role":""}`。这是 native store 的匹配键，不能改。

验收：目标端能 `useContactState()` 拿到好友列表，`useGroupMemberState()` 拿到群成员列表。当前只做了静态核对，未编译、未真机运行。

### P4 原生渲染层与控制面板（三端并行）

决策 1 改为并行，所以本阶段三端一起做，不再分阶段 A/B/C。

- 视频渲染：
  - Android：目标端已有 `callcoreview.vue` + `kotlin/call/CallRenderView.kt`，对照源 `CallRenderView/index.nvue` 核对属性 `layoutTemplate`、`waitingAnimation`、`volumeLevelIcons`、`networkQualityIcons`、`participantAvatars` 与事件 `viewtap`、`captiontopchange`。
  - iOS：目标端缺，从源端 `app-ios/swift/call/CallRenderView.swift`（13.7KB）移植，Swift 侧与 `callcoreview.vue` 一起补。
  - 鸿蒙：源端也没有 `app-harmony`，按 ArkTS 新写，渲染能力以鸿蒙侧 AtomicXCore 实际提供为准。
- 控制面板（决策 7）：三端全部 native，不再做 uvue 版本。
  - Android：搬 `CallControlView.kt`（17.3KB）到 `kotlin/call/`，新增 `callcontrolview.vue` 桥接 `panelData`、`buttontap`、`surfacetap`、`insetchange`。
  - iOS：搬 `CallControlView.swift`（17.4KB）到 `swift/call/`，新增 `callcontrolview.vue`。
  - 鸿蒙：新写 ArkTS `CallControlView` 与 `callcontrolview.vue`，无源端参考。
  - 原生动画四类都要对齐：沉浸态滑出淡出、收起↔展开、单排↔双排、按钮点按反馈。
- 来电横幅（决策 5）：三端各补 `FloatBannerManager`。
  - Android：搬 `kotlin/FloatBannerManager.kt`（10KB），加到 `decorView`。
  - iOS：搬 `swift/FloatBannerManager.swift`（11.2KB），加到 keyWindow。
  - 鸿蒙：新写 ArkTS 版，挂 `WindowStage` overlay。
  - 三端 `index.uts` 补 `showFloatBanner` / `hideFloatBanner` / `addFloatBannerClickListener` / `addFloatBannerActionListener` / `removeFloatBannerListeners`。
  - 鸿蒙同时要补 stub 了几个空函数：`playCallRingtone`、`stopCallRingtone`、`startVibrating`、`stopVibrating`、`initCallEngine`，以及 `startFloatView` 系列（当前直接回 `-1`）。
- 图标路径协议：native 面板与横幅的图标都由上层经 `getStaticResourcePath` 传入，uvue 的静态资源解析规则与 nvue 不同，必须在 P4 内验通，否则三端图标全空。
- 单一数据源：`panelData` 字段、按钮 key、图标映射、动画参数、横幅 options 字段全部收敛到 `constants/` 下各一份描述，三端只读不硬编码。

验收：三端各自能渲染远端画面、头像占位、音量图标；控制面板能点出静音、免提、摄像头、切换、挂断；来电时横幅能在任意页面顶部滑入，接听与拒接回调正确。

**当前进展（2026-12-04）：**

| 项 | 状态 |
|---|---|
| Android `CallControlView.kt`（17.3KB）、`SystemInsetsHelper.kt`、`FloatBannerManager.kt`（10KB）、`callcontrolview.vue` | 已从源端移植 |
| Android `kotlin/call/` 整棵 15 文件（含 `callview/` 12 文件、`CallDeviceWarmUp.kt`） | 已补齐，与源端文件清单完全一致 |
| Android `CallRenderView.kt`（404 行新版）与 `callcoreview.vue` | 已替换目标端 233 行旧版。新版自建 Float/Grid/Pip 容器、订阅 `CallStore`，并补齐 `viewtap`、`captiontopchange`、`dispatchViewTap` |
| `warmUpCallDevice` / `getNavigationBarInset` / `showNativeToast` 三端桥接、`interface.uts` 声明、`ToastManager.kt` / `.swift` | 已补齐。Android/iOS 为真实实现，鸿蒙为占位 |
| Android `index.uts` 的 5 个横幅函数 | 已补，调用 `FloatBannerManager` |
| iOS `swift/call/` 整棵依赖树（17 个 Swift 文件，含 `callview/`）、`FloatBannerManager.swift`、`callcontrolview.vue`、`callcoreview.vue` | 已从源端移植。目标端原本没有 `call/` 目录，整棵复制以保证 `CallStateStore`、`CallGridView` 等依赖齐全 |
| iOS `index.uts` 的 5 个横幅函数 | 已补，走 `DispatchQueue.main` |
| `utssdk/interface.uts` | 已补 5 个横幅函数类型声明 |
| 鸿蒙 `index.uts` 的 5 个横幅函数 | 已接 `arkts/call/FloatBanner.ets` 的 `FloatBannerManager`，不再是占位 |
| 鸿蒙 ArkTS 横幅、控制面板、视频渲染、铃声震动 | 已落 `arkts/call/` 5 个文件与 `callcoreview.vue` / `callcontrolview.vue`；悬浮窗按「二点二」明确降级，详见「P4 鸿蒙 ArkTS 落地」 |
| Android `callcoreview` 属性与事件核对 | 契约已随新版替换对齐；与业务层 `CallRenderView/index.nvue` 的逐条核对、真机验证仍待做 |
| 图标路径协议验通 | 待办，需要真机。鸿蒙 `getStaticResourcePath` 已于 2026-12-09 改为返回 `file://<resourceDir>/uni-app-x/apps/<appid>/www<path>`（原样返回会导致图标全空）；Android `UTSAndroid.getResourcePath` 返回 `/android_asset/apps/<appid>/www/...`，来电横幅已于 2026-12-10 补 assets 解码，见完成记录 |
| `constants/` 单一数据源 | `controlPanel.uts` 与 `floatBanner.uts` 均已建；横幅 options 由 `CallLauncher` 按常量组装，ArkTS 侧字段与之逐条对齐 |

原生代码全部**未编译、未真机运行**。iOS 侧依赖 `AtomicXCore`、`TXLiteAVSDK_Professional`、`TXLiteAVSDK_TRTC`，目标端 SDK 版本与源端不同，接口是否完全对齐要在编译时确认。

### P4 鸿蒙 ArkTS 落地（未编译）

按决策 5 / 7 补齐鸿蒙第三个 native 实现，全部走 `UniNativeViewElement.bindHarmonyWrappedBuilder`，不使用 Android / iOS 的 `NVLoad` 模式。

| 文件 | 落法 |
|---|---|
| `app-harmony/arkts/call/CallViewSupport.ets` | `normalizeImageSource`（`file://` / 绝对沙箱路径 / http(s)）与 `rpxToVp`（750rpx ≈ 375vp），三份 native 视图共用 |
| `app-harmony/arkts/call/CallRenderView.ets` | `CallRenderHolder` + `buildCallRender` + `CallRenderImpl`；`participantAvatars` 解析成 `CallRenderCell`，每格一个 `TUIVideoView`（XComponent id），`onLoad` 后走 `EngineBridge.call('CallModule.startRemoteView', ...)` 绑定；Float 主画面 + 右上小窗，Grid 用 `Flex wrap`；`viewtap` / `captiontopchange` / `dispatchTapAt` 齐备 |
| `app-harmony/arkts/call/CallControlView.ets` | `CallControlHolder` + `buildCallControl` + `CallControlImpl`；读同一份 `panelData`（`mode` / `background` / `rows[].kind` / `items[].key\|icon\|label\|state\|showLabel\|arrow`），按 key 复用 cell、`update()` 用 `lastPanelData` 去重；底圆颜色走 `If` 分支常量色，布局 / chrome / 透明度 / 点按反馈全部同步赋值，不使用 `animateTo`（勘误：2026-12-09 删除 `signature` 与全部显式动画，见完成记录「并发 animateTo 打断透明度动画」） |
| `app-harmony/arkts/call/FloatBanner.ets` | `FloatBannerManager` 单例：`window.getLastWindow(ctx)` → `UIContext.getOverlayManager()` → `ComponentContent(wrapBuilder(buildFloatBanner))`；options 字段与 `constants/floatBanner.uts` 逐字段对齐，圆按钮与整条各自 `onClick`，依赖 ArkUI 点击手势子组件优先，不再调用 `stopPropagation`（`ClickEvent` 无此方法，2026-12-09 编译报错后删除） |
| `app-harmony/arkts/call/CallDeviceFeature.ets` | `media.createAVPlayer` + `fs.open` 的 `fd://` 放铃声，`vibrator.startVibration({type:'time'}, {usage:'unknown'})` 按 1.5s 周期震动；写法取自 `harmony/call` 与 `harmony/atomic_x` 已存在的实现 |
| `app-harmony/callcoreview.vue` / `callcontrolview.vue` | 与 `livecoreview.vue` / `svgaplayer.vue` 同构：`<native-view @init>` → `new CallCoreView / CallControlNativeView(element)` → `setCallbacks` → `mount` → `update`，`unmounted` 销毁 |
| `app-harmony/index.uts` | 新增两个桥接壳；5 个横幅函数接 `FloatBannerManager`；`getNavigationBarInset` 由 `getWindowAvoidArea(TYPE_NAVIGATION_INDICATOR)` 异步读取后缓存，`CallControlNativeView.mount()` 上报 `insetchange` |

明确降级与勘误：

- `startFloatView` 系列：鸿蒙不做系统级浮窗（需 `ohos.permission.SYSTEM_FLOAT_WINDOW`），且业务层已无调用方。`startFloatView` 明确回 `(-1, 'harmony float window unsupported')`，其余三个只维护监听引用，不再是「stub 未实现」。（勘误：2026-12-09 改为系统画中画，`startFloatView` / `stopFloatView` 走 `CallPipManager`，见完成记录「鸿蒙图标路径修复 + 悬浮窗改系统画中画」。再勘误：同日按用户决定鸿蒙先不支持悬浮窗，系统画中画尝试已下线，恢复明确降级，见最新完成记录。）
- `initCallEngine`：三端一致，通话引擎由 `CallModule.createModule` + 登录态就绪，不单独初始化；鸿蒙改为显式日志。
- 铃声主路径仍是 P5 的 `uni.createInnerAudioContext()`；`playCallRingtone` / `stopCallRingtone` 的 AVPlayer 实现只作为兼容调用方兜底，不改变现有铃声链路。「一点、已核实事实」里「三端空实现」的记录按此勘误。
- `warmUpCallDevice`：Android 的 `CallDeviceWarmUp` 实际只读取 `DeviceStore` / `CallStore` 触发懒加载，鸿蒙等价地取 `RoomStore.shared()` 单例。

仍未完成（转 P9 真机）：

- `getStaticResourcePath` 鸿蒙仍返回原路径，`file://` 前缀是否可加载 uni-app x 静态资源未验通，三端 native 图标可能为空。（勘误：2026-12-09 已确认原样返回必然加载失败，已改为拼应用资源绝对路径，待真机确认。）
- 音量 / 网络角标未渲染：Android 由 `CallStore` 状态流选图标，鸿蒙 `CallModule.stateChanged` 回包形态未确认，`volumeLevelIcons` / `networkQualityIcons` / `waitingAnimation` 目前只解析进 holder 备用。（勘误：2026-12-08 已在 `callview/CallStateStore.ets` + `CallParticipantView.ets` 中渲染，见完成记录「鸿蒙 callview 对齐」；本表 `CallRenderView.ets` / `CallControlView.ets` 两行的描述同样以该记录为准。）
- `win.getUIContext()`、`ComponentContent` / `OverlayManager` 的 API 可用性，以及 `CallModule.startRemoteView` 的鸿蒙参数（XComponent id 字符串）都需 HBuilderX 编译与真机确认。
- 原生横幅与面板的 rpx→vp 换算按 750rpx = 375vp 固定比例，非标准宽度设备需在真机调参。

### P5 模块基础件

已完成（未编译）。交付：`utils/` 11 个 `*.uts`、`Common/` 6 个组件（含各自独立 `.scss`）、`InputDialogSheet/locales/` 3 个词条文件；`CallKitConfig`、`Ringtone`、`static/` 在 P0 已落地。

**按目标端能力改写的部分：**

| 变化 | 原因 |
|---|---|
| `audioRoute.uts` 不再有设备列表：`devices` 固定为扬声器/听筒两个逻辑设备，切换只走 `setAudioRoute({ audioRoute })` | 目标端 `UseDeviceStateReturn` 没有 `speakerList`、`currentSpeaker`、`setCurrentSpeaker`，蓝牙与有线设备不可选 |
| `audioRoute.uts` 的关键字匹配从正则改为 `toLowerCase()` + `indexOf` | 避免依赖 UTS 正则对象行为 |
| `controlPanelMetrics.uts` 的底栏 inset 用 `getNavigationBarInset()` 与 `uni.getSystemInfoSync().safeAreaInsets?.bottom` 取大值 | 目标端没有 `utils/statusBar.uts` 的 `readBottomInset` |
| `icons.uts` 用 `getStaticResourcePath()` 把等待动画、音量图标、默认头像转成原生可读绝对路径 | 替代 `plus.io.convertLocalFileSystemURL`；`<image>` 仍用工程相对路径 |
| `avatarCache.uts` 缓存 `uni.downloadFile` 的 `tempFilePath`，不再二次转换 | 目标端未验证 `convert2AbsFullPath` 对临时文件是否必要 |
| `callLeaving.uts`、`avatarCache.uts`、`contactProfiles.uts` 去掉 `uni[KEY]` 全局挂载 | 改为模块级 `ref` / `Map` / `Set` 单例 |
| `contactProfiles.loadMissingProfiles(ids, onUpdate)` 的回调改为 `(() => void) \| null` | 与 P2 的「可选参数显式传 null」约定一致 |
| `CallKitBottomSheet` 用 CSS `transition` + 字符串 `:style` 实现滑入与遮罩渐变 | 源端用 `uni.requireNativePlugin('animation')`，这是 nvue/weex 能力，uvue 不支持；参照 `livekit-uvue/components/Common/Drawer` |
| `:style` 对象、`:class` 数组改成字符串 computed；`@tap` 改 `@click`；`v-show` 改 `v-if` | uvue 模板既有写法 |
| `InputDialogSheet` 的取消/确定走 `tt('call.sheetCancel')` / `tt('call.sheetConfirm')`，组件内 `registerComponentLocale` 注册 | 用户可见文案全部走 i18n |
| 组件样式独立 `.scss`，用 `<style lang="scss">` 内 `@import` 引入 | 对齐 `education-uvue` 已验证的写法；目标端 uvue 组件不使用 `scoped` |

验收：`Common` 组件能被一个空壳页面挂载并正常显示、关闭。当前只做了静态核对，未编译、未真机运行。

### P6 通话界面

已完成（未编译）。实际落法与相对源端的变化：

- 目录层级与源工程 `tuikit-call/components` 对齐：`components/CallView/` 下保留 `Bottom/`、`Top/`、`CallView/` 分组，总装在 `components/CallView/CallView/`；每个组件为 `index.uvue` + 独立 `index.scss`；有用户可见文案的组件各带 `locales/{zh-CN.uts,en.uts,index.uts}`，setup 内 `registerLocale` 注册。
- `CallRenderView` 继续包装 `<call-core-view>`；头像映射改用 `UTSJSONObject`，iOS 与 Android 的 String prop 统一由上层 `JSON.stringify` 后传入，头像下载改串行 async/await 加 token 防迟到回调。
- `CallControlPanel` 只组装 `panelData`（JSON 字符串）并分发 `buttontap` / `surfacetap` / `insetchange`。iOS 原生回包是 `Map{detail:Map{key/bottom}}`、Android 是直接 string/Float，业务层统一按「数字 / 字符串 / JSON 归一化」解析，逐条真机核对留 P9。
- `IncomingRingingView` 的头像脉冲从 `uni.requireNativePlugin('animation')` 改为 CSS `transition` + `setInterval`，与 P5 的 `CallKitBottomSheet` 同一套做法。
- `InviteMemberSheet` 用 P3 的强类型联系人/群成员列表；`shallowRef<any>`、`Record`、正则分隔与 `deep watch` 改为 `ref` + `Map` + 字符串分隔 + 显式刷新；模板动态 class 全部改为脚本内生成的字符串字段，`:lines="1"` 改 CSS 省略号。
- `ActiveCallView` 首版不含 AI 字幕视图（决策 2 / P10），保留渲染层、去电浮层、顶栏、控制面板、音频路由气泡、邀请面板、沉浸态与成员加入提示；字幕视图与 `toggle-captions` 接线已在 P10 补齐。
- `CallView` 总装按 `selfInfo.status` 切来电/通话中；悬浮窗最小化保持「先退页再起窗」，目标端 `startFloatWindow` 的 callback 必填，`uni.$lastPage` 的回退页由 P8 导航单例补齐，当前只 `navigateBack`。
- 为解锁来电控件与控制面板，`components/CallLauncher.uts` 曾先落最小动作版（接听 / 拒绝 / 挂断防重），P7 已补齐 watcher、铃声、横幅、悬浮窗与前后台编排。

验收：静态核对完成（相对/别名 import 全部可解析、图标与常量名齐备），未编译、未真机运行。三屏切换仍待 P7 页面入口与 P9 假数据页验证。

### P7 启动器与通话页

已完成（未编译）。实际落法与相对源端的变化：

- `components/CallLauncher.uts` 从最小动作版扩成完整编排：`startWatchingCall()` 单次注册 `activeCall` / `selfInfo` watcher、`onAppShow` / `onAppHide` 前后台标记、悬浮窗点击回页、`onCallEnded` 结束 Toast 与设备释放；`updatePageByCallState()` 按去电 / 来电 / 已接通三态驱动跳页、铃声、摄像头、麦克风、默认音频路由与前台服务。分段延时任务带 `callId|status` 快照，忽略迟到回调。
- 来电横幅沿用 P4 三端 native 桥接（`showFloatBanner` / `hideFloatBanner` / `addFloatBannerClickListener` / `addFloatBannerActionListener` / `removeFloatBannerListeners`），保留 800ms 资料等待、一次性定稿、点击展开与接听/拒绝动作；`options` 字段与 `FloatBannerManager.kt` 一致。图标与默认头像直接用 `getCallIconPath()` / `getDefaultAvatarPath()` 的本地绝对路径，不再二次 `getStaticResourcePath`。
- `uni[TUICALLKIT_KEY]` 与 `uni.$lastPage` 改为模块级单例/字段；`page.$page.fullPath` 改为 `UniPage.route`；页面侧通知权限用 `ensureAndroidPermission('android.permission.POST_NOTIFICATIONS')`，调用方不再判断系统版本。
- `pages/call/index.uvue` + 独立 `index.scss`：只做 `CallView` 组装与页面生命周期，`onShow` 应用横竖屏并常亮、`onHide` / `onUnload` 还原、`onBackPress` 拦截物理返回；横竖屏用 `UniPage.setPageStyle({ pageOrientation })`，鸿蒙 VDOM 不支持时静默跳过。
- `pages.json` 注册 `uni_modules/callkit-uvue/pages/call/index`（`navigationStyle: custom`、`disableSwipeBack: true`、`pageOrientation: auto`）。
- AI 字幕的 `useTranscription()` watcher 按决策 2 排到 P10，P7 首版启动器不引用字幕模块；P10 已在 `startWatchingCall()` 补上 `enableAITranscriber|callId|status` watch。

已接：`startWatchingCall()` 由 P8-1 的 `App.uvue onLaunch` 启动，`useTUICallKit()` 对外 facade 同阶段补齐。验收（两账号真机互拨）需 P8 + P9 才能执行，当前只做静态核对：import 全部可解析、`pages.json` 合法、无注释、lint 无新增错误。

### P8 宿主入口页与选人

P8-1 已完成（未编译）。实际落法与相对源端的变化：

- 新增 `TUICallKit.uts` 承载源 `TUICallKit.ts` 的 `TUICallKitImpl` / `useTUICallKit` / `CompletionHandler`；`index.uts` 保持纯 re-export。`uni[TUICALLKIT_KEY]` 改为模块级 `tuicallkitInstance` 单例。
- 对外 12 个方法保持源端名字与参数顺序：`setSelfInfo`、`startCalls`、`calls`、`join`、`setCallingBell`、`enableMuteMode`、`enableFloatWindow`、`enableVirtualBackground`、`enableIncomingBanner`、`enableAITranscriber`、`callHiddenApi`、`callExperimentalAPI`。源端 `setScreenOrientation` 因全仓无调用方，已于本轮删除。`params?: any` 收敛为 `CallParams | null`，options 用 `CallsOptions` / `JoinOptions` / `SetSelfInfoOptions` 强类型构造。
- `callHiddenApi` 直接 import `hybirdCallExperimentalAPI`，用 `CallExperimentalAPIOptions` 构造，去掉源端的 `// @ts-ignore` 与 `declare const uni: any`。
- 源端在 `useTUICallKit()` 首次实例化时启动 watcher，目标端改为 `App.uvue onLaunch` 单点调用 `useCallLauncher().startWatchingCall()`；facade 不再触发，避免宿主页面首次调用时把 watcher 绑进页面 effect scope 后被销毁。
- `App.uvue` 用显式 `@/uni_modules/callkit-uvue/index.uts` 导入启动器：模块声明是 `component-uts`，包根路径留给 utssdk 插件解析，目标工程其余 import 也都写全 `.uts` 路径。
- `setSelfInfo` 成功后沿用源端的乐观更新，写回 `useLoginState().loginUserInfo`。
- `onAppShow` / `onAppHide` 在 App 级 `onLaunch` 回调里注册，前后台标记是否随应用存活待 P9 真机核对。

P8-2 已完成（未编译）。宿主侧落在 `hbuilder_uniappX/pages/call/`，与模块内 `uni_modules/callkit-uvue/pages/call/index.uvue`（通话页）是两个不同页面：

- `index.uvue` + `call.scss`：拨打入口，注册 `call.*` 词条，编排权限申请、设备预热、`setCallFramework(14)`、`calls()`；画质与实时字幕开关、防重和错误 Toast 保持源端顺序。
- `locales/{zh-CN,en,index}.uts`：源端 77 条词条逐条迁为 `Map<string, string>`，中英 key 完全一致。
- `composables/callEntryState.uts`：`Media`、`RESOLUTION_OPTIONS`、`MAX_CALLEE_IDS`、ID 解析/合并纯函数；正则分隔改 `split/join`，`Set` 改 `Map`；新增 `FRIEND_PICKER_CONFIRM_EVENT` 和选人页跨页状态。
- `composables/callSettingsStore.uts`：五个设置项改为分键 storage（不解析对象返回值），`callParams()` 返回强类型 `CallParams`；`isValidRoomID` / `isValidNickname` 保留正则 `test`。
- `CalleeInput` 草稿改为显式双向绑定（`:draft` + `@update:draft`），去掉 `defineExpose({ flush })` 与父页面的组件 ref；父页面在拨号、跳选人页前统一调 `commitDraft()`。
- `SegmentControl` / `FriendSearchBar`：动态 class 全部改为脚本生成的字符串 computed；搜索图标走 `getCallIconPath('search', false)`。
- 源端 `navigateTo({ events, success: res.eventChannel })` 改为模块级选人状态（去程）+ `uni.$on(FRIEND_PICKER_CONFIRM_EVENT)`（回程），在 `onLoad` 订阅、`onUnload` 释放。
- 面板滚动改 `<scroll-view scroll-y>`；底部安全区从 `env(safe-area-inset-bottom)` 改为脚本读 `safeAreaInsets` 拼字符串 `:style`；`.toggle-on .toggle-knob` 后代选择器改 `.toggle-knob-on`。
- `VideoQuality` 枚举值用 `as number` 落到 `ResolutionOption.videoQuality`，与 `updateVideoQuality({ quality })` 的 number 参数对齐。

P8-3 已完成（未编译）：

- `friendPicker/index.uvue` + `index.scss`：自定义导航栏、搜索栏、好友列表与搜索结果、选中上限与空态；`useContactState('tuicallkit-friend-picker')` 取 P3 联系人层，`onLoad` 用 `consumeFriendPickerSelection()` 拿初始选中，确认时 `uni.$emit(FRIEND_PICKER_CONFIRM_EVENT, ids)` 后返回。
- 列表行改为脚本生成的 `FriendRow`（名称、头像、副标题、行 class、勾选 class），模板只渲染字段；`ContactInfo` 的 `filter/map/find/concat` 改为 for 循环，选中项保持置顶。
- `settings/index.uvue` + `index.scss`：四个分组、高级折叠、五个开关、四处文本编辑共用 `InputDialogSheet`；`profileTick` 强制刷新去掉，改用 `useLoginState().loginUserInfo` 响应式 ref（`setSelfInfo` 成功后 facade 会写回）。
- `AvatarPickerSheet` / `RingtonePickerSheet`：`v-show` → `v-if`，`grid` → `flex-wrap` + `width: 25%`，`vh` → 固定高度，后代选择器 → `.toggle-knob-on` 一类独立 class；24 个头像 URL 在脚本生成，选中态走行模型。
- 两处抽屉的 `applied` emit 保留，父页面不再需要额外刷新回调。

P8-4 已完成（未编译）：

- `pages.json` 注册 `pages/call/index`、`pages/call/friendPicker/index`、`pages/call/settings/index`；入口页与设置页沿用源端默认导航栏（`onLoad` 用 i18n 覆写标题），选人页 `navigationStyle: custom` 自绘导航栏。
- `pages/index/home-config.uts` 的 `call` 卡片 `route` 填 `/pages/call/index`、`enabled` 改 `true`，首页点击可进入拨打入口。

整阶段验收：静态核对完成（13 个宿主 UTS/UVUE 文件 import 全部可解析、`pages.json` 合法且四个宿主页文件齐备、77 条中英词条一致并覆盖全部 `call.*` 引用、无新增注释、lint 仅剩既有 `package.json` schema 网络警告），未编译、未真机运行。功能链路（首页点通话 → 选人或手输 userID → 发起 → 对端响铃；通话中打开邀请成员并选中联系人）待 P9 两账号真机互拨验证。

### P10 AI 字幕（依赖决策 2）

已完成（未编译）。实际落法与相对源端的变化：

- SDK 层新增 `tuikit-atomicx-uvue/types/ai/aiTranscriber.uts` 与 `state/ai/AITranscriberState.uts`：走 `AITranscriberModule` 的 `createModule` / `startTranscription` / `stopTranscription` / `stateChanged` / `queryState`；按 `roomID` 建实例，用模块级 `Map` 替代 `uni[__TUIKIT_AI_TRANSCRIBER_STATE__]`，`realtimeMessageList` 用 `mergeListByModifyType` 增量合并。
- 三个字符串枚举改为 UTS 字符串常量 + `type` 别名；`TranscriberMessage.translationTexts` 由 `Record` 改 `UTSJSONObject`，UI 用 `getString(targetLanguage)` 取译文；`Object.values` / `Object.keys` 遍历全部去掉。
- `useTranscription.uts` 用 `CallKitConfig.setAITranscriberEnabled` 控制开关，偏好持久化由单个对象改为四个分键 storage；`startOrStopTranscription()` 在接通且开启时起转写，关闭或离场时停止，启动失败回退关闭开关。
- `CallLauncher.startWatchingCall()` 增加 `enableAITranscriber|callId|status` watch；`CallControlPanel` 的 `captionsOn` 由固定 `false` 改为跟随配置；`ActiveCallView` 注册 `call.cc*` 词条并挂上 `TranscriptView`、`TranscriptionSettingsSheet`、`LanguagePickerSheet`，接通 `toggle-captions` / `open-settings` / `pick-language`。
- 四个面板复用 P5 的 `CallKitBottomSheet`，header 内联不使用具名插槽；原生 `<switch>` 改自定义 toggle；`:style` 对象与 `lines="1"` 改为字符串 computed 与 CSS 省略号；退场的绝对定位简化为透明度淡出。
- 词条合并到 `components/AITranscriber/locales/{zh-CN,en,index}.uts`（16 条中英一致），由 `ActiveCallView` 用 `registerLocale` 注册。

验收：静态核对完成（14 个 P10 相关 UTS/UVUE 文件 import 全部可解析、16 条中英词条一致且覆盖全部 `call.cc*` 引用、无注释、lint 无新增错误），未编译、未真机运行。实时转写显示待 P9 两账号真机互拨验证，重点核对 `AITranscriberModule.stateChanged` 的 property 回包形态与鸿蒙端能力。

### P9 验证与文档

三端并行，所以验证也三端并行，不再有「后面再验」的平台。

验证清单，逐条真机记录：

| 项 | Android | iOS | 鸿蒙 |
|---|---|---|---|
| 语音呼叫 → 接通 → 挂断 | | | |
| 视频呼叫，本地与远端画面 | | | |
| 来电响铃、震动、原生横幅滑入与接拒接 | | | |
| 麦克风静音、摄像头开关 | | | |
| 音频路由切换（听筒 / 扬声器 / 蓝牙） | | | |
| 前后台切换，浮窗 | | | |
| 多人通话布局 | | | |
| 选人与邀请成员 | | | |
| 权限拒绝与去设置引导 | | | |
| 通话结束原因提示 | | | |

- 鸿蒙铃声、震动、横幅、控制面板与视频渲染均已有 ArkTS 实现，但全部未经真机验证；首要核对项是 `getStaticResourcePath` 的图标路径协议、`CallModule.startRemoteView` 的 XComponent id 绑定，以及 `UIContext.getOverlayManager()` 的可用性，不能记为「通过」。
- 回填 `FILE_MAP.md` 每个文件的「状态」。
- 本文件「完成记录」按时间倒序追加。

## 五、风险

| 风险 | 应对 |
|---|---|
| `CallState` 依赖桥接层返回的 JSON，UTS 无 `any`，payload 结构不清楚 | P1 先从源端 `normalize*` 函数反推字段，逐字段建类型；拿不准的字段先给默认值并记 TODO |
| `CallLauncher` 依赖 `getCurrentPages`、路由动画、事件通道 | P0 先做可行性验证，不通就改「状态驱动 + 单页路由」的简化方案 |
| `.nvue` 的样式默认值、`scoped` 深度选择器在 uvue 下行为不同 | 逐组件核对，不批量改；出现选择器不生效就改扁平 class |
| 鸿蒙 `getStaticResourcePath` 未验通，native 图标可能全空 | P4 的 ArkTS 视图已统一用 `normalizeImageSource`；P9 真机先验路径协议，再决定是否补 `UTSHarmony` 资源转换 |
| 决策 3 把联系人层拉进范围，`ContactState` + `GroupMemberState` 约 36KB | 独立成 P3，界面工作不再被它阻塞；若排期紧张，这里是最先可重新讨论的取舍点 |
| 决策 7 改为三端全 native，仍是三份实现，会漂移 | `panelData` 与横幅 options 字段收敛到 `constants/` 各一份描述；新增按钮或横幅字段必须三端同改，改完在真机对照一次 |
| 鸿蒙 native 无源参考，与另两端可能漂移（音量/网络角标、图标协议、浮窗降级） | P4 已落横幅、控制面板、渲染、铃声震动四块 ArkTS；剩余差异逐条记在「P4 鸿蒙 ArkTS 落地」，P9 单独验 |
| 三端并行会拉长同时打开的工作面 | 按 P0 → P1 → P2 串行打完公共地基，P4 起才真正并行；单个平台卡住不影响其他平台推进 |
| 鸿蒙 ArkTS 原生视图里多个 `animateTo` 并发会互相打断属性动画，把透明度 / 颜色卡在中间值 | `CallControlView.ets` 已改为纯同步状态驱动；要恢复过渡动画前必须收敛为单一动画作用域，详见完成记录「按钮颜色不恢复」 |

## 六、完成记录

最新在上。

### 2026-12-16 静音角标改白 + 多人控制栏常驻背景（未编译、未真机）

- 需求（用户）：按 `uikit_interaction_design/call/mobile/general/index.html` 最新稿对齐两处——① 麦克风静音的 icon 是白色；② 多人通话底部栏首次进入就有背景色。
- 设计稿依据（`styles/call-general.css`，提交 `c47f48b`「Call 交互更新」）：① `.g-cell-mic { color: #fff }`，注释由「左下角红色 micOff」改为「左下角白色 micOff」；`docs/flow-design.md` §481 / §518 / §516 同步写「白色 `micOff`」，`.g-mini-mic` / `.callee-mini-mic`（1V1 视频小窗）仍是 `var(--red)`。② 上一版靠 G2 `data-barbg="on"` 开关，该提交删掉开关改成 `#g3[data-party="multi"]:not(.immersive) .g-controls` 无条件 `rgba(255,255,255,.10)` + `backdrop-filter: blur(20px)` + 顶角 22px，沉浸态折叠条同款。
- 改动 1（角标颜色）：`static/icons/badge_mute.png` 由红色（`#F05050`）改为白色（`#F0F0F0`，与本目录 `mic.png` / `camoff.png` 等白色图标同色），只改色彩通道、alpha 原样保留，几何不变。该图标唯一消费方是 `utils/icons.uts::getVolumeLevelIcons()` 的 `Mute`，三端渲染层（`CallParticipantView.kt` / `.swift` / `.ets`）都只在 `isGridCell` 下显示，因此只影响多人宫格按人静音角标；1V1 小窗角标本端尚未实现，不涉及。
- 改动 2（常驻背景）：`ActiveCallView/index.uvue` 的 `:background` 由 `barBgLatched` 改为 `isMulti`，并删除 `barBgLatched` 这个 ref 与三处写入（`toggleImmersive` 进清屏、`isZoomed` 自动进清屏、`callId` 清空复位）。背景由 native 绘制（Android `0x14FFFFFF` + 顶角 44rpx、iOS `UIColor(white:1, alpha:0.08)`、鸿蒙 `COLOR_PANEL`），展开态与沉浸态折叠条共用同一条 `background`；退出通话时 `panelData` 仍由 `useLastValueWhileLeaving` 保持上一帧，不会在退场动画中掉背景。设计稿另有 `blur(20px)` 毛玻璃，三端 native 仍为纯半透明色，未引入实时模糊。
- 范围与验证：`static/icons/badge_mute.png`、`components/CallView/CallView/ActiveCallView/index.uvue`、`FILE_MAP.md` 第 133 行与第 7 节、本文档；`ReadLints` 对改动源文件 0 诊断，`git diff --check` 通过。**未编译、未生成 HBuilderX 资源、未装机、未真机验证**；`unpackage/` 下 `badge_mute.png` 的旧红图由 HBuilderX 重新运行时覆盖。
- 需真机确认：① 三端多人宫格里关麦的人左下角是白色 mic 斜杠角标，红色不再出现，浅色画面上仍能辨认；② 开启实时字幕不影响角标位置；③ 多人通话首次进入（展开态）底部栏就有半透明底 + 顶角圆角，单人 1V1 底部栏仍是透明；④ 多人进清屏（折叠条）背景与展开态一致，退出清屏不闪；⑤ 挂断退场期间背景不消失、下一条通话不被上一条的 latched 状态带走。

### 2026-12-10 Android 后台点浮窗回通话页再最小化落白屏（UTS 插件 Kotlin 已离线编译，未真机）

- 现象（用户）：安卓全屏通话直接切后台出悬浮窗，点击浮窗回到通话页，再点通话页的悬浮窗按钮，回到的是白屏页面。
- 真机日志（`19:51:37`—`19:51:59`，`/tmp/cb-repro3.log` 的 main buffer + `/tmp/cb-events3.log` 的 events buffer）：`19:51:38.500` 按 Home，`19:51:39.945` `wm_finish_activity ... UniPageActivity, app-request` 说明后台 `navigateBack` 生效；`19:51:40.685` `START u0 {flg=0x10020000 cmp=...UniPageActivity}` **无 `(has extras)`**，紧接 `19:51:40.688 bringingFoundTaskToFront` 与 `wm_create_activity` 114090644；`19:51:40.863` `START ... UniPageActivity (has extras)` 才是恢复正常通话页（69816999）；`19:51:42.305` `wm_finish_activity` 69816999 后露出 114090644 即白屏；`19:51:57.874` `Call float window stopped`、`19:51:59.210` 空白页被销毁。
- 根因：`utssdk/app-android/kotlin/FloatViewManager.kt::bringUniAppToForeground` 原来用 `Intent(context, UTSAndroid.getUniActivity().javaClass)` + `FLAG_ACTIVITY_NEW_TASK | FLAG_ACTIVITY_REORDER_TO_FRONT`（即日志里的 `0x10020000`）显式启动当前 uni Activity 类。这个 Intent 不带页面 ID extras，命中已有实例时表现为 `START_TASK_TO_FRONT`（旧日志 `16:44:41.242 result = 2`，不新建），未命中时新建一个没有内容的 `UniPageActivity`。`CallLauncher.uts::ensurePageStack` 只判 `getCurrentPages().length > 0`，看不到也清不掉 native 插入的空白 Activity；`restoreCallPageFromFloatWindow` 用 `navigateTo(CALL_PAGE)` 把通话页压在它上面；`leaveCallPageForFloatWindow` 前台分支的 `navigateBack` 正好把它露出来。命中与否取决于当时 `getUniActivity()` 返回哪一类页面，所以是间歇复现。
- 勘误：此前依据旧日志 `START_TASK_TO_FRONT` 判定的「`bringUniAppToForeground` 不新建 Activity」不成立，只覆盖 `REORDER_TO_FRONT` 命中的分支。
- 修复：`bringUniAppToForeground` 改为 `ActivityManager.getAppTasks()` 按 `baseIntent.component.packageName` 找本包 task 后调 `AppTask.moveToFront()`，找不到再退回列表首项，均无则打 `No app task found to bring to foreground`；删除 `UTSAndroid.getUniActivity()` 显式启动与 `io.dcloud.PandoraEntry` 降级分支。`stopFloatView` 的 `dismiss()`、`isAppInForeground` 判定与 callback 时序不变；JS 页面栈逻辑不动，避免破坏「精确上一页」与前台点浮窗先恢复页面再停浮窗的闪帧收敛。
- 范围与验证：`FloatViewManager.kt` 源码、`unpackage/resources`、`unpackage/dist/build`、`app_project/uts-tuikit-atomic-next` 四份 Kotlin 副本哈希一致（`2faf89e4...`）；`./gradlew :uts-tuikit-atomic-next:compileDebugKotlin --offline` 与 `--rerun-tasks` 均 **BUILD SUCCESSFUL**，本次改动文件无编译告警（仅有既有的其他文件弃用警告）；`git diff --check`、`ReadLints` 0 诊断通过。**未重新生成 HBuilderX 资源、未装机、未真机验证**。
- 需真机确认：① 上述复现路径再点悬浮窗按钮落到精确的上一页而非白屏；② 后台点浮窗仍能把应用拉回前台，且 `START` 中不再出现无 `(has extras)` 的本包 `UniPageActivity`；③ 精确上一页、应用内点浮窗不闪、挂断 / 状态 `none` 时不把应用拉回前台不回归。

### 2026-12-10 Android 邀请成员拒绝 / 挂断后回到「等待中」（UTS 插件 Kotlin 已离线编译，未真机）

- 现象（用户）：安卓多人通话里邀请的人挂断或拒绝后，通话界面这个人的状态回到「等待中」，iOS 不会。
- 根因：`CallGridView.kt` 的 `buildParticipantPairs()` 把 `inviterId + inviteeIds`（通话级邀请名单，拒绝/挂断后不缩小）与 `allParticipants` 每次合并：成员表里 `status == None` 且在名单中的人强制升级为 `Waiting`，名单里不在成员表的人再补一条 `(id, Waiting)`；`CallGridView.kt:88-101` 还同时订阅 `allParticipants` 与 `activeCall`，每次邀请名单变化都会重跑合并。`CallParticipantView.kt` 的 `resolvedParticipantStatus()` 在自己的成员观察者里做了同样的 `None → Waiting` 升级。`setParticipantStatus()` → `updateLoadingView()` 在 `Waiting` 时显示等待动画、`isPendingInvitee()` 同条件隐藏昵称。iOS `CallGridView.swift:91-95` 只订阅 `allParticipants`，`seedParticipants()` 仅在成员表为空时用邀请名单播种一次，`CallParticipantView.swift::updateParticipantInfo()` 原样赋 `status`；鸿蒙 `CallRenderView.ets:246-250` 也是「成员表非空用成员表，否则 `seedPairs()`」。
- 修复（只改 Android 两份 Kotlin）：`buildParticipantPairs()` 改为成员表非空时只按 `allParticipants` 取 `(id, status)`（保留 self 缺失时按 `selfInfo.status` 补齐的既有兜底），仅成员表为空时按邀请名单播种 `Waiting`；`onAttachedToWindow()` 去掉 `activeCall.collect` 的重排触发；`CallParticipantView.kt` 删掉 `resolvedParticipantStatus()`，`updateParticipantInfo()` 原样赋 `participant.status`。`isPendingInvitee()` 的昵称规则、`buildOrderedIds()` 的 `None` 过滤与格子动画逻辑均未动。
- 范围与验证：源码、`unpackage/resources`、`unpackage/dist/build`、`app_project/uts-tuikit-atomic-next` 四份 Kotlin 副本哈希一致；`./gradlew :uts-tuikit-atomic-next:compileDebugKotlin --offline` **BUILD SUCCESSFUL**（仅既有 `Movie` 弃用警告）、`git diff --check` 通过。iOS / 鸿蒙不改；**未生成 HBuilderX 资源、未装机、未真机验证**。
- 需真机确认：① Android 邀请成员拒绝 / 挂断后格子消失或按引擎终态显示，不再出现等待动画与三点；② 发起通话时被叫的 ringing 态、通话中「+」邀请的 pending 态（头像 + 三点、无昵称）仍正常；③ 成员表未就绪时的启动期播种仍能显示待接听格子；④ 邀请新成员时已拒绝的人不被复活；⑤ 与 iOS / 鸿蒙同场景表现一致。

### 2026-12-10 1V1 通话中邀请第三人被拒后被叫回落 1V1 UI（未复编、未真机）

- 现象（用户）：先发起 1V1，通话中邀请其他人，该人拒绝后，被叫的 UI 变成 1V1、主叫仍是群通话 UI。
- 根因：`utils/callMultiMode.uts` 迁移时丢了源端 `tuikit-call/utils/callMultiMode.ts` 的按 `callId` 粘滞 latch，退化成 `allParticipants.length > 2` 的实时人数判定。第三人拒绝后成员数退回 2，`ActiveCallView/CallRenderView/index.uvue:48` 把 `layoutTemplate` 从 `Grid` 下发成 `Float`，`callcoreview.vue` 的 watcher 直接调 `$el.setLayoutTemplate`；控制面板、顶栏、字幕等也都由 `isMulti` 同步切回 1V1 形态。native 侧 `CallRenderView.kt:274` / `CallRenderView.swift:257` / `CallRenderView.ets:1087` 的 Float 拦截按通话身份（`inviteeIds > 1` / `chatGroupId`）判定，主叫的 `inviteeIds` 仍为 2 所以被拦住，被叫侧不成立于是 Grid→Float；`subscribeTemplateSwitch` 的 sticky Grid 保护只覆盖 `activeCall` 流路径，属性下发绕过它。
- 修复（只改 `utils/callMultiMode.uts` 一个源文件）：恢复源端口径，模块级 `latchedCallId` / `latchedMultiCall`，`readMultiCall()` 在 `chatGroupId` 非空、`inviteeIds.length > 1` 或 `allParticipants.length > 2` 任一命中时置位，`callId` 清空或变化才复位；`useIsMultiCall()` 返回 computed，`isMultiCall()` 供 `CallLauncher` 的 PiP 编排直接读。JS 层不再下发 `Float`，两端渲染层与控制面板一起保持群通话形态；native 三端判据与既有 sticky 保护不动。
- 范围与验证：源文件 + `FILE_MAP.md` 第 166 行 + 本文档；`git diff --check` 通过、`ReadLints` 无诊断。按用户此前「不用编译 / 我自己验证」的口径，**未编译、未生成 HBuilderX 资源、未装机、未真机验证**；本机无 `typescript` 模块，未做 UTS 语法解析。
- 需真机确认：① 1V1 邀请第三人、对方拒绝后主叫与被叫都保持群通话 UI（宫格、控制面板、顶栏）；② 通话结束再发起新的 1V1，两端都回到 1V1；③ 直接发起的多人群通话不变；④ 前后台画中画选人与应用内悬浮窗切换不受影响。

### 2026-12-10 禁止摄像头 / 麦克风权限后的策略对齐原生（未复编）

- 需求（用户）：在系统里禁止摄像头与麦克风权限之后，后续策略与原生对齐。
- 对照事实：`android/call/CODE_MAP.md:67` 与 `CallKitPermission.kt` / iOS `CallKitPermission.swift`、`TUICallKit.calls()` / `TUICallKit.swift::calls()` 描述原生策略：主叫 `calls` 先 `ensure`（语音只要麦克风，视频加摄像头），未询问的先弹系统授权、全部授权才发起；缺失则 `-1101 permission denied` 且不拉通话页，检查中重复发起 `-1102 permission request in progress`；**首次系统授权被拒不叠加设置引导**，只有「之前已请求过且仍缺失」的权限才弹；弹窗按 麦克风→摄像头 单项依次弹，同一 session 每项最多一次、`reset(session)` 在通话结束清理，「取消」不续弹、「去设置」才继续；被叫在 `acceptIncoming` 检查、无权限先拒接再弹窗；`join` 不拦截。另 `CallActivity.onUserLeaveHint`（CODE_MAP:60）在无麦克风权限（视频还要摄像头）时不自动最小化，通话中点设备按钮被拒走 toast。
- 本端原有差异：每次缺失都用一条合并文案弹「去开启/以后再说」；不区分首次与再次拒绝；无 session 去重、无在途守卫；`clearPermissionCache()` 为空；`onAppHide` 自动最小化只判断开关 / callId / 状态 / 通话页 / 悬浮窗活跃，无音视频权限守卫（此前已记为已知差异）；`openCallCamera` / `openCallMicrophone` 失败只复位标记，无权限 toast。
- 修复：`utils/permission.uts` 增 `hasRequestedPermission` / `markPermissionRequested`（对齐原生 SharedPreferences `tuicallkit_permission_requested`，键前缀同名）；`utils/callPermission.uts` 增 `checkCallPermissionsDetailed()` 返回 `missing` 与 `preDenied`，Android 在发起系统授权前读标记、仅对「此前已请求且仍被拒」的项入 `preDenied`，iOS 用 `isMediaPermissionDenied`（`denied` 即之前已拒绝、`not determined` 交 SDK 触发）；`checkCallPermissionWithDialog()` 加在途守卫（对应 -1102）、session 去重、按 麦克风→摄像头 依次单项弹窗且取消即 break；`clearPermissionCache()` 改为清 session 记录并在 `CallLauncher.receiveCallEnded()` 调用（对应 `reset(session)`）。`components/CallLauncher.uts::onAppHide` 自动最小化补 `hasCallMediaPermission()`（麦克风必备、视频另查摄像头）；`openCallCamera` / `openCallMicrophone` 失败且 `isMediaPermissionDenied` 时新增 `cp.cameraRequired` / `cp.microphoneRequired` i18n toast。呼叫口 `pages/call/index.uvue` 无需改动（`session` 参数有默认值）。
- 未覆盖（与原生仍有差异，需另行决定）：被叫 `acceptIncoming()` 的权限拦截与「无权限先拒接再弹窗」——原生用 generation 过滤迟到回调，本端接听锁是 1500ms 定时器，系统授权框可能超过该时长，贸然改会动接听时序；原生 `CallKitPermissionDialog` 的独立 UIWindow / DecorView 视觉与品牌色高亮，本端仍用 `uni.showModal`；`join` 与通话中点设备按钮仍由 `DeviceState.ensureMediaPermission` + fail 回调兜底。
- 范围：只改 `utils/permission.uts`、`utils/callPermission.uts`、`components/CallLauncher.uts` 三个源文件与 `FILE_MAP.md` 第 48 行、本文档；UTS 语法解析 0 诊断、lint 0 诊断、`git diff --check` 通过。**未复编、未真机验证**；本地打包资源仍停在 17:05，需重新生成后装机。
- 需真机确认：① Android 首次拒绝只弹系统框、不再叠加设置引导，再次发起才对每项依次弹单项引导且取消不续弹；② 同一通内重复发起不重复弹；③ 通话结束后 session 记录清理，下一通重新按首次/再次判定；④ 禁止麦克风（视频另禁摄像头）后按 Home 不自动最小化；⑤ 通话中点设备按钮被拒出现权限 toast；⑥ iOS 首次授权由 SDK 触发、已知 denied 才弹设置引导。

### 2026-12-10 Android 远端流换绑对齐 iOS 绑定表（UTS 插件 Kotlin 已离线编译，未真机）

- 需求（用户确认）：多人通话从应用内悬浮窗回通话页时 Android 渲染远端流会闪一下、iOS 不会，按 iOS 实现对齐。
- 根因：`CallParticipantView.kt` 每次 attach 都 `nativeViewToPointer` 取新指针并 `CallModule.startRemoteView`，detach 时释放 JNI GlobalRef；`markAllParticipantViewsReparenting()` 只能免掉 `stopRemoteView`，免不掉重新 start。`CallRenderView.kt` 的 `initView()` / `setLayoutTemplateInternal()` 拆除视图前也未打标。iOS 侧有 `CallRemoteViewBindings`（`CallModule.updateRemoteView` 只换渲染目标不丢订阅 + stop owner 守卫）。本机 `atomicengine-release.aar` 的 `libatomicengine.so` 字符串表在 `call_module.cc` 附近有 `updateRemoteView` / `BindRemoteView` / `MoveStreamToView`，但 Android 插件此前完全没用这条通道。
- 实现（不新增源码文件）：`kotlin/call/callview/CallParticipantView.kt` 末尾新增 `object CallRemoteViewBindings`，维护 `userId → TUIVideoView 指针`：`start()` 首次发 `CallModule.startRemoteView`、指针变化发 `CallModule.updateRemoteView`、同指针不发；`stop(userId, ownerViewPointer)` 只在指针仍是自己时才发 `CallModule.stopRemoteView`，并记 `stopRemoteView skipped`；`syncCallId()` 在 `CallStore.observerState.activeCall.value.callId` 变化时清表（对齐 iOS `CallStateStore.handleCallStateChanged()`），换通后重新走 start。原 `onDetachedFromWindow()` 的 stop 改为带 owner 的 `stop()`，`startRemoteView()` 收敛为一次 `start()`。`kotlin/call/CallRenderView.kt` 在 `initView()` 与 `setLayoutTemplateInternal()` 的 `removeAllViews()` 前先 `markParticipantViewsReparenting()`，让模板切换也走换绑。
- 未采用回调兜底：初版用 `EngineBridge.invokeWithResultHandler` 在 `updateRemoteView` 失败时回落 `startRemoteView`，离线编译报 `Unresolved reference 'invokeWithResultHandler'`（该重载在 UTS 插件的 Kotlin 编译类路径上不可见），改为与 iOS 一致的 `EngineBridge.invoke(api, params)`，由真机日志判断是否可达。
- 范围：源码、`unpackage/resources/app-android` 打包资源副本、`app_project/uts-tuikit-atomic-next` 编译副本三处哈希一致；`FILE_MAP.md` 第 52 行同步补记。`./gradlew :uts-tuikit-atomic-next:compileDebugKotlin --offline` **BUILD SUCCESSFUL**（仅既有 `Movie` 弃用警告）；未重新生成 HBuilderX 资源、未装机、未真机验证。
- 需真机确认：① 从浮窗回通话页日志出现 `updateRemoteView userId=...`（`OnCall api=updateRemoteView`）且不再对 4 路 `startRemoteView`、无黑帧；② 若引擎回 `api=updateRemoteView` 不支持，日志会显示失败/无效果，需要回落方案；③ 换通、通话结束、成员离开后 `bindings cleared callId=` 生效，无残留画面；④ 模板切换 / 大小窗互换 / 悬浮窗说话人切换不再黑闪；⑤ iOS 侧行为不变。

### 2026-12-10 Android 应用内悬浮窗关闭侧闪帧收敛（未复编）

- 现象：应用内悬浮窗开启与关闭都会闪一下。
- 日志证据（`/tmp/cb-repro2.log`，17:12 安装包）：关闭侧 `17:25:39.832 onFloatWindowClick` → `39.874 Call float window stopped` → `40.625` 恢复后的通话页才对 4 个用户逐一 `startRemoteView`，约 0.75s 没有渲染宿主。开启侧 `17:24:54.783 startFloatView invoked` → `54.811` 浮窗 Pip 单个 `startRemoteView userId=0812` → `54.998` 通话页 5 个 `TXCloudVideoView onDetachedFromWindow` 与 `CallRenderView onDetachedFromWindow`；该段没有 `stopRemoteView`，说明 `CallRenderView.markAllParticipantViewsReparenting()` 生效，剩余闪烁来自 Pip 深色底到首帧以及页面销毁过渡。
- 修复（关闭侧，仅 `components/CallLauncher.uts`）：`restoreCallPageFromFloatWindow` 不再无条件 `reLaunch(fallback)`，改为复用 `ensurePageStack()`：栈非空直接 `navigateTo(CALL_PAGE)`，栈空才 `reLaunch` + `PAGE_STACK_RETRY_MS` 后入栈；已在通话页时直接 `notifyReady()`。配合既有前台「先恢复页面、后停悬浮窗」拆分与 `CALL_PAGE_RENDER_DELAY_MS`，去掉上一页整栈重建，缩短绑流空窗。同时上一页实例得以保留——此前「精确上一页」记录里「上一页被重建、瞬态 UI 状态丢失」的已知差异在栈非空场景不再适用。
- 未改：`CallPipView.kt` / `CallParticipantView.kt` 的绑流、`CallRenderView` 的 reparenting 与 `FloatViewManager` 时序；开启侧的 Pip 首帧空窗与页面销毁过渡仍在，需要另行决定是否动 native。
- 多人「跟随音量切 view」策略本次未改，仍为三处各自实现：Android / iOS 应用内 Pip 的 `CallPipView` 取最大音量 + 5 秒切换保护 + 按 userId 缓存视图切显隐，JS 后台系统画中画的 `selectPictureInPictureUser()` 与 native `CallPictureInPictureRefresher` 各自选人。
- 范围：只改 `CallLauncher.uts` 与本文档；UTS 语法解析 0 诊断、lint 0 诊断、`git diff --check` 通过。**未复编、未真机验证**；本地打包资源仍停在 17:05，需重新生成后装机。
- 需真机确认：① 关闭悬浮窗时上一页不重建、绑流与停窗间隔缩短、无黑帧；② 页面栈为空时仍能 `reLaunch` 兜底回通话页；③ 无权限跳设置后返回、iOS 点击回页不受影响。

### 2026-12-10 Android 无悬浮窗权限跳设置后通话页消失（未复编）

- 现象：未授予悬浮窗权限时点最小化，跳到系统设置页再返回，通话界面不见了。
- 根因（已核实的代码链）：Android 最小化按「先退页、再起窗」执行，`components/CallView/CallView/index.uvue` 先 `leaveCallPageForFloatWindow(startFloat)`（`navigateBack` 出栈），100ms 后才 `startFloatWindow`；`kotlin/FloatViewManager.kt::startFloatView` 在无 `FLOAT_PERMISSION` 时 `callback(-1, ...)` 后仅前台 `requestFloatPermission()` 跳 `ACTION_MANAGE_OVERLAY_PERMISSION`。失败回调只 `showToast`，没有回退页面；`onAppHide` 且通话页已出栈也不会触发自动最小化，返回时栈顶就是上一页。
- 修复：`components/CallLauncher.uts` 新增 `floatRestorePending` 与 `markFloatWindowRestorePending()`（Android 专属），失败回调在 `CallView/index.uvue` 里调用它；`onAppShow` 消费该标记并走 `restoreCallPageAfterFloatWindowFailure()`，在「仍有 callId、无活跃悬浮窗、当前不在通话页」时用既有 `enterCallPage()` 重新入栈（`ensurePageStack` + `navigateTo(CALL_PAGE)`），因此不会与悬浮窗点击的 `restoreCallPageFromFloatWindow` 路径叠加。若跳设置页失败、应用未真正隐藏，800ms 兜底（`NAVIGATION_GUARD_MS * 2`）在前台直接恢复；`onAppHide` 自动最小化条件补 `!floatRestorePending`。未改平台桥接接口与 Android 正常时序。
- 范围：只改 `CallLauncher.uts`、`CallView/CallView/index.uvue` 与本文档；UTS 与 uvue `<script setup>` 语法解析 0 诊断、lint 0 诊断、`git diff --check` 通过。**未复编、未真机验证**；本地打包资源仍停在 17:05，需重新生成后装机。
- 行为边界（用户 2026-12-10 已确认接受）：通话页在从设置页返回时重新入栈，不是「完全不退页」；设置页授权后返回仍需再点一次最小化才出悬浮窗。不为此新增三端权限查询桥接接口。
- 需真机确认：① 无权限点最小化 → 设置页 → 返回后通话页恢复且页面栈为 `[上一页, CALL_PAGE]`；② 在设置页授权后返回同样恢复通话页，再点最小化能正常出悬浮窗；③ 无权限直接按 Home 只静默失败、不跳设置页、返回后通话页恢复；④ 通话在设置页期间结束时不误跳通话页；⑤ iOS 悬浮窗点击与 Android 悬浮窗点击回页不受影响。

### 2026-12-10 iOS 应用内点击悬浮窗不拉起通话页（未复编）

- 现象：iOS 应用内点悬浮窗，通话界面不再被拉起。
- 根因（代码链路核实，未抓 iOS 日志）：为消除 Android「应用内点悬浮窗先闪一下」新增的前后台拆分没有平台判定，`addFloatWindowListener` 在 `isForeground` 为真时一律走 `restoreCallPageFromFloatWindow()`（先 `reLaunch(fallback)` 再 `navigateTo(CALL_PAGE)`，通话页就绪后才 `stopFloatWindow`）。iOS 的浮窗是 `swift/FloatViewManager.swift` 建的应用内 `UIWindow` 覆盖层，点击只回调 JS，不涉及 Android 的 `bringUniAppToForeground` / 页面栈重建；iOS 原本可用的是 `stopFloatWindow()` → `enterCallPage()`（`onAppShow` 的 PiP 恢复与 HEAD 版点击处理同此）。浮窗仍覆盖时 `reLaunch` 后立刻 `navigateTo`，iOS 通话页拉不起来。
- 修复：只改 `components/CallLauncher.uts` 的 `addFloatWindowListener`：前台「先恢复页面后停窗」分支加 `isAndroidPlatform()`；`stopFloatWindow` 完成回调里 Android 仍走 `restoreCallPageFromFloatWindow`，iOS 回落 `enterCallPage()`。`restoreCallPageFromFloatWindow` 的两处调用都成为 Android 专属，Android 的时序、精确上一页与页面栈兜底不变。
- 范围：只改 `CallLauncher.uts` 与本文档；UTS 语法解析 0 诊断、lint 0 诊断、`git diff --check` 通过。**未复编、未真机验证**；当前 HBuilderX 本地打包资源停在 17:05、源码已更新，需重新「生成本地打包App资源」后重装机才能验证。
- 需真机确认：① iOS 应用内点悬浮窗直接回通话页；② Android 应用内点悬浮窗无中间闪帧、切后台不自动回前台。

### 2026-12-10 Android 运行日志两条报错：通话记录解析与权限函数签名（未复编，由用户真机验证）

- 现象（用户提供的 Android 日志）：①`JsonSyntaxException: Expected BEGIN_ARRAY but was STRING at line 1 column 1 path $` 报在 `state/call/CallState.uts:403` 的 `parseJsonArray(text)`，紧随 `[CallState] queryRecentCalls rows=0`，登录后与 `login user ready, query recent calls` 各出现一次；②发起呼叫时 `java.lang.NoSuchMethodError: No static method checkCallPermissionWithDialog(Ljava/lang/Number;)Lio/dcloud/uts/UTSPromise; in class ... IndexKt` 报在 `pages/call/index.uvue:228`，并带 `Possible Unhandled Promise Rejection`。
- 根因 ①：`requestRecentCalls()` 成功回包先 `recentCallsFromText(data)`、空结果再 `recentCallsFromText(message)`；成功回包的 `message` 是普通字符串（如 `success`），`roomParsers.uts::parseJsonArray` 虽有 try/catch，但 `JSON.parseArray<UTSJSONObject>` 在 Gson 侧按数组解析普通字符串会抛 `JsonSyntaxException` 并被运行时上报；随后 `parseJsonObject(text)` 还会对同一字符串再解析一次。
- 根因 ②：`utils/callPermission.uts::checkCallPermissionWithDialog(mediaType: number, session: string = '')` 的默认参数在 UTS→Kotlin 产物里只生成 `checkCallPermissionWithDialog(Number, String)`（`unpackage/resources/app-android/uniappx/app-android/src/index.kt:3582`），**没有单参重载**；呼叫口按单参调用，编译产物里的调用也是单参（`pages/call/index.kt`），运行时在 `IndexKt` 找不到 `(Ljava/lang/Number;)` 方法。`app_project/uniappx/src/main/java/index.kt:27635` 仍是旧的单参版，属于产物与源码不同步的另一层佐证。
- 修复：`roomParsers.uts::parseJsonArray` 先 `trim()` 并要求首字符为 `[`，不是数组直接返回 `null`，不再让 Gson 抛异常；`CallState.uts::recentCallsFromText` 只在 `text` 以 `{` 开头时才走 `parseJsonObject`；`callPermission.uts` 去掉 `session` 默认值，`pages/call/index.uvue:228` 显式传 `''`（内部 `session.length > 0 ? session : newPermissionSession()` 语义不变，session 去重与在途守卫不回归）。未新增文件、未改权限策略与通话记录协议。
- 勘误：完成记录「禁止摄像头 / 麦克风权限后的策略对齐原生」末句「呼叫口 `pages/call/index.uvue` 无需改动（`session` 参数有默认值）」被本次真机日志证伪；UTS 默认参数不能用于跨编译单元的调用方，必须显式传参或生成真实重载。
- 范围：只改 `utils/roomParsers.uts`、`state/call/CallState.uts`、`utils/callPermission.uts`、`pages/call/index.uvue` 四个源文件与本文档。`git diff --check` 通过；**未复编、未真机验证**，按用户要求交由其自行验证。这两条都是编译产物相关，必须 HBuilderX 重新「生成本地打包App资源」并重编/重装机才会生效。
- 需真机确认：①发起呼叫不再出现 `NoSuchMethodError` 与 Unhandled Promise Rejection；②首次拒绝 / 再次拒绝 / 同一 session 去重 / 通话结束清理这些权限策略不回归；③通话记录页无 `JsonSyntaxException` 上报，有记录时 `queryRecentCalls rows` 与实际条数一致。

### 2026-12-10 字幕卡改底边锚定，允许占用视频画面（未复编，由用户真机验证）

- 依据：交互稿 `uikit_interaction_design/call/mobile/general/docs/flow-design.md` §6.3 与 `styles/call-general.css` v186 段 —— `.g-cap` 底边唯一真源 `--cap-anchor` = 当前态操作区实际顶边 − 8px（`--cap-host-bottom` 换成 rpx 即 16rpx），**只写 bottom、不写 top/height/min-height**；卡片高度 = 内边距 + 当前内容，0 / 1 / 2 组高度递增时**顶边随内容上移、底边不动**，因此「按钮面板 + 单人大画面」同时存在时字幕卡可以叠进视频画面。多人宫格另有 `max-height = 底边 − 宫格下沿 − 12`，内容更高时先让最旧分组上滚出，**不压宫格、不压操作区**（放大 + 展开只有 81px 可用带、两组只显一组，用户 20261112 已确认）。
- 现状偏差：`ActiveCallView/index.uvue::transcriptStyle` 在 `captionTopRpx > 0` 时改用 `top: captionTopRpx` 锚定宫格字幕上沿，与稿子的底边锚定相反 —— 内容变多变的是底边而不是顶边，字幕被钉在画面下沿之外；`index.scss` 里 `-multi` 还留 `min-height: 156rpx`（稿子已取消 `min-height:78`），容器比卡片高时卡片贴容器顶，底边不再贴操作区，热区也带出一块空白。
- 修复：只改 `ActiveCallView/index.uvue` 与 `index.scss`：`transcriptStyle` 统一 `bottom: controlHeightRpx + TRANSCRIPT_GAP_RPX`（16rpx = 稿子 8px），删掉 `transcriptContainerClass` 与 `-multi` min-height；`transcriptMaxHeightRpx` 继续按「底边 − captionTopRpx」约束多人宫格，`isZoomed`、`captiontopchange` 与面板 `@height` 链路不变。单人 / 语音态由 `TranscriptView` 默认的 40% 屏高上限兜住，可占用大画面；多人态仍不压宫格，与稿子一致。
- 勘误：完成记录「2026-12-07 实时字幕卡对齐交互稿」里「多人字幕位上沿改为消费 `captionTopRpx`」不再描述当前代码；`captionTopRpx` 现在只用于多人 `maxHeight` 与 `isZoomed` 的宫格几何判定，不再决定卡片顶边。
- 范围：未新增文件、未改 `TranscriptView` 高度真源、native `captiontopchange` 与词条。`git diff --check` 通过；**未复编、未真机验证**，按用户要求交由其自行验证；uvue/scss 改动需 HBuilderX 重新生成打包资源后生效。
- 需真机确认：①单人大画面 + 展开面板时 0 / 1 / 2 组字幕底边始终贴面板顶 −16rpx、顶边上移叠在画面上；②面板折叠 / 展开（`@height`）时底边跟随；③多人宫格、放大态字幕不压宫格与操作区，两组超出按最旧上滚；④空卡时点字幕区域不误开设置抽屉、清屏进出不跳位。

### 2026-12-10 邀请页 iOS 输入框焦点与两端发起页蓝色边框（未复编，由用户真机验证）

- 现象：①通话中邀请成员页的输入框 iOS 要点好几下才唤出键盘；②Android 发起页（好友搜索栏）输入框蓝色边框与邀请页不对齐；③iOS 发起页输入框没有蓝色边框。
- 根因：①`InviteMemberSheet/index.uvue` 根节点挂了 `@click="hideKeyboard"`，点输入框的 click 冒泡到根后立即 `uni.hideKeyboard()`，把刚触发的 `@focus` 抵消；nav / list / footer 本就各有 `hideKeyboard` 绑定，根上的兜底是多余的。②`FriendSearchBar.scss` 用 `box-shadow: inset 0 0 0 1.5px #1c66e6` 画激活边框，邀请页 `index.scss` 用 `border-width: 3rpx` + `border-color: #1c66e6` + 白底，两种渲染方式在 Android 宽度与圆角表现不一致；iOS 不渲染 inset 阴影，故 ③ 整条蓝框消失。
- 修复：邀请页去掉根节点 `@click`，搜索行改 `@click.stop="focusInput"`，input 绑 `:focus="inputFocus"`，`markInputFocused` / `markInputBlurred` / `hideKeyboard` 同步该状态，`resetAndReloadList()` 在每次打开时复位，避免残留 focus 导致下次打开自动弹键盘；`FriendSearchBar.scss` 改用 `border-width: 1.5px` + `border-color: #e9ebef`，active 态 `border-color: #1c66e6` + 白底，与邀请页「3rpx ≈ 1.5px、同色、白底」对齐，两端都走 border。
- 范围：只改 `InviteMemberSheet/index.uvue` 与 `FriendSearchBar.scss`，未新增文件、未改公共样式与词条。`git diff --check` 通过；**未复编、未真机验证**，按用户要求交由其自行验证。uvue / scss 源码改动需 HBuilderX 重新生成打包资源后生效。
- 需真机确认：①iOS 邀请页单击输入框即弹键盘，点导航 / 列表 / 底部仍可收键盘；②两端发起页与邀请页激活蓝框宽度、颜色、白底一致；③面板关闭再打开不会自动弹键盘。

### 2026-12-10 Android 悬浮窗切换当前说话人黑闪（未复编，由用户真机验证）

- 现象：Android 应用内悬浮窗（Pip 模板）里多人切换当前说话人时画面黑一下 / 闪一下，与 2026-12-10 iOS 同款问题一致。
- 根因（已核实的代码链）：`CallPipView.kt::observeSpeakerVolume()` 每次 `speakerVolumes` 变化都 `updateView()`；`resolveSpeaker()` 取无序音量表里**第一个** `volume > 10` 的人，既不是最大音量也无切换间隔，多人同时说话会反复换人。`bindVideoView()` 换人时 `videoContainer.removeAllViews()` 再新建 `CallParticipantView`：旧视图 `onDetachedFromWindow` 走 `CallModule.stopRemoteView` 并释放 view pointer，新视图 `onAttachedToWindow` 走 `startRemoteView`，等首个关键帧期间就是黑闪。`CallRenderView` 的模板切换只跟 `activeCall` 且 Pip 被跳过，重建点只在 Pip 内部。
- 修复（对齐 iOS 修版语义，只改 `utssdk/app-android/kotlin/call/callview/CallPipView.kt`）：按 userId 缓存已绑定视图 `speakerViews`，多人换说话人只切 `VISIBLE` / `INVISIBLE`，不再 detach / 重绑；`resolveSpeaker()` 改为取最大音量 + `SystemClock.elapsedRealtime()` 的 5 秒切换保护（与 `CallLauncher.uts::PIP_SPEAKER_SWITCH_INTERVAL_MS` 一致）；`clearSingleVideoView()` / `clearSpeakerViews()` 处理单人、双人与等待态切换；`markParticipantViewsReparenting()`、`resetVideoContainer()` 与三个 `set*` 同步覆盖缓存视图。未新增文件，未改 `CallRenderView`、`FloatViewManager` 与业务层。
- 范围：源码、`unpackage/resources` 打包资源副本、`app_project` UTS 插件编译副本三处一致。`git diff --check` 通过；**未复编、未真机验证**，按用户要求交由其自行验证。
- 需真机确认：①已在悬浮窗出现过的说话人来回切不再 `stopRemoteView` / `startRemoteView`、无黑闪；②首次切到新说话人仍等首帧（预期）；③单人 / 双人 / 等待态与多人互切后大图、小图正常；④悬浮窗关闭后缓存视图各自释放，无残留渲染。

### 2026-12-10 Android 来电横幅接听 / 挂断图标不显示（已编译，未真机）

- 现象：Android 来电横幅两个圆形按钮有底色但不渲染接听 / 挂断图标。
- 根因（已核实的代码链）：`icons.uts` 经 `getStaticResourcePath` → `UTSAndroid.getResourcePath('/uni_modules/...')`，该 API 是 `UniAppResource.getApp3wPath()` 与去掉首斜杠的资源名拼接，release 下返回 `/android_asset/apps/<appid>/www/uni_modules/...`；`FloatBannerManager.kt` 的 `decodeLocal()` 只做 `File(path).exists()` + `BitmapFactory.decodeFile()`，assets 路径不是文件路径，图标与本地默认头像都解不出位图。同插件的 `CallControlView.kt` / `CallParticipantView.kt` 已用 `CallImageLoader` 走 `assets.open()`，横幅漏了这条路径分支。
- 修复：仅改 `utssdk/app-android/kotlin/FloatBannerManager.kt`：`decodeLocal(activity, path)` 先用 `CallImageLoader.normalizeLocalPath()` 归一化（`file://` 前缀也覆盖），assets 路径走 `assets.open(assetRelativePath)` 解码，其余仍走 `decodeFile`；`buildCircleButton` 与 `loadAvatar` 传入 `activity`，失败时打一条 `decode local image failed` 日志。未新增文件、未改横幅 options 协议与 `CallLauncher`。
- 验证：`app_project` 内 UTS 插件编译副本同步后执行 `./gradlew :uts-tuikit-atomic-next:compileDebugKotlin --offline` 通过（仅原有 `systemWindowInsetTop` 弃用警告）；HBuilderX 本地打包资源副本同步一致。**未装机、未真机确认**；真机需重新生成打包资源并 `npm run sync` 后重编 APK。

### 2026-12-10 iOS 多人通话单个远端开关摄像头引发全员黑闪（未复编）

- 现象：iOS 多人通话中某远端用户开关摄像头，其他远端用户的画面也会黑一下 / 闪一下。
- 根因（已核实的代码链）：引擎 `CallModule.stateChanged` 每次推整份状态，`CallStateStore.allParticipants` 用 `CallMember` 全字段 `Equatable` 广播，任一人的 `isCameraOpened` 变化即触发所有 `CallParticipantView` 的 `updateVideoView()`（重设渲染宿主 `videoView.isHidden`、取消 / 重做模糊背景、重读本地角标与 `setNeedsLayout()`）；远端订阅又绑在 `didMoveToWindow`：detach → `stopRemoteView`、attach → `startRemoteView`，整层模板切换会全员停流重订、等首个关键帧。另有 `CallLauncher.readPictureInPictureKey()` 把成员摄像头位写进 key，`pipShownCameraOpened` 变化时前台也强制清签名重发 `configPictureInPicture`。
- 修复：① `CallStateStore.swift` 增加 `observeMember(id)` 的按 userId 快照 + `syncMemberObservables()`（无观察者时回收），`CallParticipantView` 只订阅自己的成员快照；`CallObservable` 加 `hasObservers`。② `CallParticipantView.swift` 给 `videoView`、模糊背景、头像、等待动画、音量 / 网络角标、昵称文本都加值缓存，只有输入变化才动 UI / 布局。③ 同文件新增 `CallRemoteViewBindings`（不新增源码文件）维护 `userId → view 指针`：首次 `CallModule.startRemoteView`、换 view 走 `CallModule.updateRemoteView`、同 view 不调用；`stop` 带 owner 指针守卫，迟到 stop 拦下；换通 / 结束时按 callId 变化清表。`CallRenderView.removeAllRenderViews()` 拆除前先 `markParticipantViewsReparenting()`，让整层模板切换不再 stop → start。`CallModule.updateRemoteView` 已在本机打包的 AtomicXCore 5.3.6 二进制中核实存在。④ `CallLauncher.uts` 的 PiP key 去掉 `isCameraOpened`，摄像头位变化仅 `!isForeground` 时清 `pipParamsSignature`（`onAppHide` 仍会清一次，后台 region 刷新不受影响）。
- 范围：改 `CallStateStore.swift`、`CallParticipantView.swift`、`CallRenderView.swift`、`CallLauncher.uts`、`CallKitConfig.uts`（字幕默认关闭，另记）、`FILE_MAP.md` 两行、本文档；保留用户既有未提交改动。`swiftc -frontend -parse` 0 诊断、TypeScript `createSourceFile` 解析 `CallLauncher.uts` 0 诊断、改动文件 `git diff --check` 通过；Swift 类型检查受本机工具链限制未执行，**未复编、未真机验证**。
- 需真机确认：① 单个远端开关摄像头时 `[CallView]` 日志里除该用户外无 `startRemoteView` / `updateRemoteView` / `stopRemoteView`；② 换位 / 模板切换 / 应用内悬浮窗切换只出现 `updateRemoteView`，无 `stopRemoteView`；③ 前台无 `[CallPiP] send configPictureInPicture` 因摄像头位重复下发；④ 成员离开、换通、通话结束无残留画面或黑屏。

### 2026-12-10 iOS 悬浮窗换说话人黑帧 + 后台画中画不切人（未复编）

- 现象：iOS 应用内切悬浮窗后，多人通话里不同人说话切换 view 会黑一下；切到后台后不同人说话，系统画中画不再切人。
- 根因（两套链路）：① 应用内浮窗是 `FloatViewManager` 建的 `CallRenderView` + "Pip" 模板 → `swift/call/callview/CallPipView.swift`；它订阅 `speakerVolumes`，`bindVideoView()` 换人时 `container.subviews.forEach { $0.removeFromSuperview() }` 再新建 `CallParticipantView`，旧 view `didMoveToWindow(nil)` 走 `stopRemoteView`、新 view 走 `startRemoteView`，首个关键帧前无内容；`resolveSpeaker()` 取无序字典里第一个 volume > 10 的人且无切换间隔，多人同时说话会反复重绑。`CallFloatView` 的 `isReparenting` 只保护大小窗互换，不覆盖这条路径。② 系统画中画由 `components/CallLauncher.uts` 的 `configPictureInPicture` region 驱动，`selectPictureInPictureUser()` 首行 `!isForeground && pipShowingUserId.length > 0 → return pipShowingUserId` 在后台冻结选人；`readPictureInPictureKey()`（含 `speakerVolumes`）的 watcher 仍触发 `updatePictureInPicture()`，但 region 不变，被 `pipParamsSignature` 去重。原生 iOS `PictureInPictureFeature.selectShowingUser()` 无前后台判断，`ios/call/CODE_MAP.md:18` 已记「多人按音量切人已真机确认生效」。
- 修复（应用内浮窗）：`CallPipView.swift` 新增 `speakerViews` 按 userId 缓存已绑定视图与 `bindSpeakerView()`，多人换说话人只切 `isHidden`；`clearSingleVideoView()` / `clearSpeakerViews()` 处理单人、双人与等待态切换，`markParticipantViewsReparenting()` 覆盖缓存视图，`resetVideoContainer()` 清缓存，三个 `set*` 同步到缓存视图，`layoutSubviews()` 给容器所有子视图赋 frame。`resolveSpeaker()` 改为取最大音量 + `minSpeakerDisplayInterval = 5` 秒保护，对齐原生 `PictureInPictureFeature` 与 JS `PIP_SPEAKER_SWITCH_INTERVAL_MS`。首次切到某个新说话人仍需等首帧，之后来回切不再重绑。
- 修复（后台系统画中画）：删掉 `CallLauncher.uts::selectPictureInPictureUser()` 的后台冻结行，保留原 5 秒切换保护；`onAppHide` 选一次 + 300/1000/2000ms 重试不变，之后靠音量 watcher 在后台重发 region。不发 `enable:false`，不恢复已撤销的 `onAppShow` 控制器方案 / `pipSuppressed`。
- 范围：只改上述两个源文件、`FILE_MAP.md` 两行、本文档。`swiftc -frontend -parse` 0 诊断、UTS 语法解析 0 诊断、lint 0 诊断、`git diff --check` 通过；Swift 类型检查受本机工具链限制未执行（无 UIKit SDK、标准库目标不匹配），**未复编、未真机验证**。
- 需真机确认：① 应用内浮窗多人轮流说话不再黑帧；② 悬浮窗关闭 / 点小窗回全屏无残留画面或黑屏，隐藏的缓存视图不额外拉黑屏；③ 后台系统画中画随说话人切换（日志应有 `foreground=0` 的 `[CallPiP] refresh user=` 变化与 `enable:true` 重发）；④ 若后台长时间仍不切人，需确认后台 JS watcher 是否持续收到 `CallModule.stateChanged`，必要时把 region 更新下沉到 native 订阅；⑤ 不引入 `enable:false`，避免再次触发「只有首次生效 + 回前台黑屏」。
- 进展（同日，用户真机反馈「后台画中画还是没有随说话人切换」，对照原生 iOS）：原生 `ios/call/TUICallKit_Swift/.../Minimized/PictureInPictureFeature.swift` 由 `CallLauncher.swift:11` 以 `let` 常驻持有；`init()` 的 `subscribeCallState()` 用 Combine 订阅 `CallStore.shared.state` 的状态签名与 `speakerVolumes`（`removeDuplicates()` + `receive(on: DispatchQueue.main)`）→ `refresh()` → `send()` 按 `lastParams` 去重 → `CallStore.shared.callExperimentalAPI(jsonStr:)`，全程无前后台判断，引擎 native 回调不受 DCloud JS 运行时挂起影响（`ios/call/CODE_MAP.md:18` 已记「多人按音量切人已真机确认生效」）。本端 `CallLauncher.uts` 的音量 `watch` 依赖 JS 运行时，`onAppHide` 后只有 300/1000/2000ms 重试可见，后台长时间不再触发，所以仅删冻结行无效。
- 修复（后台 region 刷新下沉 native）：`utssdk/app-ios/index.uts::invokeAtomicApi` 在 `CallModule.callExperimentalAPI` 时把参数交给 `CallPictureInPictureRefresher.shared.onConfig(paramsJson)`；该类型并入已有 `swift/ExperimentalApiInvoker.swift`（不新增源码文件），保存 JS 最近一次 enable 配置模板与选中 user，订阅 `CallStateStore` 的 `speakerVolumes` / `activeCall` / `selfInfo` / `allParticipants`，仅在 `applicationState != .active`、通话中、多人时按「排序后首个 volume > 10 + 5 秒切换保护」替换真实 region 的 `userId` 与头像（头像走 `CallImageLoader.loadToFile` 的磁盘缓存，未就绪先去掉 `backgroundImage`，就绪后再补发），按 `lastRequest` 去重后走 `ExperimentalApiInvoker.shared.callCallExperimentalAPI(jsonStr)` → `CallStore.shared.callExperimentalAPI`，与原生同路径。`enable:false` 清模板；前台不发配置，JS 仍是唯一配置持有方，未恢复 `enable:false` / `pipSuppressed` 方案。
- 范围补记：本轮另改 `app-ios/index.uts`、`swift/ExperimentalApiInvoker.swift`、`FILE_MAP.md` 一行、本文档；`swiftc -frontend -parse` 0 诊断、UTS 语法解析 0 诊断、lint 0 诊断、`git diff --check` 通过，**未复编、未真机验证**。需真机确认：后台多人轮流说话时日志出现 `UTS-CallPiPRefresher: background refresh user=` 且画中画跟随切换；回前台无额外 region 抖动或黑屏；头像未就绪时不显示上一个人的头像；通话结束 / 关闭悬浮窗开关后后台不再刷新。
- 勘误（同日，用户真机反馈「不出现」）：上述 native 刷新器日志不出现，说明它的订阅源 `CallStateStore`（由 `EngineBridge.subscribe("CallModule.stateChanged")` 喂数据）在后台同样不触发，与 JS watcher 挂起是同一个根因链；上一条的日志期望作废。
- 核实：`utssdk/app-ios/config.json` 用 SPM `AtomicXCore` exactVersion 5.3.6；本机 `DerivedData/UTS-.../atomicxcore_swiftpm/AtomicXCore.xcframework/.../AtomicXCore.swiftinterface` 证实 `CallStore.shared.state: StatePublisher<CallState>`、`StatePublisherSelector`、`CallState.speakerVolumes`、`CallParticipantInfo.avatarURL` 均为 public，原生 `PictureInPictureFeature` 的订阅方式在插件里可用。`swift/call/callview/CallStateStore.swift` 的「`AtomicXCore.CallStore` 内部订阅 API 对插件不可见」是过时结论，已改注。
- 修复：刷新器改为与原生 `PictureInPictureFeature.subscribeCallState()` 同构的两路 Combine 订阅（`CallStore.shared.state` 的状态签名 + `\CallState.speakerVolumes`，`removeDuplicates()` + `receive(on: DispatchQueue.main)`），`refresh()` / `selectSpeaker()` / `avatarPath()` 的数据源全部改用 `CallStore.shared.state.value`；保留 `CallStateStore.speakerVolumes` 观察作兜底触发，`lastRequest` 去重拦重复发送。发送路径仍是 `CallStore.shared.callExperimentalAPI`，前台仍不发配置。
- 日志改到用户稳定抓取的 `[CallPiP]` 通道：`[CallPiPRefresher] config user=` / `config cleared` / `CallStore subscribed` / `state event appState=... callId=... members=... volumes=`（只打首个后台事件）/ `background refresh user=`。判因顺序：无 `CallStore subscribed` → 新代码未进包（需复编 iOS 基座 / 真机包）；有 `CallStore subscribed` 但无 `state event` → SDK 发布者在后台也不推送，需引擎侧支持；有 `state event` 但无 `background refresh user=` → 按 `appState` / `members` / `volumes` 查 guard、选人、5 秒保护与去重。
- 范围补记：本轮改 `swift/ExperimentalApiInvoker.swift`、`swift/call/callview/CallStateStore.swift` 注释、`FILE_MAP.md` 一行、本文档；`swiftc -frontend -parse` 0 诊断、lint 0 诊断、`git diff --check` 通过，**未复编、未真机验证**。

### 2026-12-10 字幕字号默认档位没有选中态（未复编）

- 现象：默认字号是「大」，但设置抽屉打开时三档没有默认选中态。
- 根因：`useTranscription.uts` 的 `fontSize` 初值与 `loadPreferences()` 的 fallback 都是 `TRANSCRIPT_FONT_SIZE_LARGE`，`TranscriptionSettingsSheet/index.uvue` 的 `fontSizeOptions` 也确实按 `fontSize.value == values[i]` 算 `active`；但 `readString()` 只判 `typeof value == 'string'`，`uni.getStorageSync()` 在缺 key 时可能返回空字符串，于是 `fontSize.value = ''`，三档都不命中，`seg-active` / `seg-text-active` 不会挂上（实际渲染字号也会回落到 `getSpeakerFontSize('')` 的默认分支 32rpx 即标准档，而不是大档）。旧版本存的非法档位值同样会造成无选中态。
- 修复：`readString()` 拒绝空字符串（目标语言读取同样受益，回落 `en`）；`loadPreferences()` 对读到的字号做白名单校验，只有 `small` / `medium` 原样采用，其余一律回落 `large`，保证 `fontSize` 恒为三档之一，默认「大」必定命中 active。样式与选项渲染逻辑未改。
- 范围：只改 `useTranscription.uts` 与本文档；lint 0 诊断、UTS 语法解析 0 诊断、`git diff --check` 通过。**未复编、未真机验证**。需确认首次打开抽屉显示「大」白底蓝字选中态、切换档位与「设为默认」持久化后重进仍正确。

### 2026-12-10 字幕字号档位不作用于说话人昵称（未复编）

- 现象：实时字幕设置里选大 / 中 / 小，只有译文（消息）字体变化，说话人昵称不变。
- 根因：`TranscriptView/index.uvue` 的昵称 `<text class="tuicallkit-transcript-speaker">` 只吃 `index.scss` 的静态 `font-size: 22rpx; line-height: 30rpx;`，没有内联字号；字号档位只经 `buildCaptionRow()` 的 `textStyle`（译文，28/32/36rpx）与 `originStyle`（原文，22/26/30rpx）下发，`heightRpx` 里的昵称行高又是固定常量 `SPEAKER_LINE_RPX = 30`。交互稿 `code-map.md:95` 与 `docs/flow-design.md:580` 要求「昵称行 `.g-cap-name` 与原文共用 `--cap-src-*`」，即昵称应随档位用原文那组字号 / 行高。另：`transcriptLayout.uts` 的 `getSpeakerFontSize()` / `getSpeakerLineHeight()` 实际驱动的是译文行，命名有误导，本次不改名避免无关重排。
- 修复：`CaptionRowView` 增加 `speakerStyle`，`buildCaptionRow()` 用 `originFontRpx` / `originLineRpx` 生成并让模板昵称行绑定 `:style="row.speakerStyle"`；`heightRpx` 的昵称行高由固定 30 改为 `originLineRpx`（32/36/40rpx），与内联 line-height 一致，卡片高度随档位重算（`calcListHeight` → `contentHeight` → `cardHeight` 链路不变）；删除不再使用的 `SPEAKER_LINE_RPX`。`index.scss` 的静态 22rpx/30rpx 保留为兜底，内联样式覆盖它。
- 范围：只改 `TranscriptView/index.uvue`、`transcriptLayout.uts` 与 `FILE_MAP.md` 一行、本文档；lint 0 诊断、UTS 语法解析 0 诊断、`git diff --check` 通过。**未复编、未真机验证**。需确认三档下昵称与原文同步变化、译文仍按 14/16/18px、卡片高度不被裁切。

### 2026-12-10 Android 进后台自动最小化出悬浮窗（未复编）

- 需求与方向（用户确认）：Android 原先只有点顶栏悬浮窗按钮再进后台才有悬浮窗，iOS 直接进后台就出系统画中画；按「Android 向 iOS 对齐」实施，也与原生 `android/call/CODE_MAP.md` 的 `CallActivity.onUserLeaveHint` 自动最小化口径一致。iOS 系统画中画链路不变。
- 实现：`components/CallLauncher.uts` 新增 `CALL_AUTO_MINIMIZE_EVENT` 与 `isAndroidPlatform()`（把原 `isIOSPlatform()` 的平台读取抽成 `readPlatform()`，缓存一次 `getSystemInfoSync()`），`onAppHide` 在 Android 且 `enableFloatWindow`、无活跃悬浮窗、有 callId、自身状态非 `none`、仍在通话页时 `uni.$emit(CALL_AUTO_MINIMIZE_EVENT)`，并打 `[CallFloat] onAppHide auto minimize`。
- 复用链路：`components/CallView/CallView/index.uvue` 在 `onMounted` / `onUnmounted` 注册与释放该事件，处理函数调现有 `minimizeToFloatWindow(false)`，因此头像等待 500ms、选项组装、`startFloatWindow`、`handOverCameraPreview()`、`restartPictureInPicture()`（iOS 专属、Android 空操作）、`navigateBack` 与失败 toast 全部与顶栏按钮共用；`pipThrottling` 防重也一并复用。
- 权限守卫：`utssdk/app-android/kotlin/FloatViewManager.kt` 的 `startFloatView` 在无 `FLOAT_PERMISSION` 时，用已有的 `isAppInForeground(context)` 判断，仅前台才 `requestFloatPermission()` 跳 `ACTION_MANAGE_OVERLAY_PERMISSION`；后台自动路径只回 `(-1, 'Float window permission not granted')`，避免每次按 Home 都被拉去设置页（Android 10+ 后台启动 Activity 也受限）。顶栏按钮行为不变。
- 已知差异：原生 `onUserLeaveHint` 还检查麦克风 / 视频相机权限与 `RESUMED`，本端用「有 callId + 自身状态非 none + 在通话页 + 悬浮窗开关」近似，未做原生音视频权限守卫；`onAppHide` 触发时应用已在退后台，`buildAvatars()` 的异步等待与 `uni.navigateBack` 在后台是否可靠需真机确认，失败时通话页留在栈上，点小窗仍由 `addFloatWindowListener` → `stopFloatWindow()`（内部 `bringUniAppToForeground`）→ `enterCallPage()` 恢复。
- 范围：只改上述三个源文件与 `FILE_MAP.md` 两行、本文档；lint 0 诊断、UTS 语法解析 0 诊断、`git diff --check` 通过。**未复编、未真机验证**。需确认：不点按钮直接按 Home 出悬浮窗、点小窗回全屏、无悬浮窗权限时静默不跳设置页、顶栏按钮路径与 iOS 系统画中画均不受影响。

### 2026-12-10 iOS 后台画中画回前台闪烁（PiP 关闭方案已撤销）

- 场景：全屏通话页**不点悬浮窗按钮**，直接切后台出系统画中画，再点画中画回前台，画面闪一下才稳定在全屏。此前「先点最小化再切后台」的分析链路（`navigateBack` 出栈、`stopFloatView` 两级主线程、新建 `CallRenderView` 重绑流）不适用于本场景。
- 根因：`onAppHide` 的 `pipRestorePending` 只判 `isIOSPlatform() && enableFloatWindow && 有 callId`，不判 `floatWindowActive`，于是 `onAppShow` 走一次无意义的 `stopFloatWindow()`（无浮窗时只是置 `floatWindowActive=false` + 两次主线程 no-op）与 `enterCallPage()`（通话页仍在栈顶，`isOnCallPage()` 为真直接返回）。`readPictureInPictureKey()` 不含 `isForeground`，`onAppShow` 也不发 `buildPictureInPictureDisableRequest()`，系统画中画只由 iOS/TRTC 异步收起，应用窗口已先恢复，出现中间帧。
- 修复（`components/CallLauncher.uts`）：`pipRestorePending` 补 `state.floatWindowActive.value`，只在真最小化过才恢复全屏；`onAppShow` 在 iOS 且 `pipConfigured` 时先清 `pipParamsSignature` 再发 `configPictureInPicture enable:false`，让控制器走 `[trtc-pip]Enable 0 → Stop` 确定性收起；新增 `pipSuppressed` 并在 `updatePictureInPicture()` 前台早退，避免音量/头像 watcher 立刻把 `enable:true` 发回来在前台 `Start`，`onAppHide` 与 `restartPictureInPicture()` 清抑制后按最新配置重发；`pipRestorePending` 的读取与清零移到 `isIncomingWaiting()` 早退之前，避免被叫响铃恢复路径留下残留标记。补 `[CallPiP] onAppShow` / `onAppHide` 的 `restorePending`、`floatActive`、`onCallPage` 日志用于判因。
- 不采用「直接对齐原生」：`ios/call/CODE_MAP.md` 的「后台点击系统画中画回到的是切后台前的画面而非通话页，老仓库同样未处理」是原生已知未处理项；去掉前台恢复后，最小化场景会落到上一页 + 应用内浮窗，反而把该缺陷搬过来，且对本场景（恢复本就是空操作）无效。
- 范围：只改 `CallLauncher.uts` 与本文档；lint 0 诊断、`git diff --check` 通过。**未复编、未真机验证**。
- 勘误（同日，用户真机反馈，本条 PiP 关闭方案已撤销）：`onAppShow` 发 `enable:false` 后只有首次画中画生效，回前台黑屏，之后再退后台不再出现悬浮窗。`ios/call/CODE_MAP.md` 的 `PictureInPictureFeature` 行已有结论：TRTC 画中画控制器在进房成功时 `Start`，重发 `configPictureInPicture` 只产生 `api call event 21`、不停控制器也不让控制器重新取流；`enable:false → Stop` 之后，靠 `onAppHide` 的 `updatePictureInPicture()` 重发 `enable:true` 不会重新 `Start`，因此控制器被一次性关掉，前台 `Stop` 还连累了视频渲染。已撤销 `onAppShow` 的 `enable:false`、`pipSuppressed` 及 `updatePictureInPicture()` 的前台早退，只保留 `pipRestorePending` 的 `floatWindowActive` 判定与 `[CallPiP] onAppShow` / `onAppHide` 日志（不含 PiP 配置写入）。闪烁问题仍未解决，不能在 JS 层靠关控制器解决，需 native / 引擎侧方案或确认这是系统画中画恢复过渡的固有帧。
- 进展（同日，用户两份回退版真机日志）：切后台每轮 `refresh user=... foreground=0` → `enable:true`（688 字节，dummy + 真实用户两个 region）→ `invoke` / `callback code=0`，1s / 2s 重试正常；回前台只有 `onAppShow restorePending=0 floatActive=0 onCallPage=1`，无任何配置写入，闪烁依旧 → JS 编排已排除。日志只有 `[CallPiP]` 行，疑似控制台按该 tag 过滤。核实日志通道：`CallViewLogger.info()` → `console.log("CallView", "[<file>] ...")`，`CallRenderView.swift` 已有 `didMoveToWindow - attached/detached`、`CallParticipantView.swift` 已有 `startRemoteView userId=...`；`[trtc-pip]Enable/Stop` 只存在于 `ios/call/CODE_MAP.md` 的原生真机结论，本工程无该日志语句，也没有首帧日志与 `stopRemoteView` 日志。
- 诊断日志（本轮）：`utssdk/app-ios/swift/call/callview/CallParticipantView.swift` 的 `didMoveToWindow()` 补 attached / detached（带 `participantId` 与 `isReparenting`），`teardown()` 补 `stopRemoteView userId=` 与 `clearLocalViewPointer userId=`，用于区分「前后台 detach → 停远端订阅 → 重绑首帧空白」与「系统画中画恢复过渡固有帧」。不新增文件、不改行为；`swiftc -frontend -parse`、`git diff --check` 通过，**需复编 iOS 基座 / 真机包才生效**。
- 进展（同日，用户回退版完整 hide→show 日志）：`11:38:18.213` 切后台到 `11:38:19.235` 回前台，hide 阶段三次 `enable:true` 均 `callback code=0`，show 阶段只有 `onAppShow restorePending=0 floatActive=0 onCallPage=1`。用户称该份为全部日志，其中**没有任何 `[CallView]` 行**（既无 `didMoveToWindow - detached`，也无 `setLayoutTemplate:` / `startRemoteView userId=`），说明 native `CallRenderView` 在前后台没有 detach / 重绑，闪烁不是渲染面首帧空窗。若该判断成立，闪属系统画中画 restore 过渡 / 引擎把渲染从 PiP 层切回 app 视频层的固有帧，JS 编排与 native view 生命周期都没有可改点，需引擎侧支持或接受该过渡帧。核验过滤的方法：在通话页初次打开时应能看到 `[CallView] [CallRenderView] setLayoutTemplate:` 与 `[CallView] [CallParticipantView] startRemoteView userId=`；一条都没有则控制台仍在过滤，结论需重抓。
- 勘误（同日，用户「发起通话切后台再回前台」全量日志）：上一行「没有 `[CallView]` 行即可排除 native detach」不成立，结论降级为未定。①该场景是拨号中的去电（`[playCallRingtone] phone_dialing.mp3`），尚无远端成员，`CallParticipantView.startRemoteView` 本来就不会打印；②但 `callcoreview.vue:82` `NVLoaded` 必然触发 `CallRenderView.swift:88 setLayoutTemplate:`，`didMoveToWindow - attached` 还会打 `initView inviterId=...`，这份日志里同样一条都没有，且它包含 `[playCallRingtone]` 这种非 `[CallPiP]` 行，说明 `[CallView]` 通道在抓取里不可见（过滤 / native 日志未进包），不能用「缺失」推导「未 detach」。③新事实：`foreground=1` 时也会反复下发 `enable:true`——`11:40:22.217` 与 `22.218`（`camera=0`，先无头像 390 字节、再有头像 688 字节）、`11:40:23.303`（`camera=1`，同样两次），因为 `readPictureInPictureKey()` 含摄像头状态 / 头像 / 音量，`watch` 在前台也触发 `updatePictureInPicture()`；因此「前台没有 PiP 配置写入」只适用于 `onAppShow` 那一刻，不是全局结论。
- 诊断桥接（本轮）：`utssdk/app-ios/swift/call/callview/CallViewLogger.swift` 的 `tag` 由 `CallView` 暂改 `CallPiP`，让所有 native view 日志（`didMoveToWindow - attached/detached`、`setLayoutTemplate:`、`initView inviterId=...`、`startRemoteView userId=...`、`stopRemoteView userId=...`）落到用户能稳定抓到的 `[CallPiP]` 通道下，消息仍带 `[<file>]` 前缀便于区分；纯诊断、可回退。`swiftc -frontend -parse`、`git diff --check` 通过，**需复编 iOS 基座 / 真机包才生效**。复编后若抓到 `detached → stopRemoteView → attached → startRemoteView` 才能确认渲染面重绑是闪烁来源。

### 2026-12-10 选人列表取消选中项置顶（未复编）

- 用户要求：选人列表里选中的人不要跳到列表最上面，保持原位。
- 修复：`pages/call/components/ContactsPanel/index.uvue` 的 `rows` 非搜索分支去掉「先推已选、再推未选」两遍遍历，改为按 `friendList` 单次顺序遍历，勾选态仍由 `buildRow()` 的 `isPicked()` 生成；搜索分支本来就是原始顺序，不变。`components/CallView/Top/InviteMemberSheet/index.uvue` 的 `orderedPool` 去掉 `selected` 分桶，只保留 `joined` 与 `rest`，`joined.concat(rest)` 维持「已在通话中」分组与灰显，选中项不再前移；搜索结果、`extras` 分节与 `picked` 勾选态、上限、提交逻辑均不变。
- 勘误：完成记录「2026-12-04 交互稿对齐：通话发起页完整重构」的「命中好友整行勾选并置顶」与 P8-3 的「选中项保持置顶」不再描述当前行为；后者属于已下线的独立 `friendPicker` 页，仅作历史留档。交互稿 G1 仍为置顶设计，本轮按用户要求偏离，属已知差异。
- 范围：只改上述两个 uvue 与 `FILE_MAP.md` 的 `ContactsPanel` 行、本文档。**未复编、未真机验证**（预期：勾选后行位置不动，仅勾选圈与已选 chips 变化）。

### 2026-12-09 鸿蒙 toast 去掉默认图标（未验证）

- 现象：鸿蒙端「暂不支持最小化」等 toast 带默认图标，Android / iOS 走 `ToastManager` 无图标。
- 根因：`showNativeToast` 的鸿蒙实现是 `uni.showToast({ title: message })`，未给 `icon`，鸿蒙运行时用默认图标；`components/Common/CallToast/useCallToast.uts` 的兜底分支已经是 `icon: 'none'`。
- 修复：`uni_modules/tuikit-atomicx-uvue/utssdk/app-harmony/index.uts` 的 `showNativeToast` 改为 `uni.showToast({ icon: 'none', title: message })`，与工程内其它 `uni.showToast` 写法一致；只影响鸿蒙，Android / iOS 仍走 `ToastManager`。
- 未做：编译与真机验证（用户自行验证）。

### 2026-12-09 鸿蒙暂下线悬浮窗、最小化入口改弹「暂不支持最小化」（未验证）

- 用户决定：鸿蒙端先不支持悬浮窗功能；顶栏最小化入口点击先弹出「暂不支持最小化」，不再尝试悬浮窗或系统画中画。
- 入口：`components/CallView/Top/TopBarView/index.uvue` 的 `emitMinimize()` 在 `APP-HARMONY` 下 `showToast(t('call.minimizeUnsupported'))` 后直接返回，不再 `emit('pip')`；沿用源工程 `tuikit-call` 的 `requestMinimize()` 行为与已注册的中英文词条（`TopBarView/locales/` 与 `utils/incomingBanner.uts`），图标仍显示、仍可点击。平台判断用 `// #ifdef APP-HARMONY` 的 `isMinimizeUnsupported()`，与原有条件编译写法一致。
- 桥接：`utssdk/app-harmony/index.uts` 的 `startFloatView` 恢复明确降级，直接回 `(-3, 'harmony float window unsupported')`（`-3` 对应 `FloatWindowCodeValue.UNSUPPORTED`），`stopFloatView` 只清监听引用；删除 `CallPipManager` / `CallPipResult` 的 import 与调用，不再进入 `PiPWindow`。`handOverCameraPreview()` 仍返回 `false`，不变。
- `CallView/CallView/index.uvue` 删除 `keepsCallPageOnMinimize()` 与成功回调里的「保留通话页」分支：鸿蒙不再有最小化成功态，成功回调一律 `navigateBack`（现只 Android / iOS 可到达）。
- 保留但当前不可达：`arkts/call/CallPipManager.ets`、`CallRenderView.ets` 的 `getPipController()`、`CallParticipantView.ets` 的 `pipControllers`、`TUIVideoView.ets` 的 controller 透传、`index.uts` 的 `activeCallRender` 赋值。这些是上一轮系统画中画实现，本轮只切入口与桥接，不删除代码，方便后续重新启用。
- 勘误：完成记录「鸿蒙图标路径修复 + 悬浮窗改系统画中画」的悬浮窗部分不再是当前行为（图标路径修复仍有效），见该条追加的勘误行。
- 未做：编译与真机验证（用户自行验证）。预期：鸿蒙点顶栏最小化只弹 toast、不跳页、不进画中画；Android / iOS 最小化链路不变。

### 2026-12-09 鸿蒙通话记录无数据：原生引擎查询参数与旧 Store 通道均不可用（待复编）

- 现象：鸿蒙端的通话记录 tab 始终为空，Android / iOS 已有记录。
- **坑**：本端 `CallState.uts` 有两条记录数据通道，鸿蒙端都不能用。① `addListener({ store:'CallStore', name:'recentCalls' })` 与 `callAPI({ api:'queryRecentCalls' })` 走 `utssdk/app-harmony/index.uts` 的 `HybridBridge`，而 `@tencentcloud/atomicxcore` 5.3.6 的鸿蒙 `hybridapi` 只注册了聊天类 Store（Contact / GroupMember / Conversation / Message / Login / Search），没有 CallStore dispatcher，两条都是空操作；② `CallModule.stateChanged` 快照不带 `recentCalls`：反汇编同版本 `ets/modules.abc` 的 `CallStoreImpl.handleStateChanged` 只解 `callInfo` / `selfInfo` / `allParticipants` / `speakerVolumes` / `networkQualities`，`applyRecentCallsSnapshot()` 因此永远读不到数组。鸿蒙唯一可用来源是 `EngineBridge.call('CallModule.queryRecentCalls')` 的返回 `data`。
- 勘误（同日，回答「其他端怎么拿记录」时核实）：上文「Android / iOS 仍能靠旧 HybridBridge 的 CallStore 通道拿数据，鸿蒙没有该兜底」不成立，鸿蒙不是少了另一套架构。当前三端 SDK 的 `hybridapi/dispatcher` 都只有聊天类 + `LoginDispatcher`（Android `classes3.dex`、iOS `AtomicXCore`、鸿蒙 `ets/modules.abc` 逐项核对），`CallStore` 的 `callAPI` / `addListener(recentCalls)` 在三端都是历史残留；`CallStoreImpl.handleStateChanged` 也不解 `recentCalls`。Android / iOS 与鸿蒙一样靠 `EngineBridge.invoke('CallModule.queryRecentCalls', { resultType, count })` 的回包，差异是 Android 有 JNI 到 `com/tencent/cloud/tuikit/engine/atomic/internal/AtomicSQLiteDBHelper`、iOS 有 `AtomicSQLiteDBHelper`（`sqlite3`），鸿蒙 HAR 没有对应的 `AtomicSqlite` JSBind 注册方。
- 参数根因：同一个 `modules.abc` 的 `CallStoreImpl.queryRecentCalls(cursor, count)` 实际下发 `EngineBridge.call('CallModule.queryRecentCalls', JSON.stringify({ resultType: parseInt(cursor, 10) || 0, count }))`，再把 resolve 的 `data` 交给 `decodeRecentCalls()`（要求 JSON 数组、snake_case 字段）。源 `uniapp/hbuilderx/.../state/call/CallState.ts` 也是 `{ resultType: offset, count }`。本端 2026-12-04 的记录修复把 `invokeAtomicApi` 参数改成 SDK 公开接口的 `{ cursor, count }`，原生引擎读不到 `resultType`；Android / iOS 仍能靠旧 HybridBridge 的 CallStore 通道拿数据，鸿蒙没有该兜底，于是记录恒空。
- 修复：`state/call/CallState.uts` 的 `queryRecentCalls()` 保留旧 `callAPI` 通道，把原生引擎请求改回 `{ resultType, count }`（`cursor` 按整数偏移解析，空串 / 非数字按 0）；成功回包先解析 `data`、再回退 `message`，失败与解析到的行数都打 `[CallState] queryRecentCalls ...` 日志供真机复验。新增 `inviteeIdsOf()`：鸿蒙原生记录行的 `invitee_list` 是 JSON 字符串而非数组，先按数组键读，再按字符串用 `JSON.parseArray<string>` 解析，避免去电行显示成自己的 ID。
- 依据：`unpackage/dist/dev/app-harmony/oh_modules/.ohpm/@tencentcloud+atomicxcore@5.3.6` 的 `ets/modules.abc`（`ark_disasm` 静态反汇编）、`CallStore.d.ets`、`EngineBridge.d.ets` 与 `HybridBridge.d.ets`；`libatomicengine.so` 的 `call_record_handler.cc` / `CallRecord.db` / `SELECT * FROM call_record_table` 字符串确认记录由原生本地库提供。未做设备验证。
- 真机回包（17:31:11.991）：`EngineBridge CallModule.queryRecentCalls onError: -104, database not initialized` + `[CallState] queryRecentCalls failed: -104 unknown error`。说明 `{ resultType, count }` 已进到原生引擎，但 `call_record_handler.cc::LazyInitDatabase` 拿不到登录用户 ID 时不开库，查询被 `-104` 拒绝；静态核对 `libatomicengine.so` 的 `LazyInitDatabase` / `CallRecord database initialized:` / `CallRecord database creation failed for user:` 与 `-104` 分支一致。时序根因：`CallLauncher.startWatchingCall()` 在 `App.uvue onLaunch` 调 `useCallState()`，`bindEvent()` 于登录前就 `createModule` + 预热查询，首次必然撞上未开库。鸿蒙 `LoginDispatcher` 是 `EventManager` 唯一额外支持的 Store，`useLoginState().loginUserInfo` 可用。
- 补充修复：`bindEvent()` 增加 `loginUserInfo.userID` 的 `watch`，登录后触发一次 `queryRecentCalls(null)`；把原生查询拆成 `requestRecentCalls()`，对 `-104` 做 8 次、间隔 1s 的有界重试（`stopRecentCallsRetry()` / `scheduleRecentCallsRetry()`），成功或非 `-104` 错误时停表并复位，显式查询会取消在途重试并重新计数。`callAPI` 旧通道、快照订阅、删除与行解析不变。
- 未做：编译与真机验证（鸿蒙默认只做源码分析、本地静态检查与编译）。需真机确认：①日志出现 `[CallState] login user ready, query recent calls` 与 `[CallState] queryRecentCalls rows=`，`retry N/8` 收敛后不出现 `database still not initialized`；②通话后进入记录 tab 有行；③去电行显示被叫 ID、方向与时长正确；④左滑删除后列表与再次查询结果一致。若 8 次重试后仍 `-104`，抓 `CallRecord database initialized:` / `CallRecord database creation failed for user:` 与 `AtomicSqlite.init` 日志，判断是登录态未同步到 `CallRecordHandler` 还是该 HAR 未注册 SQLite 桥（本版本 `ets/modules.abc` 与 HAP 内均无 `AtomicSqlite` 字符串，属 SDK 侧能力缺口，不是本端能靠重试解决的）。

### 2026-12-09 鸿蒙控制面板按钮颜色不恢复：并发 animateTo 打断透明度动画（用户已真机确认）

- 现象：鸿蒙控制面板的麦克风 / 摄像头按钮，点一次后底圆不再恢复纯白；图标会随开关切换，只有底圆看起来是灰的。
- **坑**：ArkTS `BuilderNode` 里由普通 `Impl` 类驱动 `@Observed` 模型时，同一批属性上的多个 `UIContext.animateTo` 并发会互相打断属性动画：`reconcile()` 每次 `update()` 发 260ms 布局动画，新建格子又在 16ms 后发 260ms 淡入动画，首次挂载期间日志显示多次 `update()` 连续到达；被打断的 `cell.opacity` / `holder.contentOpacity` 渲染值停在 0.x，白色底圆被整体压暗，而 `Image` 的 src 是普通属性更新，图标仍能正常切换。这个表现极易误判成「`backgroundColor` 不刷新」或「`panelData` 没回流」。
- 关键判据（真机日志 17:03:18）：`[UTS-Harmony-CallControl] cell camera state on -> off` 与 `off -> on` 均打印；编译产物 `index.js` 中 `state` 字段与 `'on'` / `'off'` 常量正常，排除数据链；图标会变说明 `@ObjectLink` 属性通知正常。
- 依次排除、真机仍不白的假设：隐式 `.animation` 与显式动画混用；白色 `Column` 覆盖层的 `opacity`；`animateTo` 的 `onFinish` 不触发导致 `pressOpacity` 卡 0.6；`props watch` 不生效、需要点击后主动推送 `panelData`；`circleColor(this.cell.state)` 函数参数读取未注册依赖；`circleColor` 可观察字符串字段；`isOn` / `isHangup` 布尔三元；`If` 分支 + 常量颜色。
- 修复：`CallControlView.ets` 删除 `animate()` 及 `CallControlImpl` 内所有 `animateTo`，`reconcile()` 的布局、chrome、透明度改为同步赋值；新建格子直接 `opacity = 1`，移除格子 `opacity = 0`；每次 `reconcile()` 把 `pressOpacity` / `pressScale` 复位为 1 兜底；只保留 260ms `setTimeout` 用于从数组移除已删格子。颜色最终用 `If` 分支 + 常量（`COLOR_ON` / `COLOR_HANGUP` / `COLOR_OFF`），`update()` 保留 `lastPanelData` 去重，`state` 变化日志保留用于复验。
- 通用结论：鸿蒙 ArkTS 原生视图（`BuilderNode` + `@Observed`/`@ObjectLink` + 普通 Impl 类）不要用多个并发 `animateTo` 驱动同一批 `@Observed` 属性；状态正确性优先时全部同步赋值，需要过渡时收敛为单一动画作用域。排查「颜色不对但图标会变」先查透明度 / 动画打断，再查属性绑定和数据链。
- 验证：用户自行真机验证通过（「现在好了」）；助手未执行编译与运行验证（用户要求自行验证），`state` 诊断日志仍保留。

### 2026-12-09 鸿蒙来电响铃全屏背景图必须先下载到本地（用户已真机确认）

- 现象：鸿蒙来电响铃全屏页没有头像作为背景图，整页纯黑；前景头像用同一个 `avatarSrc` 却正常显示，与其他端不一致。
- 日志证据：`[IncomingRinging] backdrop src=https://web.sdk.qcloud.com/component/TUIKit/assets/avatar_03.png width=364 height=818 at uni_modules/callkit-uvue/components/CallView/CallView/IncomingCallView/IncomingRingingView/index.uvue:201`，且没有 `[IncomingRinging] backdrop error`。说明背景 `<image>` 确实拿到了网络 src，也没有触发加载失败回调。
- **坑**：鸿蒙 uvue 运行时的 `UniImageElementImpl` 会把 `<image>` 一直隐藏到 `onComplete` 且 `loadingStatus=0` 才显示；铺满全屏的大尺寸 `<image>` 直接喂 http(s) 时没有进入可见状态（运行时源码事实 + 现象推断，日志未给出加载完成回调）。前景小尺寸 `<image>` 用同一网络 URL 正常，所以「同一 URL 在别的 `<image>` 上能显示」不能作为全屏节点的判据，也不应靠 `@error` 是否触发来判断。
- 依次排除、真机仍纯黑的假设：背景缺 `:style` / 显式 px 宽高；`<image>` 绝对定位需要外层 `<view>` 包裹；百分比与行内 px 尺寸；`rgba(0,0,0,0.5)` 遮罩把整页盖黑（产物里编译为 `background-color: #00000080`，单独改成 `#000000` + `opacity: 0.5` 也不够）；webp / 本地默认图路径或格式问题；`avatarSrc` 本身加载失败。
- 修复：`IncomingRingingView/index.uvue` 新增 `backdropSrc`（初值 `defaultAvatar`），背景 `<image>` 改绑它；`watch(avatarSrc, ..., { immediate: true })` 先原样赋 `src`，`http` 开头再调 `utils/avatarCache.uts` 的 `downloadAvatar()`（`uni.downloadFile` 的 `tempFilePath`，模块级 `Map` 缓存），成功后把 `backdropSrc` 换成本地路径；回调里 `src != avatarSrc.value` 时忽略迟到结果。`@error="onBackdropError"` 与 `[IncomingRinging] backdrop ...` 日志保留用于复验。`index.scss` 的 `-backdrop` 固定 `750rpx × 1900rpx`，`-mask` 用 `background-color: #000000; opacity: 0.5;`；`backdropStyle` / `maskStyle` / 包裹 `<view>` / `-backdrop-image` 等实验全部删除。
- 通用结论：鸿蒙 uvue 全屏或超大 `<image>` 不要用网络 URL 作 src，先下载到本地临时文件再赋值；静态图标仍按 `icons.uts` 的相对路径走。
- 同批改动（未单独确认真机）：`arkts/call/FloatBanner.ets` 按 Android / iOS `FloatBannerManager` 对齐 84 高、8 top + 顶部 inset、12 侧距、18 圆角、44 头像/按钮、12 按钮间距、16 内边距、全屏 overlay 根 `HitTestMode.None`、300ms 滑入与阴影；`CallViewSupport.ets` 补 `readTopInsetVp(win)`，并删掉 `ClickEvent` 上不存在的 `stopPropagation()`。
- 验证：用户自行真机验证通过（「可以了」）；助手未执行编译与运行验证（用户要求自行验证），诊断日志仍保留。

### 2026-12-09 鸿蒙控制面板底圆改 If 分支常量颜色（未验证）

- 日志证据（真机 17:03:18）：`[UTS-Harmony-CallControl] cell camera state on -> off` 与 `off -> on` 均打印，说明 `panelData` 回流、`update()`、`reconcile()` 完全正常，`state` 确实回到 `on`；底圆仍不白，确认是 ArkTS 对 `Stack.backgroundColor` 的属性更新不生效，函数参数、字符串字段、布尔三元三种属性绑定写法均无效。
- 修复：`ControlCellView.build()` 把圆底按 `isOn` / `isHangup` 拆成三个 `If` 分支，每支创建完整 `Stack`，`backgroundColor` 用常量 `COLOR_ON` / `COLOR_HANGUP` / `COLOR_OFF`；颜色随分支结构切换，不再依赖属性更新，图标也随分支用最新 `icon` 重建。
- 保留 `state` 变化日志用于复验。
- 未做：编译与真机验证（用户要求）；需确认开态纯白、挂断红色、关态半透明白，以及快速连点时颜色与图标一致。
- 勘误：本条「确认是 ArkTS 对 `Stack.backgroundColor` 的属性更新不生效」的结论被推翻，属性绑定一直是正常的，真正原因是并发 `animateTo` 把透明度卡在中间值；实际根因见完成记录「并发 animateTo 打断透明度动画」。

### 2026-12-09 鸿蒙控制面板底圆颜色改布尔三元写法（未验证）

- 现象：上一条的 `circleColor` 可观察字段方案在 16:56 编译的新包上仍不生效；已核对产物 `.ets` 与源码一致、`UTS.JSON.stringify` 的 `state` 字段与常量值（`'on'` / `'off'`）都正常，图标依旧能变、底圆不变。
- 依据：工程内可工作的动态颜色都是「可观察布尔属性 + 三元选常量」（`call/callview/CallParticipantView.ets` 的 `gridCell`、`education/EduLoadingRender.ets` 的 `dark`），没有直接绑定字符串颜色属性的先例；且 `circleColor` 函数与字段同名。
- 修复：`ControlCellModel` 用 `isOn` / `isHangup` 两个布尔字段，`build()` 里 `.backgroundColor(this.cell.isOn ? COLOR_ON : (this.cell.isHangup ? COLOR_HANGUP : COLOR_OFF))`，`reconcile()` 中与 `icon` 同一路径同步赋值；删除 `circleColor` 函数与字段。同时在 `reconcile()` 加一行 `[UTS-Harmony-CallControl] cell <key> state <old> -> <new>` 日志，用于确认 `state` 是否真的到达原生层。
- 未做：编译与真机验证（用户要求）。若仍无白色，用该日志区分：`state on/off` 未打印则查数据链，已打印而颜色不变则需在 ArkTS 层改用 `If` 分支 + 常量颜色绕开属性更新。
- 勘误：日志随后证明 `state` 确实到达原生层，本条对属性绑定写法的推断及「改用 `If` 分支绕开属性更新」的下一步均不成立；实际根因见完成记录「并发 animateTo 打断透明度动画」。

### 2026-12-09 鸿蒙控制面板底圆颜色改为可观察字段（未验证）

- 关键现象（真机确认）：点击后**图标会切换，只有底圆颜色不变**。说明 `update(panelData)`、`configureCell` 与 `@ObjectLink` 属性通知都正常，问题只在底圆的依赖注册。
- 根因：`build()` 里 `.backgroundColor(circleColor(this.cell.state))` 把 `this.cell.state` 放在**函数参数**里读取，ArkTS 未给该元素注册 `@Observed` 属性依赖；`this.cell.icon` 是直接读取、依赖注册成功，所以图标变而底圆不变。此前围绕动画、白色覆盖层、props watch 的推断都不成立。
- 修复：`ControlCellModel` 新增可观察字段 `circleColor`，底圆直接 `.backgroundColor(this.cell.circleColor)`，`reconcile()` 中与 `icon` 同一条同步赋值路径设 `cell.circleColor = circleColor(item.state)`；保留删除隐式动画、按压同步恢复与 `lastPanelData` 去重。
- 撤销：`callcontrolview.vue` 的 `flushPanelData()` 与两个定时器已回退，该文件恢复原状。
- 未做：编译与真机验证（用户要求）。
- 勘误：本条「函数参数读取未注册 `@Observed` 属性依赖」的根因推断被推翻，`@ObjectLink` 依赖注册正常；实际根因见完成记录「并发 animateTo 打断透明度动画」。

### 2026-12-09 鸿蒙控制面板补点击后主动推送 panelData（已撤销）

- 现象：底圆直接绑定 `state`、去掉全部格子动画后，真机仍不恢复白色，渲染层可能性基本排除。
- 推断根因：`callcontrolview.vue` 只靠 `watch: panelData` 与 `onviewinit` 的一次 `update()` 把数据推给原生层；若 uni-app x 的 props watch 不生效，点击后原生层收不到新的 `state`，真机上看到的只是原生按压反馈变暗，因此只改 `CallControlView.ets` 无效。
- 修复：`callcontrolview.vue` 新增 `flushPanelData()`（读 `this.panelData` 调 `nativeView.update`），`onviewinit` 复用；`buttontap` 回调在 emit 后 16ms 与 1600ms 各推一次，分别覆盖响应式刷新与 `micOverride` 的 1500ms 回落，原生层 `lastPanelData` 去重保证重复推送无副作用。
- 未做：编译与真机验证（用户要求）。若仍不恢复白色，需真机日志确认点击后 `panelData` 的 `state` 字段与 `flushPanelData` 是否执行。
- 勘误：真机确认图标会随点击切换，说明 props watch 与 `update` 链路正常，本条推断不成立，相关改动已撤销；实际根因见上一条。

### 2026-12-09 鸿蒙控制面板按钮颜色改回底圆直接绑定（未验证）

- 现象：上一条方案在 16:31 编译出新包后，真机点击再点击仍不恢复白色，说明问题不在动画打断，而在白色 `Column` 覆盖层的 `opacity` 渲染 / 观察。
- 修复：底圆改回 `.backgroundColor(circleColor(this.cell.state))`，与图标 / 文案复用同一个已验证生效的 `state` 属性，只删除隐式 `.animation`；白色覆盖层及 `baseColor` / `onAlpha` / `circleBaseColor` / `circleOnAlpha` 全部删除，颜色无过渡动画。`handleCellTap` 按压反馈也改为 `setTimeout` 同步恢复，格子层不再有 `animateTo`，只保留面板级布局动画；`update()` 增加 `lastPanelData` 去重，避免重复数据触发多余动画。
- 勘误：上一条的 `baseColor` + `onAlpha` 覆盖层方案已废弃。
- 未做：编译与真机验证（用户要求）。若仍不恢复白色，需查真机日志确认第二次点击后 `panelData` 是否真的回到 `state: on`，问题就落在数据侧而非渲染层。

### 2026-12-09 鸿蒙控制面板按钮再点击仍不恢复白色（未验证）

- 现象：接上一条修复后，按钮点击一次再点击，颜色没有恢复白色。
- 推断根因：`reconcile()` 用单独的 200ms `animateTo` 切换白色覆盖层的 `onAlpha`，而点击后紧跟的 `update(panelData)` 又发起 260ms 布局 `animateTo`；`handleCellTap` 把按压回弹挂在 `animateThen` 的 `onFinish` 上，动画被打断时 `onFinish` 不触发，`pressOpacity` 停在 0.6，再次点击赋相同值不产生状态变化，回弹再也不会执行。颜色插值同样可能停在中途。
- 修复：`reconcile()` 把 `onAlpha` 与 `baseColor` 一起放到动画闭包外同步赋值，删除 `recolored`、200ms 颜色动画和 `COLOR_DURATION_MS`，颜色切换改为无过渡但终态确定；`handleCellTap` 回弹改回 `setTimeout(FRAME_DELAY_MS)` + 160ms `animateTo`，删除 `animateThen`。
- 勘误：上一条记录的 `circleColor` 单字段方案未落地，实际实现是 `baseColor` + 白色 `Column` 的 `onAlpha`。
- 未做：编译与真机验证；需确认麦克风 / 摄像头连续开关多次，开态始终纯白，快速连点时颜色与按压回弹都能回到终态。

### 2026-12-09 鸿蒙控制面板按钮关再开后底色变浅（待复编）

- 现象：鸿蒙下麦克风、摄像头等按钮先关后开，按钮的白色底圆比正常的浅。
- 数据侧已排除：`CallControlPanel/index.uvue` 中 `state` 与 `icon` 都取自同一个 `isMicOn` / `isCameraOn`，key 不变，单元格不会重建。
- 推断根因（未经真机复现确认）：`CallControlView.ets` 的底圆用隐式 `.animation({200ms})` 驱动 `backgroundColor`，同一个单元格又被两次显式 `animateTo` 重渲染，一次是 160ms 的按压回弹，一次是 260ms 的布局动画。隐式和显式动画混用时，ArkUI 可能打断颜色插值。关→开是从白 20% 变到白 100%，一旦中途停住，就会表现为“变浅”。按压起点在动画闭包外直接赋值，也可能留下未结束的透明度动画。
- 修复：`ControlCellModel` 新增可观察字段 `circleColor`，底圆直接绑定它，并删除隐式 `.animation`。`reconcile()` 中新建的格子直接取目标色；已有格子如果颜色有变化，就在单独的 200ms `animateTo` 里切换，时长对齐 iOS `UIView.transition(0.2s)`。`handleCellTap` 的按压起点改到时长为 0 的 `animateTo` 里设置，先停掉同属性上正在进行的动画。
- 需要真机确认：麦克风 / 摄像头连续开关多次，开态始终是纯白底圆；快速连点时底圆颜色和按压回弹都能回到终态。

### 2026-12-09 鸿蒙图标路径修复 + 悬浮窗改系统画中画（待复编）

- 现象：①鸿蒙控制面板按钮、多人通话等待动画、麦克风/网络角标都没有图标；②点最小化后，没有悬浮窗、没有申请权限，也没有跳到设置页。
- 图标根因：鸿蒙 `getStaticResourcePath` 原样返回 `/uni_modules/...`，ArkTS 侧 `normalizeImageSource` 再拼成 `file:///uni_modules/...`，这个路径在设备上不存在。核对编译产物，资源实际位于 `resfile/uni-app-x/apps/<appid>/www/uni_modules/callkit-uvue/static/icons/*.png`。
- 图标修复：`index.uts` 新增 `readAppResRoot()`，用 `fs.listFileSync(resourceDir + '/uni-app-x/apps')` 取唯一的 appid 目录并缓存；`getStaticResourcePath` 返回 `file://<resourceDir>/uni-app-x/apps/<appid>/www<path>`，做法与运行时 `runtime/helper/io.ets::getResourceStr` 相同。不以 `/` 开头的输入（`file://`、http(s) 等）原样返回；取不到根目录时打 `getStaticResourcePath unresolved` 并原样返回。
- 悬浮窗依据：`ohos.permission.SYSTEM_FLOAT_WINDOW` 的级别是 `system_basic`，授权方式是 `system_grant`，三方应用不能申请，设置里也没有可以跳转的授权项。原生鸿蒙 `harmony/call/.../manager/PipManager.ets` 已经写好了完整的画中画实现，但用 `PIP_DISABLED = true` 硬关闭，`isSupported()` 恒返回 false，全工程也没有调用 `enter()` 的地方，所以原生鸿蒙版本身没有最小化入口。按决定改走系统画中画（`@ohos.PiPWindow`）。
- 悬浮窗修复：
  - 新增 `arkts/call/CallPipManager.ets` 单例：用 `canIUse('SystemCapability.Window.SessionManager')` 判断是否支持；模板用 `PiPTemplateType.VIDEO_CALL`；提供 `enter` / `exit` / `destroy`，无视频画面时用占位 `XComponentController`；收到 `ABOUT_TO_STOP` 且不是自身调用 `stopPiP` 触发的，就走 `EngineBridge.call('CallModule.hangup')` 挂断，与原生 `handleAboutToStop` 一致。
  - 取画面：`TUIVideoView.ets` 透传 `XComponentController`；`CallParticipantView.ets` 用模块级 `pipControllers` 按 viewId 保存（不放进 `@Observed` 模型，避免原生对象被观察代理包装），`dispose()` 时删除；`CallRenderView.ets` 的 `getPipController()` 在 Grid 下优先选非本人格子，在 Float 下优先选远端画面。
  - `index.uts`：`startFloatView` 用模块级 `activeCallRender`（`CallCoreView` 构造时赋值，`destroy()` 时只清同一实例）取 controller 后调 `CallPipManager.enter`，成功回 `(0, 'harmony pip started')`，失败回 `(-1, 'harmony pip unsupported')`；`stopFloatView` 调 `exit()`；补上缺失的导出 `handOverCameraPreview(): boolean`，返回 `false`。
  - `CallView/index.uvue`：新增 `keepsCallPageOnMinimize()`，只在 `APP-HARMONY` 返回 true。最小化成功后鸿蒙不执行 `navigateBack`，保留通话页，PiP 才能继续取到当前画面。
- 未做：编译和真机验证。ArkTS 严格模式下需重点确认：`fs.listFileSync` 在 UTS 内的类型、`canIUse` 是否可用、`PiPWindow.create` 的配置字段。
- 行为风险：App 在前台时调用 `startPiP` 是否会被系统接受未验证；如果系统要求退到后台才生效，「保留通话页」的策略需要重新设计（例如改为在 `onAppHide` 时进入 PiP）。
- 需要真机确认：①控制面板、等待动画、麦克风/网络角标、横幅的图标都能显示，日志里没有 `getStaticResourcePath unresolved`；②最小化后进入系统画中画并显示对端画面，音频通话时显示占位画面；③在画中画里点关闭会挂断，点还原能回到通话页；④通话结束后画中画自动关闭。
- 勘误（同日）：按用户决定鸿蒙先不支持悬浮窗，本条悬浮窗部分（含 `CallView.keepsCallPageOnMinimize()`、上述②③④与「行为风险」）已下线，见完成记录「鸿蒙暂下线悬浮窗、最小化入口改弹『暂不支持最小化』」。图标路径修复与根因结论仍有效，相关 ArkTS 代码保留但不可达。

### 2026-12-08 鸿蒙 callview 对齐 iOS / Android（待复编）

- 现象：鸿蒙 `call-core-view` 只按 `participantAvatars` 列格子，用 `Flex wrap` 宫格，无 Float 大小窗交换、无聚焦、无等待动画/音量/网络角标、无模板自动切换；`layoutTemplate` 声明为 Object 后再 `JSON.stringify`，造成二次编码。`call-control-view` 从顶部排布，底色为 `#661E212A` 整块，按钮尺寸与点按反馈和 iOS 不一致，`insetchange` 只在挂载时上报一次。
- 依据：iOS `swift/call/CallRenderView.swift`、`callview/*.swift`、`CallControlView.swift`；Float 交换不重建渲染面参照 Android `CallRenderView.kt`。
- 渲染（`call-core-view`）：
  - `callcoreview.vue` 的 props 统一为 String，`layoutTemplate` 默认 `Grid`；`onviewinit` 中依次调 `setLayoutTemplate` / `setWaitingAnimation` / `setVolumeLevelIcons` / `setNetworkQualityIcons` / `setParticipantAvatars` 后再 `mount()`，watch 只同步变化的那一项。`index.uts::CallCoreView` 去掉 `update(5 参)`，改为 5 个同名转发方法。
  - 新增 `arkts/call/callview/CallStateStore.ets`：用 `EngineBridge.subscribe` 订阅 `CallModule.stateChanged` 和 `DeviceModule.*`，维护 activeCall / selfInfo / allParticipants / speakerVolumes / networkQualities / camera / microphone / isFrontCamera 快照，observe 时立即回调，值变化时去重。字段名和枚举值与 `state/call/CallState.uts`、`types/call/enumValues.uts` 一致。
  - 新增 `callview/CallGridGeometry.ets`：逐行移植 iOS 宫格几何（矩阵/聚焦两种排布、单行垂直居中、内容外轮廓四角圆角 12、`captionTop`）。
  - 新增 `callview/CallParticipantView.ets`：单个格子包含视频、头像、模糊背景（blur 40 + `#8022262E`）、等待动画、昵称、麦克风/网络角标，显隐规则与 iOS `CallParticipantView` 一致。本端调 `DeviceModule.openLocalCamera`，远端调 `CallModule.startRemoteView` / `stopRemoteView`，按 user→viewId 做引用计数。
  - 重写 `CallRenderView.ets`：Grid 支持排序/首位/聚焦点击、250ms 过渡、zoom-pop、成员进出场；Float 支持 120×180 小窗（top 100 / end 20 / 圆角 12），接通后才可交换，交换只改 frame 和 zIndex，cells 顺序固定，不重建 XComponent。模板自动切换与 iOS `subscribeTemplateSwitch` 一致（多人退回 1v1 时不切回 Float）。Pip 按 Float 处理。
- 控制面板（`call-control-view`）：重写 `CallControlView.ets`，以 iOS `CallControlView.swift` 为准：
  - 内容块贴底，`blockTop = 高 − (48rpx + 底部 inset) − 内容高`。
  - 面板底色白 8%，只有上两角圆角 44rpx，顶边为内容块顶减 28rpx，一直延伸到底部。
  - 行高 primary 116（有 label 时 +54）、secondary 104、mini 92，行间距 52。
  - 圆按钮贴 cell 顶部：带 label 时直径 116，否则按 cell 高度取 104 或 92；图标尺寸按直径是否 ≥116 取 52/44，hangup 取 100/92。cell 宽 `max(直径, 144rpx)`，按槽位中心定位；mini 行首项为箭头时，左边距 20 + 箭头槽 56，其余项等分。
  - chevron 半宽 11.5、半高 4.5、线宽 6，白 90%，圆头。
  - 按 key 逐个 cell 增删，淡入淡出；整体动画 260ms easeInOut；hidden 态整体透明度 0 并下移 60rpx，且不可点；spacer 不可点（点击落到 surfacetap）。
  - 点按反馈：缩放 0.92、透明度 0.6，160ms 回到 1。
  - rpx 按组件实际宽度 /750 换算，不再固定 375vp。
  - `index.uts` 改为注入 `readBottomInset` 作为 reader，挂载和尺寸变化时重新读取，变化 ≥0.5 才上报 `insetchange`，布局用的也是同一个 inset。
- 有意偏离 iOS 的一处：iOS 新 cell 的 frame 初始为零，进场时会从左上角飞入，鸿蒙改为直接放在目标位置再淡入。
- 未做：编译和真机验证；`@tencentcloud/atomicxcore` 鸿蒙源码不在本机，`DeviceModule.openLocalCamera{isFront,view}`、`CallModule.startRemoteView{userId,view,streamType}` 的参数形态和 `DeviceModule.*` 通道名只能按 JS 侧用法推定。ArkTS 严格模式下需要重点确认：`Polyline.points` 的元组类型、`area.globalPosition` 的 `as number`、`JSON.parse(...) as 接口`。
- 需要真机确认：①1v1 音频/视频的主叫等待、被叫响铃、接通；②视频接通后点小窗交换，画面不黑屏；③多人宫格 2–9 人布局、点格聚焦/取消、成员加入和离开的动画；④字幕区随 `captiontopchange` 跟随画面下沿；⑤控制面板单排/双排/mini 行的位置与背景、沉浸态隐藏后点空白能切回、底部手势条区域不遮挡按钮。

### 2026-12-08 被叫从后台回前台横幅与待接听页同时出现（待复编）

- 现象：被叫来电期间从后台回到前台，原生来电横幅与通话页的待接听界面同时渲染。
- 依据：原生 `CallLauncher.swift` 在 `didBecomeActive` 时由 `restoreIncomingUIIfNeeded` 对"被叫 + 响铃"重新 `routeToCurrentState`，横幅仅在 `expandedIncomingCallId != callId && !callWindow.isShowing` 时出现，否则走通话窗口，二者互斥；窗口浮动时 `showCallViewIfNeeded` 不再拉起。uni-app 有两处偏离：①`onAppShow` 只走画中画恢复，`pipRestorePending` 在被叫响铃且横幅已显示时也会为真，回前台直接 `enterCallPage()` 而不收横幅；②`uni.navigateTo` 异步，后台来电已发起跳转但页面未入栈时 `isOnCallPage()` 为假，再次路由会补出横幅，原生 `callWindow.isShowing` 同步置位无此窗口期。
- 修复：`CallLauncher` 新增 `isIncomingWaiting()`；`onAppShow` 在被叫响铃时改为重新 `updatePageByCallState()` 并跳过画中画恢复，对齐 `restoreIncomingUIIfNeeded`。`updatePageByCallState` 的被叫响铃全屏分支在跳转前记 `expandedCallId = callId`，以此代替原生 `callWindow.isShowing`，同一通来电不再回落横幅；悬浮窗激活时不再 `enterCallPage()`，与已接听分支一致。
- 附带覆盖：横幅资料等待（800ms）期间切后台导致横幅未出，回前台会重新补出横幅。
- 未重跑 HBuilderX 打包与真机验证，需确认：①前台来电出横幅 → 切后台 → 回前台，仅横幅；②后台来电 → 回前台，仅待接听页；③横幅点开待接听页 → 切后台 → 回前台，仅待接听页；④被叫响铃切悬浮窗 → 切后台 → 回前台，仍为悬浮窗。

### 2026-12-08 iOS 切后台铃声无声（待复编）

- 现象：iOS 响铃或拨号音播放中切到后台，铃声听不到。
- 依据：`Ringtone.uts` 用 `uni.createInnerAudioContext()` 播放，`onAppHide` 未主动停铃声，但 InnerAudioContext 的音频会话不受业务控制，后台或 TRTC 开麦接管 AVAudioSession 后会被系统静音（`CallRingtonePlayer.swift` 注释已记录"在播放但无声"）。原生 `ios/call/.../Call/Ringtone.swift` 用 `TXAudioEffectManager.startPlayMusic` 播放，与通话共用音频会话。iOS 桥接实现曾存在，`629ec0f57` 改为空实现时未说明原因。
- 修复：恢复 iOS `playCallRingtone` / `stopCallRingtone` 调用 `CallRingtonePlayer`；`CallRingtonePlayer.play` 增加 `fallbackPath` 与播放代际，`onStart` 失败时改播内置铃声并忽略迟到回调，对齐原生 `Ringtone.startTone`。`playCallRingtone` 三端签名统一增加可选 `fallbackPath`，Android / 鸿蒙行为不变。`Ringtone.uts` 在 `APP-IOS` 下改走桥接，其他平台仍用 InnerAudioContext。
- 未确认：自定义铃声若为沙箱绝对路径，`UTSiOS.getResourcePath` 是否原样返回；若被改写，会回退到内置铃声。
- 不覆盖的情况：App 已被系统挂起时来电，JS 不运行，需依赖 VoIP 推送 / 系统 CallKit 响铃。
- 未重跑 HBuilderX 打包与真机验证，需确认：主叫拨号音、被叫响铃在前台切后台后持续出声；接听、拒接、挂断后停止；日志可见 `[CallRingtonePlayer] startPlayMusic onStart code=0`。

### 2026-12-08 iOS 被叫切悬浮窗后退后台画中画无画面（待复编）

- 现象：被叫切到悬浮窗后退到后台，系统画中画不显示画面。
- 依据：`ios/call/CODE_MAP.md` 的真机结论——TRTC 画中画控制器在进房成功时 `Start`，此后不再重新取流；被叫的远端视图绑定晚于进房，退后台即纯黑。原生打开悬浮窗会重建 SDK core view 并顺带触发 pip `Stop`→`Start`，所以原生切悬浮窗后正常；uni-app 悬浮窗用自建 `CallRenderView`，不会触发重启。原生文档记录的「接听 1s 后重启」修复在当前原生代码中已不存在，只在文档中保留。
- 修复：`CallLauncher` 新增 `restartPictureInPicture()`，`CallView.minimizeToFloatWindow` 在悬浮窗启动成功后调用。仅 iOS、仅已接听时生效；延迟 `PIP_RESTART_DELAY_MS`（500ms）等悬浮窗远端视图绑定后，在前台、同一通电话、仍已接听且已配置画中画时，先发 `enable:false` 再走 `updatePictureInPicture()` 重新下发开启配置。退到后台后不再重启，避免关掉已出现的画中画。
- 不覆盖的情况：被叫响铃态尚未进房，TRTC 画中画控制器未启动，后台无画面属引擎时序限制（与原生一致），本次不处理。
- 未重跑 HBuilderX 打包与真机验证，需确认：被叫接听后切悬浮窗、等待 1s 以上再退后台，画中画显示对端画面或头像；日志可见 `[CallPiP] restart controller` 后依次发送 `enable:false` 与 `enable:true`。

### 2026-12-08 被叫响铃页悬浮窗按钮无响应（待复编）

- 现象：被叫响铃页点击顶栏悬浮窗按钮没有任何反应。
- 根因：`IncomingCallView` 里的 `TopBarView` 只接了 `@invite`，没接 `@pip`；`CallView` 里的 `IncomingCallView` 也没有 `@pip`。按钮发出的 `pip` 事件无人处理。
- 修复：`IncomingCallView` 声明 `pip` 事件，并把 `TopBarView` 的 `@pip` 转发出去；`CallView` 给 `IncomingCallView` 接 `@pip="minimizeIncomingToFloatWindow"`，以非沉浸态调用已有的 `minimizeToFloatWindow(false)`，与主叫 / 通话中共用同一条最小化链路（启动悬浮窗 → 交接相机预览 → 返回上一页）。对齐原生 iOS「响铃态可最小化」。
- 未重跑 HBuilderX 打包与真机验证，需确认：被叫响铃页点悬浮窗按钮后悬浮窗出现并返回上一页，点击悬浮窗回到响铃页，响铃页接听 / 拒接正常。

### 2026-12-08 iOS 视频主叫等待态退后台画中画自动消失（待复编）

- 现象：iOS 视频通话主叫等待对方接听时切到后台，系统画中画显示片刻后自动消失；接通后退后台正常。
- 根因：`buildPictureInPictureEnableRequest` 只下发一个全屏 region。视频主叫等待态选中的是本人（本地摄像头），退后台后 iOS 中断摄像头采集，本地视频流停止；TRTC 13.5 在唯一 region 的视频流停止时会直接关闭画中画，重发配置拦不住。接通后选的是对端，对端流在后台不停，所以不复现。原生 iOS `PictureInPictureFeature`（见 `ios/call/CODE_MAP.md`，2026-12-02）已用 dummy 垫底 region 解决，uni-app 未对齐。
- 修复：对齐原生，下发两个全屏 region：先放 `userId = 'dummy'` 的垫底 region（无码流，始终保留占位），再放真实选中用户的 region 完全覆盖在上面；两者都使用选中用户的头像作 `backgroundImage`。region 字段构造抽到 `buildPictureInPictureRegion(regionUserId, avatarUserId)`。
- 选人、去重与后台重试逻辑不变。未重跑 HBuilderX 打包与真机验证，需确认：视频主叫等待态退后台画中画常驻（显示本人画面或头像）、接通后退后台显示对端、多人按音量切人正常。

### 2026-12-08 AITranscriber 清理无用代码与排版文件改名（待复编）

- 删除未挂载的 `TapHintPill/`（`index.uvue` + `.scss`）及仅它使用的 `call.ccTapHint`，同时删除无引用的 `call.ccEnableSub`；`useTranscription()` 返回值移除无人使用的 `startOrStopTranscription` 字段（`CallLauncher` 继续直接导入模块级函数）。
- `TranscriptView` 只用 `rows` 计算一次 `buildCaptionRow`，`activeRows` 改为过滤 `rows` 中非退场行，`isFirst` 与高度结果不变。
- `TranscriptView/transcriptState.uts` 改名为 `transcriptLayout.uts`（文件只含排版纯函数与常量，不含状态），同步 `TranscriptView` 导入与 `FILE_MAP.md`。
- 残留引用静态核对通过；未重跑 HBuilderX 打包与真机验证，需确认字幕卡显示、退场动画与超高裁剪正常。

### 2026-12-08 CallLauncher 去重与画中画多人判定统一（待复编）

- `acceptIncoming` / `rejectIncoming` 合并到 `runWithAnswerLock(action)`：加锁、先设兜底定时器、构造 `CallCompletion` 回调后再执行 SDK 调用。
- 新增 `findParticipant(userId)`，替换 `getBannerInviter`、`readPictureInPictureCameraOpened`、`loadPictureInPictureAvatars` 三处按 id 查参与者的写法。
- `utils/callMultiMode.uts` 抽出普通函数 `isMultiCall()`（`allParticipants.length > 2`），`useIsMultiCall()` 改为包装它；`CallLauncher` 画中画的多人判断由 `chatGroupId || inviteeIds.length > 1` 改用 `isMultiCall()`，与界面同源，`readPictureInPictureKey` 移除不再参与判断的 `chatGroupId`。
- 开/关画中画请求共用 `buildPictureInPictureRequest(params)` 包装 `{ api, params }`。
- 括号配对、未使用变量、注释与连续空行静态核对通过；未重跑 HBuilderX 打包与真机验证，需确认接听/拒接防重、来电横幅主叫信息、iOS 多人与单人画中画选人正常。

### 2026-12-08 CallLauncher 设备释放、防重与悬浮窗收尾修正（待复编）

- 设备释放不再只依赖 `onCallEnded`：`updatePageByCallState` 在 `callId` 清空且本类仍持有摄像头、麦克风或音频路由时补调 `releaseCallDevices()`；`receiveCallEnded` 解析事件失败时仍释放设备，只跳过结束提示。避免 `didOpenCamera` / `didOpenMic` 残留导致下一通不开设备。
- `acceptIncoming` / `rejectIncoming` / `hangup` 的兜底定时器移到 SDK 调用之前，SDK 同步回调 `fail` 时不再留下孤立定时器提前解开下一次锁。
- 状态变为 `none` 时只在 `floatWindowActive` 为真才 `stopFloatWindow()`，避免 Android 原生 `stopFloatView` 在后台未开悬浮窗时把应用拉回前台。
- `isIOSPlatform()` 首次读取后缓存；新增 `readCallId()` 收敛 `callId` 读取；AI 转写 watch 复用 `readCallStateKey()` / `readStatusKey()`。
- 括号配对与残留写法静态核对通过；未重跑 HBuilderX 打包与真机验证，需确认挂断后再次通话设备正常、后台被叫被取消时应用不被拉起、悬浮窗挂断后正常关闭。

### 2026-12-07 实时字幕卡对齐交互稿（待复编）

- `ActiveCallView` 的字幕占位改由 `allParticipants` 当前人数派生：3 人或 5 人以上显示字幕位，4 人 2×2 不显示；单人仍只在接通后显示字幕卡。
- 多人等待阶段保留空字幕位，不再叠加文字；接通后由 `TranscriptView` 在原位显示默认提示与字幕流，设置入口仍是卡片本体，不再挂 `TapHintPill` 浮层。
- 多人字幕位上沿改为消费 `captiontopchange` 计算出的 `captionTopRpx`，最大高度按同一上沿与操作区高度计算；4 人不进入字幕布局。
- `TranscriptView` 的消息 watch 补 `deep: true`，与源端保持一致；`git diff --check` 通过，未重跑 HBuilderX 打包与真机验证，需确认字幕流实际显示、卡片点击与 3/4/5 人布局。

### 2026-12-07 多人判定统一以 allParticipants 为准（待复编）

- 用户明确要求不要用拨号侧 `calleeIDs` 维护多人 UI，`allParticipants` 已包含当前通话人数。
- 撤销拨号页 `markOutgoingMultiIntent()` 注入，`utils/callMultiMode.uts` 删除 latch、意图与 `activeCall` 字段判据，`useIsMultiCall()` 直接返回 `allParticipants.value.length > 2`，主叫与被叫同源。
- 静态核对：拨号页与 utils 均无 `markOutgoingMultiIntent` / `latched*` 残留；`CallState.uts` 的 `handleStateChanged` 以 `payload.allParticipants` 填充同一份 ref。未重跑 HBuilderX 打包与真机验证，需确认主叫/被叫、语音/视频多人阶段均显示宫格，且不再叠加单人浮层。

### 2026-12-07 被叫多人判定同步修正（待复编）

- 用户反馈被叫也存在多人被判单人的问题。上一版把新 `callId` 到来时的 latch 初值设为「主叫意图或 false」，被叫会被初始 false 锁住，若首个快照缺 `inviteeIds` 就补判不回来。
- 改为每个新 `callId` 先把 latch 重置为 false，再在同一轮计算里用「主叫意图 / `chatGroupId` / `inviteeIds.length > 1` / `allParticipants.length > 2`」统一判定；被叫不读主叫意图，但仍可用回推判据补判 true。已核对 `IncomingRingingView` 的 `otherAvatars` 聚合了 `allParticipants + inviteeIds`，`showOthers` 只依赖 `isMulti && otherAvatars.length > 0`，无需另改。
- 未重跑 HBuilderX 打包与真机验证，需确认被叫多人来电显示其他头像、接听后不叠加单人浮层。

### 2026-12-07 多人主叫判定改用拨号侧意图（待复编）

- 前两次只改 latch 写法（`!isMulti` 条件、ref → 普通模块变量）均未解决：多人主叫仍偶发单人浮层，语音通话始终单人样式。
- 根因是 `isMulti` 三个判据（`chatGroupId` / `inviteeIds.length > 1` / `allParticipants.length > 2`）都来自 SDK 回推的 `activeCall`，呼叫阶段这些字段可能尚未到达。
- `callMultiMode.uts` 新增 `markOutgoingMultiIntent()`，拨号页 `startCall()` 在 `callState.calls()` 前用 `calleeIDs.length > 1` 设置意图；新 `callId` 到来时，主叫用该意图初始化 latch，被叫仍从 false 起，随后仍允许三个回推判据补判 true。
- 静态核对 475 个源文件 import 全部可解析；未重跑 HBuilderX 打包与真机验证，需确认多人主叫（含语音、含二次呼叫）显示宫格且无叠加浮层。

### 2026-12-07 多人主叫取消后二次呼叫叠加单人浮层（待复编）

- 用户反馈首次多人主叫正常，取消后第二次呼叫时多出一个头像 +「呼叫中」。「呼叫中」文案只来自 `OutgoingOverlay` 的两个子浮层，说明第二次 `isMulti` 判成了 false。
- `utils/callMultiMode.uts` 的 latch 在目标端被改成响应式 `ref`，并在 computed 内写入自身依赖的 ref，second call 的重新求值不可靠；改回源端的普通模块变量（保留单一共享 computed 的改造），让 `activeCall` 变化时稳定重算。
- 未重跑 HBuilderX 打包与真机验证。若复现仍在，需取第二次呼叫时 `activeCall.callId` / `chatGroupId` / `inviteeIds` 与 `allParticipants.length` 的实际值，判断是否为 SDK 多人字段延迟到达。

### 2026-12-07 多人主叫阶段恢复多人宫格（待复编）

- 用户反馈多人通话发起后主叫阶段仍是单人 UI。根因是 2026-12-04 修「多人通话白屏」时把 `ActiveCallView` 的 `v-if="!connected && !isMulti && callId.length > 0"` 去掉了 `!isMulti`，让多人呼叫也走只显示一个被叫头像的 `OutgoingOverlay`；源工程在该阶段不显示浮层，直接露出底层 `CallRenderView` 多人宫格。
- 恢复 `!isMulti` 条件。白屏另外三处修复仍在：`utils/callMultiMode.uts` 的单一共享 computed、`CallGridView.kt/.swift` 的 `seedParticipants()` 兜底且不因 `selfId` 为空早退、`CallGridLayout.kt` 的 `getOrNull` 越界保护，故恢复后不应重现零格子白屏。
- 未重跑 HBuilderX 打包与真机验证，需确认多人主叫阶段宫格正常显示且无白屏。

### 2026-12-07 主叫浮层背景头像铺满全屏（待复编）

- 用户反馈主叫时语音通话、或视频通话未开摄像头，背景头像没有铺满全屏。
- `AudioCallingOverlay` / `VideoCallingOverlay` / `OutgoingOverlay` 的背景图与遮罩只靠 `absolute` + `top/left/right/bottom: 0`，`<image>` 没有显式尺寸；改为 `top/left: 0` + `width/height: 100%`，并同步给整条定位链上的容器与遮罩，写法与 `CallView/index.scss` 一致。
- 被叫链路同样处理：`IncomingCallView` 的容器、`IncomingRingingView` 的根容器、背景图、遮罩与渐变层补齐显式宽高。
- 未重跑 HBuilderX 打包，需真机确认主叫与被叫背景图铺满效果。

### 2026-12-07 Kotlin error17 修复：通话记录左滑（待复编）

- `pages/call/components/CallHistoryPanel/index.uvue` 的 `@touchstart` / `@touchmove` / `@touchend` 显式传 `$event`，UTS 把模板里的 `$event` 推断为 `Any`，传给声明为 `UniTouchEvent` 的形参触发 error17。
- 三个处理函数首参改为 `any`；首轮只改处理函数后，报错移到 `readPoint(e)` 这个 `any` → `UniTouchEvent` 的实参，因此 `readPoint` 也改为接收 `any` 并在函数内 `as UniTouchEvent` 后读取坐标。与工程内 `CallControlPanel` / `CallRenderView` 处理原生事件回包的写法一致。
- 未重跑 HBuilderX 打包，需重新编译确认。

### 2026-12-07 iOS 基座编译报错修复（待复编）

- `CallStateStore.swift` 的四个订阅把本地 `EngineBridge.subscribe(_ event:)` 误写成底层 `AtomicXCore.EngineBridge.subscribe(event:)`：首参改无标签字符串，返回值类型从 `SubscriptionToken` 改为本地包装返回的 `String` 订阅 ID。
- 四处 `AtomicCoreBridge.parseJSON` 改为 `EngineBridge.parseJSON`；本地 `AtomicCoreBridge` 只做 `parseParams`，JSON 解析在 `EngineBridge`。
- `swiftc -frontend -parse` 语法检查通过；HBuilderX iOS Appstore 真机打包未复跑，需重新提交打包确认。

### 2026-12-07 components 目录结构对齐源工程（未编译）

- 按用户要求，`callkit-uvue/components` 的目录层级对齐 `tuikit-call/components`：`CallView` 下恢复 `Bottom/`、`Top/`、`CallView/` 及 `ActiveCallView/CallRenderView`、`IncomingCallView/IncomingRingingView/IncomingControls` 的嵌套；`CallKitConfig` / `CallLauncher` / `Ringtone` 从 `X/index.uts` 改为顶层 `X.uts`；`Common/CallToast/index.uts` 改为 `useCallToast.uts`。
- 按移动后位置重写 85 处 import（79 处相对路径 + 6 处 `pages/call/**` 的 `@/uni_modules/.../CallToast/index.uts` 别名）；静态校验 478 个源文件的相对与 `@/` 别名 import 全部可解析，未执行 HBuilderX 编译。
- 保留有意差异：`components/AITranscriber/locales/` 仍是合并后的单份 `aiZhCN` / `aiEn`，不拆成源工程四个组件各自的 `locales/`（词条重复）；`TopBarView`、`IncomingRingingView`、`InputDialogSheet` 在目标端补了各自 `locales/` 以满足全部可见文案走 i18n。理由已写入 `FILE_MAP.md` 第四节开头的转换规则。

### 2026-12-04 交互稿对齐：语音页留白、多人白屏、通话记录还原（未复编）

- 用户反馈三项：`语音通话的view 还是和底部有距离`、`发起多人通话会白屏`、`通话记录处的操作和UI 没有还原设计稿`。

- **语音页底部留白**：`AudioCallingOverlay` / `VideoCallingOverlay` / `IncomingRingingView` 的背景 `<image>` 都用 `backdropStyle` 把 `width/height` 写成 `uni.getSystemInfoSync().windowWidth/windowHeight` px，覆盖了各自 scss 的 `position:absolute; inset:0`；父容器是全屏时背景比容器矮，底部露出容器纯色。此前只删过 `CallRenderView` 的视频层 px 覆写，这三个 overlay 遗漏。现删除三处 `backdropStyle` computed 与模板绑定，背景完全跟随父容器。`controlPanelMetrics.uts` 里把 inset 计入容器高度属于控制栏定位，不是背景留白，本次不动。

- **多人通话白屏**（四处叠加）：
  1. `ActiveCallView` 的 `v-if="!connected && !isMulti && callId.length > 0"` 让多人呼叫等待阶段不渲染 `OutgoingOverlay`，只剩尚未有参与者的空白网格 → 去掉 `!isMulti`。
  2. `utils/callMultiMode.uts` 原先每次 `useIsMultiCall()` 都新建 computed，却共用模块级 `latchedCallId` / `latchedMulti`，三处求值时机不同会互相重置 latch → 改为单一共享 computed，首次调用时惰性 `useCallState()`，保持 SDK 初始化时机不变。
  3. `CallGridView.kt` / `CallGridView.swift` 的 `if (active.isEmpty() || selfId.isEmpty()) return emptyList()` 把 `seedParticipants()` 根据 `inviterId + inviteeIds` 生成的兜底格子丢弃；刚发起时 `selfInfo.id` 常为空 → 零格子纯背景。现只在 `active.isEmpty()` 时早退，`selfId` 为空时不强行置顶、直接用 `active` 顺序。
  4. `CallGridLayout.kt` 的 `onMeasure` / `onLayout` 用 `geometry.frames[index]`，frames 少于 cells 时越界崩溃；改 `getOrNull(index) ?: return@forEachIndexed`，并在 `width <= 0` 时用 `metrics.widthPixels` 兜底算 geometry，避免首帧算出空 frames。

- **通话记录还原**：原实现用长按展开一个带「删除」文字的红块、副行是 `去电 · 视频通话 03:12`、右侧排版切换只是静态文字、无分组、无跟手。按 `code-map.md` §5.14、`flow-design.md` §25、`scripts/call-general.js`、`styles/general-entry.css` 与 `scripts/icons.js` 重写 `pages/call/components/CallHistoryPanel/`：
  - 筛选下划线 tab（全部 / 未接）+ 行末「全部显示 ▾」⇄「按时间分类 ▾」切换；`flat` 默认单卡不写组标题，`day` 按今天 / 昨天 / 更早分组；`logTime()` 口径随排版走（flat 只有今天 `HH:mm`，day 今天/昨天 `HH:mm`，其余 `MM-DD`）。
  - 行结构 = `.history-row-wrap`（relative + overflow hidden）+ 底层 56px 红框（仅一枚居中 28px 白色 `trash` 图标，由 `icons.js` 的 `trash` 定义导出 `trash.png`，无文字）+ 上层白底行 `transform: translateX(shift)`；分隔线挂在 wrap 上。
  - 手势：6px 锁、`|dx| <= |dy|` 放行纵向滚动、clamp `[-(56+10), 0]`、松手超过 40px 吸附 -56、同一时刻最多一行展开、点红框即删（无二次确认 / toast / 撤销）、点行内容或空白收起、拖拽附带 click 用 400ms 窗口吞掉；删除失败才走 SDK 错误 toast。
  - 副行改 `{dir} · {duration} · {media}`（接通）/ `{dir} · {media}`（未接通），未接昵称与副行一起标红，未接判定接 SDK `result == 1` 并保留 `duration == 0 && inviterId != selfID` 兜底；空态未接只显示标题，全部显示图标 + 标题 + 副文案。
  - 新增 6 组 i18n（`call.historyDayMode` / `historyGroupToday` / `historyGroupYesterday` / `historyGroupEarlier` / `historyAnswered` / `historyUnanswered`），移除红框不再使用的 `call.deleteRecord`。
  - 已知差异：设计稿的 click guard 还带「松手点 ±12px」坐标判断，本端只有 400ms 时间窗；设计稿的「已取消 / 对方拒接 / 无人接听」来自模拟终局，真实 SDK `RecentCall.result` 只有未接 / 呼入 / 呼出，本端用去电 / 来电 / 未接来电兜底，无法区分三种未接通原因。

- 范围：只改 call 模块（`pages/call/**`、`uni_modules/callkit-uvue/**`、`uni_modules/tuikit-atomicx-uvue` 的 call 相关 native 实现）与本文档 / `FILE_MAP.md`。静态核对：lint 0 错误、中英词条 106 = 106 且模板引用无缺失、23 个字面量图标名均有资源、`trash.png` 有可见像素。**HBuilderX 尚未重新编译，也未真机验证**；`$event` 模板传参与 `UniTouchEvent` 手势需复编确认。

### 2026-12-04 交互稿对齐：G1 图标补齐与通话记录数据修复（未复编）

- 用户反馈「还是没有 icon 和 通话记录」。核实为两个独立问题：G1 首页的 tab bar、设置键、记录行与空态只有文字或字符，没有任何 `<image>`；通话记录 tab 始终为空。
- 图标资源：从交互稿唯一图标源 `scripts/icons.js` 的 `CallIcons` 定义（几何逐字保留）用 sharp 导出 9 个透明 PNG 到 `uni_modules/callkit-uvue/static/icons/`：`tab_call{,_on}`（phone）、`tab_history{,_on}`（history）、`settings`、`call_out`、`call_in`、`call_in_missed`、`history_empty`。未选中灰 `#8f959e`、选中蓝 `#1c66e6`、未接红 `#fa5151`，按 4x 尺寸渲染；已校验非空像素。
- 接入：`pages/call/index.uvue` 的 tab bar 改为图标 + 文字竖排并按态切图，`⚙` 换成 `settings.png`，`tabBarStyle` 把底部安全区并入 `height` 而非 `padding-bottom` 以免图标被挤压；`CallHistoryPanel` 行内按去电 / 来电 / 未接显示方向标，空态补记录图标；两处 scss 各自补齐尺寸与同行布局。
- 图标路径根因：`icons.uts` 原本把全部图标经 `getStaticResourcePath()` 转成本地绝对路径，而工程内 45 处 uvue `<image>` 一律用 `/static/...` 或 `/uni_modules/.../static/...` 工程相对路径；绝对路径只应给 native `call-control-view` / `call-core-view` / 来电横幅。现按消费方分流：新增 `getCallImageSrc()` / `getDefaultAvatarSrc()` 返回相对路径，`pages/call/**` 与 `CallView` 下所有 uvue `<image>` 改用它；`CallControlPanel`、`CallRenderView`、`CallLauncher` 继续用绝对路径，未改动。`FILE_MAP.md` 第五节的说法已同步勘误。
- 通话记录根因（两条，均由 SDK 定义确认）：`ios/live/SDK/AtomicXCore/.../AtomicXCore.swiftinterface` 的 `CallStore.queryRecentCalls(cursor: String, count: UInt, completion:)` 只回成功/失败，记录是 `CallState.recentCalls: [CallInfo]` 的 state 字段；而本端 `CallState.uts` 传的是 `{ resultType: offset, count }`（参数名错、把 cursor 当数字偏移），并且 `bindEvent()` 既不消费 `CallModule.stateChanged` 快照里的 `recentCalls` / `cursor`，也没有 `CallStore.recentCalls` 状态订阅，于是 `recentCalls.value` 永远是空数组。
- 修复：`queryRecentCalls()` 参数改为 SDK 的 `cursor` / `count`；新增 `applyRecentCallsSnapshot()` 从 `stateChanged` 快照读 `recentCalls` 与 `cursor`；补 `addListener({ store:'CallStore', name:'recentCalls', params:{ createStoreParams } })` 订阅，并用 `callAPI({ api:'queryRecentCalls' })` 与 `invokeAtomicApi` 双通道触发查询（对齐 `uniapp/hbuilderx/variants/uniappx/state/call/CallState.uts`）；`CallModule.createModule` 成功后预热一次查询，避免查询早于 SDK 初始化。
- 解析：删除与 SDK 字段不符的 snake_case `RecentCallRow`，复用 `utils/roomParsers.uts` 的 `parseJsonObject` / `parseJsonArray` / `readNestedArray` / `readString` / `readNumber` 做宽松解析，兼容 camelCase `CallInfo` 与二次序列化字符串；所有写入统一走 `applyRecentCallRows()`，只接受非空数据并用指纹去重，防止任一通道的空回包清掉另一通道的数据。
- 范围：只改 `pages/call/**`、`uni_modules/callkit-uvue/**`（`utils/icons.uts`、`static/icons/**` 与 `CallView` 下 uvue 图标绑定）、call 状态基础文件 `uni_modules/tuikit-atomicx-uvue/state/call/CallState.uts` 与本文档 / `FILE_MAP.md`，其它模块未动。静态核对：lint 0 错误、`pages.json` 可解析、9 个新 PNG 均有可见像素、22 个字面量图标名全部有对应资源。**HBuilderX 尚未重新编译，也未真机验证**。
- 待确认：`CallModule.stateChanged` 是否每次都携带完整 `recentCalls` 快照。若复编后仍无数据，需抓一次事件 `jsonData` 确认字段名，再决定是补 `CallStore` 侧订阅还是改查询时机。
- 勘误（2026-12-09）：`cursor` / `count` 是 `CallStore` 公开接口的参数，不是 `CallModule.queryRecentCalls` 原生引擎接口的参数；原生引擎用 `resultType`（整数偏移）/ `count`，结果在 `EngineBridge.call` 的 `data`。`CallModule.stateChanged` 也不携带 `recentCalls`。鸿蒙 `HybridBridge` 无 CallStore dispatcher，旧通道全部失效，故该修复在鸿蒙上仍表现为空列表；实际根因与修复见完成记录「鸿蒙通话记录无数据」。

### 2026-12-04 交互稿对齐：通话发起页完整重构（未复编）

- 按用户选定的「完整重构」范围落地，需求基线为交互稿 `code-map.md` §5.6 / §6、`docs/flow-design.md` §18 / §18.3.1 / §18.4 / §18.7 / §19.3 / §25；本节取代下方「通话发起页（口径级）」章节中的结构性待确认项。
- 新增 `pages/call/components/ContactsPanel/`（搜索/已选 chips/好友列表内部闭环）与 `pages/call/components/CallHistoryPanel/`（通话记录内部闭环），主入口 `pages/call/index.uvue` 只保留 tab 联动、参数 chips、主按钮与发起通话编排。
- 好友数据接 `useContactState('tuicallkit-call-entry').friendList` + `loadFriends()`；通话记录接 `useCallState().recentCalls` / `queryRecentCalls(null)` / `deleteRecentCalls({ callIdList })`，均为真实 SDK 数据，不是交互稿的模拟数据。
- 交互对齐：显式提交搜索、打字列表不动、× 清空保焦、命中好友整行勾选并置顶、非好友手输 ID 卡与「添加」、满员搜索键灰显静默、搜到自己/空词提示、已选区空态整块收起、计数「还可以邀请 N 人」数字品牌蓝、好友列表与参数 chips 12px 间距及区内 16px 底部留白。
- 参数区改为 chips：媒体两态切换、字幕纯开关、清晰度三档（540P/720P/1080P，默认 720P）点开浮层选档且不弹 toast、语音隐藏清晰度、行末齿轮进 G2；底部新增「通话 / 通话记录」tab bar，记录页收起 chips 与按钮。
- 主按钮文案「开始通话」、名单空禁用灰蓝、`call.needPeer` 兜底；`call.scss` 重写为主入口布局，两个新组件各自独立 scss；新增 24 组 i18n 词条（zh-CN / en），用户可见文案无硬编码。
- 下线 `pages/call/friendPicker/` 页面与 `pages.json` 路由，清理 `callEntryState.uts` 的跨页事件与模块级选人状态；`CalleeInput` / `SegmentControl` 文件保留但不再被引用。`FILE_MAP.md` 对应行同步刷新。
- 已知差异：交互稿的「跟手左滑露出 56px 红色删除块」本端用长按行展开删除块；交互稿有 `lookupUser()` 判未注册并弹「该用户还未注册」，本端无该 API，未命中好友时直接提供手输 ID 卡；交互稿通话记录的 `result` 状态文案本端用去电/来电 + 时长表达，未接用「来电且时长 0」判定。
- 范围：只改 `pages/call/**`、`callkit-uvue/ALIGNMENT_PLAN.md` 与 `FILE_MAP.md`，其它模块未动。静态核对：lint 0 错误、`pages.json` 可解析。**HBuilderX 尚未重新编译**，本轮改动面大，需复编按日志逐项修。

### 2026-12-04 交互稿对齐：实时字幕（未复编）

需求基线：`/Users/mileszzhang/TUIRoom/uikit_interaction_design/call/mobile/general/` 的 `code-map.md` §5.4 / §6、`docs/flow-design.md` §6 系列。交互稿是 HTML Demo，字幕流为模拟 ASR；本端仍接 `AITranscriberState` 真实 SDK，只对齐交互口径。

- 字幕卡改为昵称 / 译文 / 原文三段竖排：昵称浅灰 `#a1a1a6` 独立行、不加粗不省略，译文白色可换行，原文浅灰带左竖线；改 `TranscriptView/index.uvue` 与 `index.scss`。
- 开启提示 `call.ccEnabledHint` 文案原已一致；时长 3000ms → 1000ms（`HINT_DURATION_MS`），提示行去掉 `nowrap/ellipsis`、补 `padding: 24rpx 0`（12px×2），`NOTE_LINE_RPX` 36 → 84。
- `transcriptState.uts` 高度计算按三段重算：译文可用宽度改为整行 `CONTENT_WIDTH_RPX`，新增昵称行高 `SPEAKER_LINE_RPX=30`。
- 目标语言默认由「随系统语言」改为设计稿默认 `en`（`useTranscription.uts`），候选 zh/en/ar/ja 不变。
- 已对齐并保持：卡片点击打开设置抽屉、2 组上限与最旧上滚、静默 3s 退场、single 清屏隐藏 / multi 清屏保留、字号三档、显示原文、设为默认持久化、通话中控制栏字幕开关键。
- 保留差异（待确认）：设置抽屉的「实时字幕开关」行，`code-map.md` §6.2 表列有、交互稿现行 HTML 已下线，本端保留真实开关；字号仍用 inline `textStyle` 而非设计稿 4 个 CSS 变量；`isDefault` 用布尔持久化而非设计稿 `'null'` 三态字符串，视觉行为一致。

### 2026-12-04 交互稿对齐：通话发起页（口径级，未复编）

- 已对齐：`pages/call/index.uvue` 默认清晰度 540P → 720P（`resolutionIndex=1`）、选档不再弹 toast（删除 `watch(resolutionIndex)` 的 `showToast`）；语音通话隐藏清晰度行原已用 `v-if="isVideo"`；「不能呼叫自己」`call.selfOnly` 原已一致。
- 文案：`call.startCall` 中文「发起通话」→「开始通话」；`call.remainPrefix` 中文「还可添加 」→「还可以邀请 」、英文 `You can add ` → `You can invite `。
- 结构性差异（尚未改，待范围确认）：设计稿 G1 是「显式搜索栏 + 已选 chips（空时整块收起）+ 好友列表整行勾选并置顶 + 参数 chips（媒体/字幕/清晰度 + 齿轮）+ 通话/通话记录双 tab」；当前实现是「CalleeInput 手输 ID + 独立 `friendPicker` 子页 + 卡片式参数行 + 更多设置卡片」，没有好友列表内嵌与通话记录 tab。完整对齐需要重构首页模板与数据源（`useContactState` 真实好友、`queryRecentCalls` 真实记录），属于产品结构变更，需先确认是否下线 `friendPicker` 子页、是否新增通话记录 tab。
- 范围：本轮只改 `pages/call/index.uvue`、`pages/call/locales/{zh-CN,en}.uts` 与 `AITranscriber` 字幕相关文件，其它模块未动。静态核对：lint 0 错误。**未复编、未运行验证**。

### 2026-12-04 通话页全屏布局修复（未复编）

- 现象：`CallView` 未铺满屏幕。页面根 `.tuicallkit-call-page` 与组件根 `.tuicallkit-call-view` 只写 `flex: 1`，而 `ActiveCallView` / `IncomingCallView` / `CallRenderView` 都是 `position: absolute; inset: 0`，不参与 flex 流；`pages.json` 的通话页又缺 `disableScroll: true`，可滚动页面里根高度按内容计算，`flex: 1` 没有剩余空间可分配，定位祖先被压缩，native `call-core-view` 的 `width/height: 100%` 随之缩小。
- 修复：通话页条目补 `disableScroll: true`；两个根类补 `width: 100%; height: 100%`，保留 `flex: 1` 与 `position: relative`。写法对齐全屏的 `education-uvue/pages/education/index`。
- 补充（底部仍留白）：`CallRenderView/index.uvue` 的 `onMounted` 把 native `call-core-view` 的 inline style 从 `width/height: 100%` 覆写成 `uni.getSystemInfoSync().windowWidth/windowHeight` px；`windowHeight` 是不含状态栏与系统导航栏的可用区高度，自定义导航通话页实际更高，视频层因此比容器矮一截、底部露空。去掉该 px 覆写，保留 `renderStyle` 初值与 `.tuicallkit-render` 的 `position: absolute; inset: 0`，让 native 层跟随父容器；native 侧子视图本来就是 `MATCH_PARENT`。
- 范围：只改 `pages.json` 的通话页条目、`callkit-uvue` 的两个 scss 与 `CallRenderView/index.uvue`，其它模块未动。静态核对：lint 0 错误、`pages.json` 可解析。**未复编、未运行验证**。

### 2026-12-04 第八轮运行时 Gson 异常修复（未复编）

- `CallModule.stateChanged` 回调里的 `JSON.parse<CallStateChangedPayload>(jsonData)` 走 Gson 强类型解析；编译产物中 `CallInfoPayload.roomId` 是 `String?`，而 SDK 下发的 `$.callInfo.roomId` 是 JSON 对象，抛 `JsonSyntaxException: Expected a string but was BEGIN_OBJECT`，整包 `callInfo` 解析失败、`activeCall` 不再更新。`tuikit-atomicx-uvue/state/call/CallState.uts` 把 `CallInfoPayload` 的标量字段放宽为 `any | null`（Kotlin 侧 `Any?`，由 Gson ObjectTypeAdapter 接任意 JSON），`inviteeList` 仍保持 `string[]`。
- `toText` 改为接受 `any | null`：string 原样、number 转文本、其它返回空串；新增 `roomIdText`，对 roomId 对象尝试 `strRoomId` / `roomId` / `roomID` / `value` 键提取，并自带 `try/catch` 兜底，任何字段形态都不会中断状态更新。`normalizeCallInfo` 仍以 `strRoomId` 优先，`mediaType` / `startTime` / `duration` 改走已有的 `toNumber` 容错。
- 范围：本轮只改 `state/call/CallState.uts`，其它模块未动。
- 静态核对：1 个改动文件 lint 0 错误。**HBuilderX 尚未重新编译**；本轮是运行时异常，需复编并运行确认 `callInfo` 能解析、`roomId` 取值符合预期。若后续在 `selfInfo` / `allParticipants` / `inviteeList` 报同类异常，按同一方式放宽对应 payload 字段。

### 2026-12-04 第七轮编译报错修复（未复编）

- `pages/call/composables/callEntryState.uts:20` 编译期 `java.lang.ClassCastException: VideoQuality cannot be cast to java.lang.Number`：对象字面量里写 `VideoQuality.QUALITY_540P as number` 再整体 `as ResolutionOption`，UTS 编译器做字段常量求值时把 enum 当 `Number` 强转。首轮 `ScreenOrientation` 已确认 enum 编译到 Kotlin 是枚举类；这里改用公共数字常量表 `VideoQualityValue`（`tuikit-atomicx-uvue/types/live/enumValues.uts`，540P / 720P / 1080P 为 2 / 3 / 4，与 enum 一致），三处同修并去掉 `as number`。
- `pages/call/index.uvue`：`CallErrorCode.PACKAGE_NOT_PURCHASED as number` 同类换成 `CallErrorCodeValue.PACKAGE_NOT_PURCHASED`（`types/call/enumValues.uts`）；`quality` 在 `if (quality != null)` 后传给 `quality: number`，按项目既有写法补 `quality!`，不依赖可空收窄。
- `FILE_MAP.md` 的「`VideoQuality` enum 传给 `quality: number`」转换行同步成 `VideoQualityValue.XXX`，不再建议 `as number`。
- 范围：按用户要求本轮只改 `pages/call/**` 与 `uni_modules/callkit-uvue/**`，其它模块代码未改动；同类写法若在其编译轮次报错再单独处理。
- 静态核对：2 个改动源码文件 lint 0 错误，call 模块内 `enum as number` 残留 `[]`。**HBuilderX 尚未重新编译**。

### 2026-12-04 第六轮编译报错修复（未复编）

- `AvatarPickerSheet.uvue` 的 `watch(() => props.visible, ...)` 单行 getter 被推断为 `Boolean` 而不是 `Function`（"Return type mismatch: expected 'Function', actual 'Boolean'"）；改成显式块体 `watch((): boolean => { return props.visible }, ...)`。`InviteMemberSheet`、`InputDialogSheet`、`CallKitBottomSheet` 同类一并修，工程内 `watch(() =>` 残留 `[]`。
- `pages/call/settings/index.uvue` 调用 `facade.setSelfInfo(value, avatarURL.value)` 报 "No value passed for parameter 'completion'"：UTS 类方法里的 `completion?:` 在 Kotlin 侧仍生成必填参数。`TUICallKit.uts` 的 `setSelfInfo` / `startCalls` / `calls` / `join` 改成带默认值的可空参数（`completion: CompletionHandler | null = null`、`params: CallParams | null = null`），`startCalls` 的 options 用 `params: params`；`CallsOptions.params` 本来就允许 `null`。调用点同时显式补 `null` 作为双保险。
- `CallControlPanel/index.uvue`：`JSON.parse<Map<...>>()` 返回可空 Map，`root.get` / `inner.get` 改 `root?.get` / `inner?.get`；同类预防把 `CallRenderView/index.uvue` 的 `root['detail']` / `source['top']` 索引访问改成 `?.get('detail')` / `?.get('top')`。工程内 10 处 `JSON.parse<Map<...>>` 复核完毕，其余位置已是 `!= null` + `!.forEach` 或 `?.get`。
- 静态核对：本轮 8 个改动文件 lint 0 错误；`watch(() =>` 残留 `[]`、`callkit-uvue` 内裸 `completion?:` / `params?:` 残留 `[]`、可空 Map 不安全访问残留 `[]`。`FILE_MAP.md` 的 facade 参数转换行同步成当前写法。第五轮的 `OpenAppAuthorizeSettingOptions` 在本轮日志中未再报错，按已通过处理，仍以完整编译为准。**HBuilderX 尚未重新编译**；默认参数是否生成 Kotlin 默认实参、显式 `null` 是否可赋给 `CompletionHandler | null` 待本轮编译确认。

### 2026-12-04 第五轮编译报错修复（未复编）

- `uni.openAppAuthorizeSetting` 的 `options` 是必填参数：无参调用和空对象字面量 `({})` 都会报 "No value passed for parameter 'options'"。旧基线编译产物 `unpackage/dist/build/app-android/.uniappx/android/src/index.kt` 显示成功形态是 `uni_openAppAuthorizeSetting(OpenAppAuthorizeSettingOptions())`，因此 UTS 侧改成 `const options = {} as OpenAppAuthorizeSettingOptions` 再传入。`education-uvue/state/faultState.uts` 与 `tuikit-atomicx-uvue/utils/callPermission.uts` 两处同修。
- `pages/call/index.uvue`：`handleFriendPickerConfirm` 作为函数值传给 `uni.$on` / `uni.$off`，但定义在之后，触发 error18；改成前置箭头常量。
- 批量重排前向符号引用（共 11 处，确认 UTS 的 `<script setup>` 声明是顺序敏感的）：`AvatarPickerSheet` / `RingtonePickerSheet` 的 `close`、`ActiveCallView` 的 `closeBubbles`、`InviteMemberSheet` 的 `close` 前置；`TranscriptView` 按 `removePendingTimer → runAfterDelay → findGroup → replaceGroup → removeGroup → startSilenceTimer` 拓扑重排；`CallControlPanel` 把 `runButtonAction` 移到 `toggleMic` / `toggleCamera` / `flipCamera` / `toggleBlur` 之后。重排后 `REAL_FORWARD_REFS []`。
- 静态核对：453 个文件 `MISSING_IMPORTS []`、`<script setup>` 前向引用残留 `[]`、9 个改动文件 lint 0 错误。**HBuilderX 尚未重新编译**；`OpenAppAuthorizeSettingOptions` 作为 uni-app x 全局类型的可用性需本轮编译确认。

### 2026-12-04 第四轮编译报错修复（未复编）

- `education-uvue/state/faultState.uts`：`uni.openAppAuthorizeSetting({})` 的空 options 对象触发 "No value passed for parameter 'options'"；改成无参调用，与 `tuikit-atomicx-uvue/utils/callPermission.uts` 的已编译产物一致。
- `pages/call/components/CalleeInput/CalleeInput.uvue`：`commitDraft` 在 `<script setup>` 里先调用后定义，触发 error18「找不到名称」；改成前置的 `const commitDraft = (...): void => {...}`。
- `pages/call/friendPicker/index.uvue`：`onLoad(() => {...})` 的回调需要 `OnLoadOptions` 参数，补成 `onLoad((_options: OnLoadOptions): void => {...})`；`pages/call/index.uvue`、`pages/call/settings/index.uvue` 两处同类一并修，全工程 `ZERO_ARG_ONLOAD []`。
- 已扫描、本轮未改：`<script setup>` 内还有 12 处「先调用后定义」的函数引用（`AvatarPickerSheet` / `RingtonePickerSheet` / `TranscriptView` / `ActiveCallView` / `CallControlPanel` / `InviteMemberSheet`），编译器本轮未报，避免未经编译验证的大范围重排；若下一轮报 error18，按同样方式前置为箭头常量。
- 静态核对：453 个文件 `MISSING_IMPORTS []`、`ZERO_ARG_ONLOAD []`、lint 0 错误。**HBuilderX 尚未重新编译**。

### 2026-12-04 第三轮编译报错修复（未复编）

- `useTranscription()` / `useCallSettingsStore()` 缺显式返回类型，跨文件访问成员触发 error18「找不到名称」；新增 `UseTranscriptionReturn` / `UseCallSettingsStoreReturn`，函数签名补返回类型、返回对象补 `as`，与 `DeviceState.uts` 已验证写法一致。另导出顶层 `startOrStopTranscription`，`CallLauncher` 直接调用它，不再经返回对象成员。
- `CallLauncher.handleCallEnded()`：`JSON.parse<Map<...>>()` 返回可空 Map，`.get` 改 `?.get`。
- `TUICallKit.setSelfInfo()`：`SetSelfInfoOptions.success` 是 `(data?: Record<string, any>) => void`（Kotlin 侧 `Function1<Map<String, Any>?, Unit>?`），`success: (): void` 补成 `(data: Map<string, any> | null): void`；通话类 Options 的 success 都是 `() => void`，保持不变。
- 同类预防：`CallCompletion` / `InviteOptions` 的 `fail` 是 `(errCode: number, errMsg: string) => void`，把 `CallLauncher` 3 处、`InviteMemberSheet` 1 处 `fail: (): void` 补齐参数。
- 静态核对：453 个文件 `MISSING_IMPORTS []`、本次范围 `USE_WITHOUT_RETURN_TYPE []`、`UNSAFE_PARSE_ACCESS []`、lint 0 错误。**HBuilderX 尚未重新编译**。

### 2026-12-04 第二轮编译报错修复（未复编）

- `ContactState.uts` / `GroupMemberState.uts`：`listenerOptions()` 直接 `return { ... }` 被推断成 `UTSJSONObject`，与 `HybridListenerOptions` 不匹配；改成 `const options: HybridListenerOptions = { ... }; return options`，与 `LoginState.uts` / `MessageListState.uts` 已验证写法一致。
- 两个 store 的 `createXxxStore()` 返回对象里嵌套 `function` 声明（`loadFriends` / `getContactInfo` / `destroyStore` / `loadMembers`）是裸引用，全部改显式 lambda 并加 `as UseXxxReturn`；`audioRoute.uts` 的 `selectAudioRoute: applyLogicalRoute` 同类修复。
- 规则补充：`const f = () => {}` 是函数值，可在对象里裸引用；`function f()` 声明是方法，作为对象属性值必须写显式 lambda。首轮扫描只匹配行首 `function`，漏掉嵌套声明；本轮改为任意缩进匹配并清空残留。
- 静态核对：453 个文件 `MISSING_IMPORTS []`、`BARE_FUNCTION_DECL_REFS_LEFT []`、带嵌套对象的直接返回残留 `[]`、lint 0 错误。**HBuilderX 尚未重新编译**。

### 2026-12-04 首轮编译报错修复（未复编）

- `CallKitConfig.uts`：`ScreenOrientation` 从 `export enum` 改成 `type` + `export const` 的 number 常量对象。UTS enum 编译到 Kotlin 是枚举类而非 `Number`，不能赋给 `number`；写法沿用 `tuikit-atomicx-uvue/types/*/enumValues.uts` 的实测规则。`TUICallKit.uts` 与 `pages/call/index.uvue` 的同类数值比较一并恢复。（勘误：该常量与 `setScreenOrientation` 已于后续轮次一并删除，call 页固定 `portrait`，离开时恢复 `auto`。）
- `CallState.uts`：`useCallState()` 返回对象里的裸函数引用（首个 `calls` 报 error17 / "Function invocation 'calls(...)' expected"）全部改成显式 lambda，并加 `as UseCallStateReturn`，与 `DeviceState.uts` 已验证写法一致；`callSettingsStore.uts`、`useTranscription.uts` 的同类返回对象同步修正。
- `Ringtone.uts`：模块级可空变量赋值后不做智能转换；新建实例改用局部 `const`，其余访问走 `!.`，消除 "Only safe (?.) or non-null asserted (!!.) calls are allowed"。
- 静态核对：453 个文件 `MISSING_IMPORTS []`、裸函数引用残留 `[]`、enum→number 嫌疑仅剩已改为常量的 3 处、lint 0 错误。**HBuilderX 尚未重新编译**，需复编确认。

### 2026-12-04 P4 鸿蒙 ArkTS native 收口（未编译）

- 新增 `app-harmony/arkts/call/` 5 个 ArkTS 文件：`CallViewSupport`、`CallRenderView`、`CallControlView`、`FloatBanner`、`CallDeviceFeature`；新增 `callcoreview.vue` / `callcontrolview.vue` 两个桥接组件，并在 `index.uts` 加 `CallCoreView` / `CallControlNativeView` 两个桥接壳。
- 5 个横幅桥接函数接 ArkTS `FloatBannerManager`（窗口 overlay），不再是 `console.warn` 占位；`playCallRingtone` / `stopCallRingtone` / `startVibrating` / `stopVibrating` 接 AVPlayer 与 vibrator；`getNavigationBarInset` 改由窗口 avoid area 异步缓存；`warmUpCallDevice` 取 `RoomStore.shared()`；`initCallEngine` 改显式日志。
- `startFloatView` 系列按决策记为明确降级：回 `(-1, 'harmony float window unsupported')`，不再宣称「stub 未实现」。
- 新增 `callkit-uvue/constants/floatBanner.uts`，`CallLauncher` 的横幅 options 与动作值全部改用常量，补齐「横幅 options 单一数据源」欠账；ArkTS 侧 9 个字段与之逐条对齐。
- 静态核对：10 个改动文件 import 全部可解析、2 个新导出类存在、字段集合一致、无新增解释性注释、lint 0 错误。
- 遗留：图标路径协议、音量/网络角标、`win.getUIContext()` 与 `CallModule.startRemoteView` 参数形态待 P9 真机；未编译、未真机运行。

### 2026-12-04 P5 完成（未编译）

- 写齐 `utils/` 11 个 UTS 工具函数、`Common/` 6 个组件及独立 `.scss`、`InputDialogSheet/locales/` 3 个词条文件。
- 按目标端能力改写：`audioRoute` 去掉设备列表、`controlPanelMetrics` 换安全区来源、`icons` 用 `getStaticResourcePath`、三个全局缓存改模块级单例。
- `CallKitBottomSheet` 从 `requireNativePlugin('animation')` 改为 CSS transition，参照 `livekit-uvue` 的 `Drawer`。
- 所有用户可见文案走 `tt` / `ttp`，组件内注册词条。
- 用户同时在编译原生层，本阶段未改动 `utssdk` 原生目录。
- 未编译、未真机运行；IDE 静态诊断仅有 `package.json` 的 schema 网络加载警告。

### 2026-12-04 P4 补齐 Android callView 遗漏

- 核实到目标端 `CallRenderView.kt` 是 233 行旧版（内嵌 AtomicXCore `CallCoreView`），源端是 404 行新版（自建 Float/Grid/Pip）；`kotlin/call/callview/` 12 个文件、`CallDeviceWarmUp.kt`、`ToastManager.kt` / `.swift` 全部缺失。
- 补齐 Android call 目录共 15 文件，替换 `CallRenderView.kt` 与 `callcoreview.vue`，两端文件清单一致。
- 全量对比两端 `index.uts` 导出，补回 `warmUpCallDevice`、`getNavigationBarInset`、`showNativeToast`；`interface.uts` 补 3 个类型声明。鸿蒙为占位。
- 勘误：P2 曾判为「源端未调用 `warmUpCallDevice`」，实为读漏 `CallState.ts` 第 677 行；现已改回该调用。
- 仍未迁：`tuikit-call/components/CallView/CallView/ActiveCallView/CallRenderView/` 的业务层 `index.nvue` + `index.scss` + `index.ts`，属 P6。
- 两端通话相关导出与原生文件清单已无差异；`roomcoreview.vue` 的 iOS 差异属房间功能，不在通话范围。
- 未编译、未真机运行。

### 2026-12-04 P4 进展（原生代码未编译）

- Android 移植 `CallControlView.kt`、`SystemInsetsHelper.kt`、`FloatBannerManager.kt`、`callcontrolview.vue`，补 `index.uts` 的 5 个横幅函数。
- iOS 移植 `swift/call/` 整棵 17 文件依赖树、`FloatBannerManager.swift`、`callcontrolview.vue`、`callcoreview.vue`，补 `index.uts` 的 5 个横幅函数。
- `interface.uts` 补 5 个横幅函数类型声明；鸿蒙 `index.uts` 补同名占位函数保持签名一致，明确记为未实现。
- 未完成：鸿蒙 ArkTS 实现、Android `callcoreview` 属性核对、图标路径真机验通、横幅 options 常量。
- 所有原生代码未编译、未真机运行。

### 2026-12-04 P3 完成（未编译）

- 按调用点收敛范围：核实到 `friendPicker`、`InviteMemberSheet`、`contactProfiles` 只需要 4 个能力，没有整包迁 60KB。
- 新增 `types/chat/contact.uts`、`types/chat/group.uts`、`state/chat/ContactState.uts`、`state/chat/GroupMemberState.uts`。
- 不建 `search.uts`：全仓通话相关文件没有 import `search.ts`，避免造无使用方的文件。
- 保留 `createStoreParams` 的 JSON 字符串协议，native store 匹配键不变。
- 去掉登录态 watch 与重试，改由两个界面显示时主动 `loadFriends()` / `loadMembers()`。
- 未编译、未真机运行；IDE 静态诊断为 0。

### 2026-12-04 P1 与 P2 完成（未编译）

- P1：`tuikit-atomicx-uvue/types/call/call.uts` 与 `enumValues.uts` 落地，含四个枚举、四组数字常量、全部状态与 Options 类型。不建 `index.uts`，引用走单文件。
- P2：`state/call/CallState.uts` 与 `utils/callPermission.uts` 落地。`uni[KEY]` 改模块级单例；payload 用显式 type；枚举与数字双向转换；`plus.*` 全部移除。
- 核实并处理三个目标端差异：`initCallEngine` 三端空实现但不被调用、`startFloatView` 回调参数必填、以及当时判为「不存在」的 `warmUpCallDevice`（此项已由后续勘误更正为补齐桥接）。
- 接口差异与后续 UI 迁移的跟进项见「P2 SDK Store 层」。
- 未编译、未真机运行；IDE 静态诊断为 0，不代表 HBuilderX 编译通过。

### 2026-12-04 P0 收口

- 建立模块骨架：`package.json`、`index.uts`、`constants/controlPanel.uts`、目录结构。
- 迁出 `CallKitConfig.uts` 与 `Ringtone.uts`，导出图标 60 个与铃声 2 个。
- 完成 7 类 API 转换核实，结论写入 `FILE_MAP.md` 第七节。关键变化：`eventChannel` 不可用、屏幕方向只有三档且鸿蒙 VDOM 不支持、`uni` 不能挂自定义属性、`playCallRingtone` 三端空实现。
- 核实震动：Android 与 iOS 有 `VibratorFeature` 实现，鸿蒙空实现。
- 清除模块内 `.DS_Store`。
- 已写文件均未在 HBuilderX 编译、未真机运行，状态记为「完成（未编译）」。

### 决策 5 与 7 改为三端 native

- 决策 5 由「应用内 uvue 横幅」改为 native `FloatBannerManager` 三端各一份。核实：源端 Android 加 `decorView`、iOS 加 keyWindow，本就是应用内原生视图，不是系统级悬浮窗。
- 决策 7 由「鸿蒙用 uvue」改为鸿蒙也用 native。代价是鸿蒙需新写 ArkTS `CallControlView`、`CallRenderView`、横幅，并补齐铃声震动等 stub，见「二点二」。
- 决策时鸿蒙 `startFloatView` 直接回调 `(-1, 'harmony stub not implemented')`，要求 P4 一并处理。勘误：P4 未实现系统级浮窗，改为明确降级回 `(-1, 'harmony float window unsupported')`，见「P4 鸿蒙 ArkTS 落地」。
- 未产生迁移代码。

### 决策确认

- 平台范围改为 Android、iOS、鸿蒙并行；AI 字幕放最后；选人页与邀请成员不推迟；铃声复用源端资源。悬浮条最初降级为 uvue 应用内横幅，随后改为 native `FloatBannerManager`，见上方记录。
- 决策 7 沿用移植 native 的方案，补了理由、代价与护栏，见「二点一」。
- 因决策 3，新增 P3 联系人层：核实到 `InviteMemberSheet` 依赖 `ContactState` 与 `GroupMemberState`，目标端两者皆无，合计约 36KB。
- 阶段编号重排为 P0–P10。

### 计划建立

- 建立本文件与 `FILE_MAP.md`。
- 核实两端的 Store、类型、桥接函数、native 渲染组件差异，结论见「一、已经核实的事实」。
- 尚未产生任何迁移代码。
