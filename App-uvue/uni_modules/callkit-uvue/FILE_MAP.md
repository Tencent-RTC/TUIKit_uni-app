# callkit-uvue 文件职责表

`uniapp/hbuilderx` 通话能力迁移到 uni-app x 的目标模块。源工程分两层：`uni_modules/tuikit-call`（181 文件：121 非资源 + 60 资源）+ `pages/scenes/call`（21 文件），SDK 能力来自 `tuikit-atomic-x`。目标工程对应拆成 `uni_modules/callkit-uvue`（通话 UI 与启动器）+ 宿主 `pages/call`（入口页）+ `uni_modules/tuikit-atomicx-uvue`（Store 与 native 渲染组件）。

每个文件只做表里写的那一件事。状态列：`待迁` / `进行中` / `完成` / `阻塞`。

## 一、分层与依赖方向

| 层 | 职责 | 允许依赖 |
|---|---|---|
| `components/CallView` | 通话页界面：顶栏、控制面板、来电/去电浮层、视频渲染 | `components/Common`、`utils`、`locales`、`tuikit-atomicx-uvue` 的 Store |
| `components/AITranscriber` | AI 字幕与同传面板 | `components/Common`、`utils`、`tuikit-atomicx-uvue` 的 Store |
| `components/Common` | 通用了面板、气泡、头部、Toast、输入弹窗 | `utils`、`i18n` |
| `components/CallLauncher.uts` | 全局通话编排：状态监听、跳页、铃声、震动、悬浮窗、前后台 | `tuikit-atomicx-uvue`、`utils`、`i18n` |
| `components/CallKitConfig.uts`、`components/Ringtone.uts` | 配置与铃声，模块级单例 | `tuikit-atomicx-uvue`、`utils` |
| `pages/call/index.uvue` | 通话页壳，只做页面生命周期与 `CallView` 组装 | `components/CallView` |
| `utils` | 纯函数与常量，不持有长生命周期状态 | `tuikit-atomicx-uvue` 的桥接函数 |
| `static` | 图标、等待动画、铃声 | 无 |

组件不直接调用 `tuikit-atomicx-uvue` 的写接口，写操作经 `utils` 或 `CallLauncher`。例外与源工程一致：`CallRenderView` 需要读 `allParticipants` 与 `selfInfo` 生成头像与音量图标映射。

## 二、对外入口

| 文件 | 职责 |
|---|---|
| `index.uts` | 模块唯一对外入口，纯 re-export。导出 `CALL_PAGE`（由 `CallLauncher` 定义）、`useCallKitConfig` / `CallKitConfigImpl`、`useRingtone` / `RingtoneImpl`、`useCallLauncher` / `CallLauncherImpl`、`useTUICallKit` / `TUICallKitImpl` / `CompletionHandler` |
| `TUICallKit.uts` | 面向接入方的 facade，实现 `TUICallKitImpl` 与模块级 `tuicallkitInstance` 单例 |

源 `TUICallKit.ts` 是对外 facade（`setSelfInfo` / `startCalls` / `join` / `enableXxx`），迁到 `TUICallKit.uts` 的 `TUICallKitImpl`（类名与源端一致），去掉 `uni[TUICALLKIT_KEY]` 全局挂载，改用模块级单例；`index.uts` 只做导出，不重复实现。宿主统一通过 `@/uni_modules/callkit-uvue/index.uts` 引入，包根路径留给 `component-uts` 的 utssdk 插件解析。

## 三、SDK 层新增（`uni_modules/tuikit-atomicx-uvue`）

这部分不在本模块内，但本模块全部依赖它，先做。

| 目标文件 | 内容 | 源参考 |
|---|---|---|
| `types/call/call.uts` | 四个枚举（`CallMediaType`、`CallEndReason`、`CallErrorCode`、`CallParticipantStatus`）、`CallInfo`、`CallParticipant`、`RecentCall`、`NetworkQualityInfo`、`SpeakerVolumeMap`、`NetworkQualityMap`、`CallParams`、九组 Options、`ICallListener` | `tuikit-atomic-x/types/call/call.ts` |
| `types/call/enumValues.uts` | `CallMediaTypeValue`、`CallEndReasonValue`、`CallParticipantStatusValue`、`CallErrorCodeValue` 四组数字常量 | 目标端 `types/live/enumValues.uts` 的约定 |
| 不建 `types/call/index.uts` | 目标端 `types/chat`、`types/live` 都是单文件直接引用，全仓没有 `export * from` 或 `export { ... } from` 的先例（`locales/index.uts` 的 `export { a, b }` 不带 `from`） | 目标端现有约定 |
| `types/chat/contact.uts` | `ContactInfo`、`ContactInfoListPayload`。已完成，未编译 | `tuikit-atomic-x/types/chat/contact.ts` |
| `types/chat/group.uts` | `GroupMember`、`GroupMemberRole`、`GroupMemberFilterRole`。已完成，未编译 | `tuikit-atomic-x/types/chat/group.ts` |
| `state/chat/ContactState.uts` | 按 `instanceId` 建实例：`friendList` 监听、`loadFriends`、`getContactInfo`、`destroyStore`。已完成，未编译 | `tuikit-atomic-x/state/chat/ContactState.ts` |
| `state/chat/GroupMemberState.uts` | 按 `groupID` 建实例：`memberList` / `hasMoreMembers` 监听、`loadMembers`、`destroyStore`。已完成，未编译 | `tuikit-atomic-x/state/chat/GroupMemberState.ts` |
| 不建 `types/chat/search.uts` | 通话模块没有任何文件 import 源端 `search.ts`，搜索都是本地过滤或按 ID 查资料 | 按实际使用方收敛 |
| `state/call/CallState.uts` | 模块级 `ref` 与监听器表、`bindEvent()` 单次订阅、`ensureCallFramework()` 单次设置；`calls` / `join` / `accept` / `reject` / `hangup` / `invite` / `queryRecentCalls` / `deleteRecentCalls` / 悬浮窗与震动控制。`queryRecentCalls` 旧 `callAPI` 通道传 `cursor` / `count`，`invokeAtomicApi('CallModule.queryRecentCalls')` 传原生引擎的 `resultType`（整数偏移）/ `count`，成功回包解析 `data`（JSON 数组，snake_case 行）并回退 `message`；`CallModule.stateChanged` 快照与 `CallStore.recentCalls` 订阅是历史残留：三端 `HybridBridge` 均只有聊天类 + `LoginDispatcher`，且快照不带 `recentCalls`，故三端都以原生引擎回包为唯一来源；鸿蒙另有 `AtomicSqlite` JSBind 注册方缺失导致的 `-104` 差异。`inviteeIdsOf()` 兼容 `invitee_list` 的 JSON 字符串；`bindEvent()` watch `loginUserInfo.userID` 于登录后补查，原生查询对 `-104 database not initialized` 做 8 次 × 1s 有界重试；解析复用 `utils/roomParsers.uts`。已完成，未复编 | `tuikit-atomic-x/state/call/CallState.ts`（28KB）；`variants/uniappx/state/call/CallState.uts`；鸿蒙 `atomicxcore` 5.3.6 `CallStoreImpl.queryRecentCalls` |
| `types/ai/aiTranscriber.uts` | 字幕与同传配置、消息、语种常量与 `type` 别名。已完成，未编译（P10） | `tuikit-atomic-x/types/ai/aiTranscriber.ts` |
| `state/ai/AITranscriberState.uts` | `useAITranscriberState()`，走 `EngineBridge` 的 `AITranscriberModule`，按 `roomID` 模块级缓存。已完成，未编译（P10） | `tuikit-atomic-x/state/ai/AITranscriberState.ts`（12KB） |
| `utils/callPermission.uts` | `checkCallPermissions`、`checkCallPermissionWithDialog`、`requestCallPermissions`、`showPermissionDialog`、`clearPermissionCache`；Android 走 `ensureAndroidPermission`，其余平台走 `isMediaPermissionDenied`，弹窗走 `uni.showModal`。2026-12-10 按原生 `CallKitPermission` 对齐拒绝后策略：区分「首次系统授权」与「之前已拒绝」（Android 用 `utils/permission.uts` 的 `hasRequestedPermission` / `markPermissionRequested` 持久化），只有之前已拒绝项才依次弹单项设置引导、取消即停止续弹，同一 session 每项最多一次并由 `clearPermissionCache()` 在通话结束时清理；检查中重复发起直接返回 false。已完成，未编译 | `tuikit-atomic-x/utils/callPermission.ts`；目标端 `utils/permission.uts`；策略参照 `android/call/tuicallkit-kt/.../CallKitPermission.kt` 与 `ios/call/.../CallKitPermission.swift` |
| `utssdk/app-android/index.uts` | 5 个横幅桥接函数，以及 `warmUpCallDevice`、`getNavigationBarInset`、`showNativeToast`。已完成，未编译 | 源端同文件 + `kotlin/FloatBannerManager.kt`、`CallDeviceWarmUp.kt`、`ToastManager.kt` |
| `utssdk/app-ios/index.uts` + `swift/ExperimentalApiInvoker.swift` | 同上 8 个函数，`warmUpCallDevice` 走 `CallStateStore.ensureStarted()`，`showNativeToast` 走 `ToastManager`；`invokeAtomicApi` 在 `CallModule.callExperimentalAPI` 时把配置同步给 `CallPictureInPictureRefresher`，后者按原生同款两路 Combine 订阅 `CallStore.shared.state`（状态签名 + `speakerVolumes`），在后台按音量重发 `configPictureInPicture` region（前台不发），`CallStateStore.speakerVolumes` 仅作兜底触发。已完成，未编译 | 源端同文件 + `swift/FloatBannerManager.swift`、`ToastManager.swift`；原生 `ios/call/.../PictureInPictureFeature.swift`；SDK `utssdk/app-ios/config.json` AtomicXCore 5.3.6 |
| `utssdk/app-harmony/index.uts` | 8 个桥接函数已实现；另加 `CallCoreView` / `CallControlNativeView` 两个 `bindHarmonyWrappedBuilder` 桥接壳，`readBottomInset` 异步缓存导航栏高度。已完成，未编译 | 保持三端导出签名一致 |
| `utssdk/app-android/callcoreview.vue` + `kotlin/call/CallRenderView.kt` + `kotlin/call/callview/` | 用源端 404 行新版替换目标端 233 行旧版；`callview/` 12 文件与 `CallDeviceWarmUp.kt` 一并移植，共 15 文件，与源端清单一致。补齐 `viewtap`、`captiontopchange`、`dispatchViewTap`。`callview/CallPipView.kt` 于 2026-12-10 按 iOS 修版按 userId 缓存说话人视图、只切显隐，并加 5 秒切换保护，避免换人重绑远端流黑闪。同日 `CallParticipantView.kt` 增加 `CallRemoteViewBindings`（`updateRemoteView` 换绑 + stop owner 守卫 + 按 callId 清表），`CallRenderView.kt` 整层拆除与模板切换前先标记换位，与 iOS 绑定表语义对齐。同日 `CallGridView.kt` 改为成员表非空时以 `allParticipants` 为状态与顺序唯一来源、仅启动期用 `inviteeIds` 播种，并去掉 `activeCall` 重排；`CallParticipantView.kt` 删除 `None → Waiting` 升级，避免邀请成员拒绝 / 挂断后回到等待中。已完成，UTS 插件 Kotlin 离线编译通过、未真机 | 源端 `utssdk/app-android/kotlin/call/`；Pip 缓存参照 iOS `swift/call/callview/CallPipView.swift` |
| `utssdk/app-android/kotlin/ToastManager.kt`、`utssdk/app-ios/swift/ToastManager.swift` | `showNativeToast` 依赖，已移植 | 源端同路径 |
| `utssdk/app-ios/callcoreview.vue` + `swift/call/CallRenderView.swift` + `swift/call/callview/` | 从源端整棵移植 17 个 Swift 文件，含 `CallStateStore`、`CallGridView` 等依赖。2026-12-10 `CallPipView.swift` 增加 `speakerViews` 按 userId 缓存绑定视图、`bindSpeakerView()` 与 5 秒切换保护，多人换说话人只切显隐不再重建；同日 `CallStateStore.swift` 增加按 userId 的成员快照、`CallParticipantView.swift` 幂等重绘与 `CallRemoteViewBindings`（`updateRemoteView` 换绑 + stop owner 守卫），`CallRenderView.swift` 整层拆除前先标记换位避免全员重订。已完成，未编译 | 源端 `utssdk/app-ios/swift/call/`；切换保护参照 `ios/call/.../PictureInPictureFeature.swift` |
| `utssdk/app-android/callcontrolview.vue` + `kotlin/call/CallControlView.kt` + `kotlin/SystemInsetsHelper.kt` | 从源端移植，底部控制面板的全部视觉由它绘制。已完成，未编译 | 源端同路径 |
| `utssdk/app-ios/callcontrolview.vue` + `swift/call/CallControlView.swift` | 从源端移植（Swift 17.4KB）。已完成，未编译 | 源端同路径 |
| `utssdk/app-android/kotlin/FloatBannerManager.kt` | 横幅容器，加到 `activity.window.decorView`；图标与本地头像经 `CallImageLoader` 归一化后按 assets 路径或文件路径解码，兼容 `getStaticResourcePath` 返回的 `/android_asset/...` 与 `file://`。2026-12-10 已编译，未真机 | 源端同路径；路径归一复用 `kotlin/call/callview/CallImageLoader.kt` |
| `utssdk/app-ios/swift/FloatBannerManager.swift` | 横幅容器，加到 keyWindow。已完成，未编译 | 源端同路径 |
| `utssdk/app-harmony/arkts/call/CallViewSupport.ets` | `normalizeImageSource`（`file://` / 绝对沙箱路径 / http(s)）、`readScreenSizeVp`、`readTopInsetVp`（`getWindowAvoidArea(TYPE_SYSTEM)` 按 density 换算，供 `FloatBanner` 顶部安全区）、`parseStringMap`（最多解 3 层字符串嵌套），以及 `rpxToVp`（750rpx ≈ 375vp，仅 `FloatBanner` 使用）。已完成，未编译 | 无源参考 |
| `utssdk/app-harmony/callcoreview.vue` + `arkts/call/CallRenderView.ets` | `CallRenderHolder` / `buildCallRender` / `CallRenderImpl` + `index.uts::CallCoreView` 桥壳（5 个 `set*` 转发 + `dispatchTapAt`）；Grid / Float 两个控制器，模板自动切换，`viewtap` / `captiontopchange`；`getPipController()` 在 Grid 优先非本人格、Float 优先远端画面。2026-12-08 按 iOS 对齐重写、12-09 补 PiP，未编译 | iOS `swift/call/CallRenderView.swift`、`callview/CallGridView.swift`、`CallFloatView.swift`；Float 交换参照 Android |
| `utssdk/app-harmony/arkts/call/callview/CallStateStore.ets` | `EngineBridge` 订阅 `CallModule.stateChanged` / `DeviceModule.*` 的通话与设备快照，`CallObservable` 立即回调 + 去重。2026-12-08 新增，未编译 | iOS `swift/call/callview/CallStateStore.swift` |
| 三端 `callview/CallGridGeometry`（Swift / Kotlin / ArkTS） | 计算普通与聚焦格子的实际边界：2–4 人放大时上方一大格、下方最多三小格；5 人起每三人一段，聚焦段内的大格占两列两行，同段其余成员（最多两人）在对侧竖叠，其余段保持原排布。`captionTop` 仍由最终画面底边计算。 | 原生 `AtomicEngine/impl/view/call/grid/CallGridFlowLayout.swift`（`e973cc2d`） |
| iOS / Android `callview/CallGridView`、HarmonyOS `CallRenderView.ets` 的 `CallGridController` | 2–4 人点击非首格时置首并聚焦；5 人起只切换聚焦对象，再点恢复且不交换成员。按用户 ID 保持聚焦，可见成员集合不变时保留显示顺序；聚焦使用整体布局过渡。 | 原生 `AtomicEngine/impl/view/call/grid/CallGirdView.swift` |
| `utssdk/app-harmony/arkts/call/callview/CallParticipantView.ets` | `CallCellModel` + `CallParticipantController` + `CallParticipantCell`：视频绑定/释放引用计数、头像、模糊背景、等待动画、昵称、音量/网络角标；模块级 `pipControllers` 按 viewId 存 XComponentController（不进 `@Observed` 模型），`getPipController()` / `isSelf()` 供 PiP 选画面。2026-12-08 新增、12-09 补 PiP，未编译 | iOS `callview/CallParticipantView.swift` |
| `utssdk/app-harmony/callcontrolview.vue` + `arkts/call/CallControlView.ets` | 读同一份 `panelData`；内容块贴底、白 8% 上圆角背景、按 key 逐 cell 增删，底圆颜色走 `If` 分支常量色，`update()` 用 `lastPanelData` 去重；**无 `animateTo`**，布局 / chrome / 透明度与点按反馈全部同步赋值（并发显式动画会打断透明度，见 `ALIGNMENT_PLAN.md` 完成记录「并发 animateTo 打断透明度动画」）；`hidden` 下移 60rpx；rpx 按组件宽度换算；`insetchange` 在挂载和尺寸变化时由注入的 reader 重新读取并上报。2026-12-08 按 iOS 对齐重写，2026-12-09 用户真机确认按钮颜色问题已修复 | iOS `swift/call/CallControlView.swift` |
| `utssdk/app-harmony/arkts/call/FloatBanner.ets` + 5 个横幅桥接 | `FloatBannerManager` 单例：`window.getLastWindow` → `UIContext.getOverlayManager()` → `ComponentContent`；9 个 options 字段与 `constants/floatBanner.uts` 一致。已完成，未编译 | 无源参考 |
| `utssdk/app-harmony/arkts/call/CallDeviceFeature.ets` | AVPlayer + `fd://` 铃声、vibrator 周期震动，解除 `playCallRingtone` 等 4 个空实现。已完成，未编译 | `harmony/call/feature/CallingBellFeature.ets`、`CallingVibratorFeature.ets` |
| `utssdk/app-harmony/index.uts` 其余 stub | `warmUpCallDevice` 取 `RoomStore.shared()`；`getNavigationBarInset` 走窗口 avoid area 缓存；`initCallEngine` 改显式日志；`getStaticResourcePath` 拼 `file://<resourceDir>/uni-app-x/apps/<appid>/www<path>`（`readAppResRoot` 列目录取唯一 appid 并缓存）；`startFloatView` 明确降级回 `(-3, 'harmony float window unsupported')`，`stopFloatView` 只清监听引用（2026-12-09 系统画中画尝试下线）；`handOverCameraPreview` 回 `false`。2026-12-09 改、同日下线画中画，未编译 | 运行时 `runtime/helper/io.ets::getResourceStr`；原生 `harmony/call/.../manager/PipManager.ets` |
| `utssdk/app-harmony/arkts/call/CallPipManager.ets` | 系统画中画单例：`canIUse('SystemCapability.Window.SessionManager')` 判支持、`PiPTemplateType.VIDEO_CALL`、`enter` / `exit` / `destroy`；无视频时用占位 controller；`ABOUT_TO_STOP` 且非自身 `stopPiP` 时走 `CallModule.hangup`。2026-12-09 新增，同日按用户决定鸿蒙先不支持悬浮窗而暂下线，当前无调用方、代码保留供后续启用，未编译 | 原生 `harmony/call/.../manager/PipManager.ets`（原生 `PIP_DISABLED = true`，未启用） |
| `utssdk/app-harmony/arkts/common/TUIVideoView.ets` | 新增 `controller: XComponentController` 透传给 `XComponent`，供 PiP 取画面。2026-12-09 改，未编译 | 无源参考 |
| `constants/floatBanner.uts` | 横幅 options 9 个字段、颜色、缩放与动作值的单一描述；`CallLauncher` 已改为按常量组装。已完成，未编译 | 决策 7 护栏 |

已确认目标端已有的桥接能力（不需要新增）：`playCallRingtone`、`stopCallRingtone`、`startVibrating`、`stopVibrating`、`initCallEngine`、`setVirtualBackground`、`enableMultiDeviceAbility`、`setCallFramework`、`startFloatView`、`stopFloatView`、`addFloatViewListener`、`removeFloatViewListener`、`startAudioForegroundService`、`stopAudioForegroundService`、`getStaticResourcePath`、`hybirdCallExperimentalAPI`。

鸿蒙 P4 遗留：音量 / 网络角标尚未渲染（`CallModule.stateChanged` 回包形态未确认），`getStaticResourcePath` 仍返回 uni-app x 工程相对路径，`file://` 能否加载 native 图标、`win.getUIContext()` 与 `CallModule.startRemoteView` 的 XComponent id 参数都需 P9 真机验通；`startFloatView` 系列为明确降级，不实现系统级浮窗。

## 四、模块文件表

转换规则统一为：`*.nvue`、`*.vue` → `*.uvue`；`*.ts` → `*.uts`；`*.scss` 保留；`components/X/index.nvue` 与 `index.ts` 合并为 `index.uvue` 一个文件（`index.ts` 只是组件名导出）。目录层级与源工程 `tuikit-call/components` 对齐：`CallView` 保留 `Bottom/`、`Top/`、`CallView/` 嵌套；三个模块级逻辑文件落在 `components/` 顶层为 `CallKitConfig.uts`、`CallLauncher.uts`、`Ringtone.uts`。唯一有意不拆的是 `components/AITranscriber/locales/`：源工程四个字幕组件各自带 `locales/`，词条有重复，目标端合并成一份 `aiZhCN` / `aiEn` 由 `ActiveCallView` 注册。

### 0. 宿主 `pages/call/`（应用侧，不在 `uni_modules` 内）

| 目标文件 | 源文件 | 职责 | 状态 |
|---|---|---|---|
| `pages/call/index.uvue` + `call.scss` | `pages/scenes/call/index.vue` + `call.scss` | 拨打入口：被叫输入、媒体/画质/字幕开关、设置与选人跳转、权限与 `calls()` 编排 | 完成（未编译，P8-2） |
| `pages/call/locales/{zh-CN,en,index}.uts` | `locales/{zh-CN,en,index}.ts` | 宿主 `call.*` 词条 77 条，`registerLocale(zhCN, en)` 在入口页注册 | 完成（未编译，P8-2） |
| `pages/call/composables/callEntryState.uts` | `composables/callEntryState.ts` | 常量、画质档位、ID 解析/合并纯函数 | 完成（G1 重构，已清理跨页选人状态） |
| `pages/call/composables/callSettingsStore.uts` | `composables/callSettingsStore.ts` | demo 设置持久化、`applyFacadeSettings()`、`callParams(): CallParams` | 完成（未编译，P8-2） |
| `pages/call/components/CalleeInput/`、`SegmentControl/` | `components/CalleeInput/`、`components/SegmentControl/` | 已下线，文件保留但不再被引用 | 下线（G1 重构） |
| `pages/call/components/FriendSearchBar/` | `components/FriendSearchBar/` | 显式搜索输入、× 清空保焦、满员灰显 | 完成（G1 重构） |
| `pages/call/components/ContactsPanel/` | `components/CalleeInput/` + `friendPicker/index.vue` | 内嵌搜索、已选 chips、好友列表整行勾选且选中项保持原位，接 `useContactState` 真实好友 | 完成（G1 重构 + 选中项不置顶，未复编） |
| `pages/call/components/CallHistoryPanel/` | 新增 | 通话记录 tab，接 `queryRecentCalls` / `deleteRecentCalls`；筛选下划线 tab + 排版切换（flat / 今天·昨天·更早）、跟手左滑 56px 纯图标红框删除、方向标与空态图标走 `getCallImageSrc()`；副行按设计稿 `{dir} · {duration} · {media}` 拼装 | 完成（G1 重构 + 图标补齐 + 交互稿还原，未复编） |
| `pages/call/settings/index.uvue` + `index.scss` | `settings/index.vue` + `index.scss` | 通话设置：四个分组、五个开关、高级折叠、文本编辑共用 `InputDialogSheet` | 完成（未编译，P8-3） |
| `pages/call/settings/components/AvatarPickerSheet/` | `settings/components/AvatarPickerSheet.vue` + `.scss` | 头像选择抽屉 | 完成（未编译，P8-3） |
| `pages/call/settings/components/RingtonePickerSheet/` | `settings/components/RingtonePickerSheet.vue` + `.scss` | 铃声选择抽屉 | 完成（未编译，P8-3） |
| `pages.json`、`pages/index/home-config.uts` | `pages.json`、首页卡片 | 注册三个宿主页并把通话卡片接入首页 | 完成（未编译，P8-4） |

宿主入口页与模块内 `uni_modules/callkit-uvue/pages/call/index.uvue`（通话页）同名但职责不同：前者负责拨打，后者由 `CallLauncher` 跳转后负责通话中界面。

### 1. 根

| 目标文件 | 源文件 | 职责 | 状态 |
|---|---|---|---|
| `index.uts` | `index.ts` | 模块唯一对外入口，纯 re-export（含 `CALL_PAGE`、`useCallLauncher`、`useTUICallKit` 等） | 完成（未编译） |
| `TUICallKit.uts` | `TUICallKit.ts` | 对外 facade：`TUICallKitImpl`、`useTUICallKit`、`CompletionHandler`，模块级单例 | 完成（未编译，P8-1） |
| `package.json` | `package.json` | 模块声明，依赖 `tuikit-atomicx-uvue` | 完成（未编译） |
| `pages/call/index.uvue` + `.scss` | `pages/call/index.nvue` | 通话页壳：横竖屏、常亮、返回拦截、通知权限 | 完成（未编译） |

### 2. `components/` 顶层

| 目标文件 | 源文件 | 职责 | 状态 |
|---|---|---|---|
| `CallKitConfig.uts` | `CallKitConfig.ts`（2.7KB） | 通话配置：铃声、静音、悬浮窗、虚拟背景、来电横幅、AI 字幕（屏幕方向入口已删除） | 完成（未编译，P5）；P8-1 的 facade 直接消费其 `setXxx` 方法 |
| `CallLauncher.uts` | `CallLauncher.ts`（17.3KB） | 监听 `activeCall` / `selfInfo`，同步页面、跳通话页、铃声响停、震动、来电横幅（含 800ms 资料等待）、悬浮窗、前后台、设备预热与离场释放、字幕启停、iOS `configPictureInPicture` region 编排；`onAppHide` 在 Android 发 `CALL_AUTO_MINIMIZE_EVENT` | 完成（未编译）。模块级单例；P10 增加 `enableAITranscriber\|callId\|status` watch；`startWatchingCall()` 由 P8-1 的 `App.uvue onLaunch` 单点调用；2026-12-10 移除 `selectPictureInPictureUser()` 的后台选人冻结，保留 5 秒切换保护；同日 `readPictureInPictureKey()` 去掉成员摄像头位，摄像头变化仅后台强制清 `pipParamsSignature` |
| `Ringtone.uts` | `Ringtone.ts`（3.4KB） | 铃声资源选择与播放 | 完成（未编译，P5） |

### 3. `components/Common/`

| 目标文件 | 源文件 | 职责 | 状态 |
|---|---|---|---|
| `CallKitBottomSheet/index.uvue` + `.scss` | 同名 `.nvue` / `.scss` / `.ts` | 底部弹层容器与拖拽关闭 | 完成（未编译） |
| `CallKitBubble/index.uvue` + `.scss` | 同名 | 小气泡容器 | 完成（未编译） |
| `CallPanelHeader/index.uvue` + `.scss` | 同名 | 面板标题栏 | 完成（未编译） |
| `LightSheetHeader/index.uvue` + `.scss` | 同名 | 浅色面板头部 | 完成（未编译） |
| `InputDialogSheet/index.uvue` + `.scss` | `InputDialogSheet.vue` / `.scss` | 文本输入弹窗 | 完成（未编译） |
| `CallToast/useCallToast.uts` | `CallToast/useCallToast.ts` | 轻提示 | 完成（未编译） |

### 4. `components/CallView/`

| 目标文件 | 源文件 | 职责 | 状态 |
|---|---|---|---|
| `Top/TopBarView/index.uvue` + `.scss` + `locales/` | `CallView/Top/TopBarView/*` | 顶栏：画中画、计时、邀请；鸿蒙点最小化只弹 `call.minimizeUnsupported`（「暂不支持最小化」）并停止 `pip` 事件，与源端 `requestMinimize()` 一致；Android / iOS 仍 `emit('pip')` 走最小化 | 完成（2026-12-09 鸿蒙降级，未编译） |
| `Top/InviteMemberSheet/index.uvue` + `.scss` + `locales/` | `CallView/Top/InviteMemberSheet/*`（17.5KB） | 邀请成员弹层，接 P3 联系人层 | 完成（未编译） |
| `Bottom/CallControlPanel/index.uvue` + `.scss` + `locales/` | `CallView/Bottom/CallControlPanel/*`（nvue 329 行 + 组件逻辑） | 底部控制面板壳：组装 `panelData`、分发按钮动作、底部安全区计算、对外事件转发。界面由 native `call-control-view` 绘制。`background` 由宿主按 `isMulti` 下发，多人通话展开态从首次进入就有 native 半透明底（对齐交互稿 `#g3[data-party="multi"]:not(.immersive) .g-controls`），单人不带 | 完成（2026-12-16 多人常驻背景，未编译） |
| `Bottom/AudioRouteBubble/index.uvue` + `.scss` + `locales/` | `CallView/Bottom/AudioRouteBubble/*` | 音频路由气泡 | 完成（未编译） |
| `MoreMenuBubble/locales/` | `CallView/MoreMenuBubble/locales/*` | 更多菜单词条。源工程无独立视图，保持原样 | 完成（未编译） |
| `CallView/index.uvue` + `.scss` | `CallView/CallView/index.nvue` + `.ts` | 通话界面总装：按 `selfInfo.status` 切来电/通话中，悬浮窗最小化；监听 `CALL_AUTO_MINIMIZE_EVENT` 复用同一最小化链路处理 Android 进后台自动最小化 | 完成（未编译） |
| `CallView/ActiveCallView/index.uvue` + `.scss` + `locales/` | `CallView/CallView/ActiveCallView/*`（11.75KB） | 通话中界面：渲染层、顶栏、控制面板、音频气泡、邀请面板、沉浸态、实时字幕卡与字幕设置/语言抽屉 | 完成（未编译，P10 补齐字幕接线） |
| `CallView/ActiveCallView/CallRenderView/index.uvue` + `.scss` | `ActiveCallView/CallRenderView/*` | 包装 `call-core-view`，生成布局模板、头像、音量图标、等待动画，转发 `viewtap` / `captiontopchange` | 完成（未编译） |
| `CallView/ActiveCallView/Overlays/AudioCallingOverlay/index.uvue` + `.scss` + `locales/` | `CallView/CallView/Overlays/AudioCallingOverlay/*` | 语音呼叫中浮层 | 完成（未编译） |
| `CallView/ActiveCallView/Overlays/VideoCallingOverlay/index.uvue` + `.scss` + `locales/` | `CallView/CallView/Overlays/VideoCallingOverlay/*` | 视频呼叫中浮层 | 完成（未编译） |
| `CallView/ActiveCallView/Overlays/OutgoingOverlay/index.uvue` + `.scss` | `CallView/CallView/Overlays/OutgoingOverlay/*` | 去电浮层容器，只被 `ActiveCallView` 使用，故归入其目录 | 完成（未编译） |
| `CallView/IncomingCallView/index.uvue` + `.scss` | `CallView/CallView/IncomingCallView/index.nvue` + `.ts` | 来电界面容器 | 完成（未编译） |
| `CallView/IncomingCallView/IncomingRingingView/index.uvue` + `.scss` + `locales/` | `IncomingCallView/IncomingRingingView/*` | 来电响铃画面，头像脉冲改 CSS `transition`；全屏背景 `<image>` 单独用 `backdropSrc`，http 头像经 `avatarCache.downloadAvatar()` 落到本地临时路径再赋 src（鸿蒙用户已真机确认） | 完成（2026-12-09 背景修复，用户已真机确认） |
| `CallView/IncomingCallView/IncomingRingingView/IncomingControls/index.uvue` + `.scss` + `locales/` | `IncomingRingingView/IncomingControls/*` | 接听与拒绝按钮，调 `useCallLauncher()` | 完成（未编译） |

### 5. `components/AITranscriber/`

| 目标文件 | 源文件 | 职责 | 状态 |
|---|---|---|---|
| `useTranscription.uts` | `useTranscription.ts`（4KB） | 字幕开关、偏好持久化、`startOrStopTranscription()` | 完成（未编译，P10） |
| `locales/{zh-CN,en,index}.uts` | 四个组件各自的 `locales/` | 合并 14 条 `call.cc*` 词条，导出 `aiZhCN` / `aiEn`，由 `ActiveCallView` 注册 | 完成（未编译，P10） |
| `LanguagePickerSheet/index.uvue` + `.scss` | 同名 | 语种选择，复用 `CallKitBottomSheet`，header 内联 | 完成（未编译，P10） |
| — | `TapHintPill/` | 一次性轻点提示胶囊；交互稿不再挂载，目标端已删除，连同 `call.ccTapHint` / `call.ccEnableSub` 词条 | 已删除 |
| `TranscriptView/index.uvue` + `.scss` + `transcriptLayout.uts` | 同名（源端排版辅助为 `transcriptState`） | 字幕行模型、高度估算、实时列表与退场；排版纯函数与常量放 `transcriptLayout.uts`，昵称行与原文共用字号档位 | 完成（未编译，P10） |
| `TranscriptionSettingsSheet/index.uvue` + `.scss` | 同名 | 字幕设置面板，原生 switch 改自定义 toggle | 完成（未编译，P10） |

### 6. `utils/`（纯函数，逐个 `.ts` → `.uts`）

| 目标文件 | 职责 |
|---|---|
| `audioRoute.uts` | 听筒与扬声器设备 ID、按 ID 选设备 |
| `avatarCache.uts` | 头像下载与本地缓存（`downloadAvatar()` 返回 `uni.downloadFile` 的 `tempFilePath`，模块级 `Map` 按 URL 缓存；`IncomingRingingView` 全屏背景也走它，见「八、与源工程的差异」） |
| `callBeauty.uts` | 默认美颜应用 |
| `callEndReason.uts` | 结束原因到文案 key，含自身 locales 数据 |
| `callLeaving.uts` | 离场标记，抑制退场动画期间的状态刷新 |
| `callMultiMode.uts` | 是否多人通话；按 `callId` 粘滞的 latch（`chatGroupId` / `inviteeIds > 1` / `allParticipants > 2` 任一命中即置位），`useIsMultiCall()` 返回 computed、`isMultiCall()` 供 `CallLauncher` 直接读；`callId` 清空或换通复位。2026-12-10 补齐，与源端 `callMultiMode.ts` 一致 |
| `contactProfiles.uts` | 联系人资料缓存与补齐 |
| `controlPanelMetrics.uts` | 控制面板尺寸计算 |
| `icons.uts` | 图标与等待动画路径、音量图标映射、默认头像；按消费方分成 native 绝对路径与 uvue 工程相对路径两组 |
| `incomingBanner.uts` | 来电横幅文案 |
| `participants.uts` | 查找邀请人 |

`icons.uts` 按消费方分两组：`getVolumeLevelIcons()` / `getCallWaitingAnimation()` / `getDefaultAvatarPath()` / `getCallIconPath()` 经 `getStaticResourcePath` 转本地绝对路径，供 `call-control-view`、`call-core-view` 与 native 来电横幅使用，保持不变；`getCallImageSrc()` / `getDefaultAvatarSrc()` 返回 `/uni_modules/callkit-uvue/static/...` 工程相对路径，专供 uvue `<image>`。

路径分流原因：工程内 `livekit-uvue` 与 `pages/login` 等 45 处 uvue `<image>` 一律使用 `/static/...` 或 `/uni_modules/.../static/...` 相对路径，而原先 call 模块的 `<image>` 全部喂的是 native 用的绝对路径，文档此前写「native 视图与 uvue `<image>` 都需要该路径」是未验证判断，实际表现为图标不显示。现已把 `pages/call/**` 与 `CallView` 下所有 uvue `<image>` 切到相对路径；`CallControlPanel`（panelData）、`CallRenderView`（头像表）、`CallLauncher`（横幅）仍用绝对路径。真机加载结果待复编后确认。

例外（不是静态图标路径分流）：`IncomingRingingView` 的全屏背景 `<image>` 拿到的是来自资料的 http 头像 URL，鸿蒙下不能直接作全屏节点的 src，改走 `avatarCache.downloadAvatar()` 的本地临时路径；前景小尺寸头像仍可直接使用网络 URL。详见「八、与源工程的差异」与 `ALIGNMENT_PLAN.md` 2026-12-09 完成记录。

11 个文件均已完成，未编译。`audioRoute.uts` 因目标端没有设备列表能力，只暴露扬声器与听筒两个逻辑设备；`controlPanelMetrics.uts` 的安全区改由 `getNavigationBarInset()` 与 `uni.getSystemInfoSync().safeAreaInsets` 取大值。

### 7. `static/`

| 目标目录 | 来源 | 说明 |
|---|---|---|
| `static/icons/` | `tuikit-call/static/icons/`（58 png + 1 webp） | 全部导出，不改名 |
| `static/icons/` G1 新增 10 png | 交互稿 `scripts/icons.js` 的 `CallIcons` 定义（phone / history / settings / callOut / callIn / trash） | `tab_call{,_on}`、`tab_history{,_on}`、`settings`、`call_out`、`call_in`、`call_in_missed`、`history_empty`、`trash`；由 SVG path 用 sharp 按选中 / 未选中 / 未接 / 白色四色导出，供首页 tab bar、设置键、记录行方向与删除红框使用 |
| `static/anim/` | `static/icons/waiting_dots.gif` | 等待动画 |
| `static/ringtones/` | 源端铃声资源位置 | 待核实具体路径 |

共 60 个源端资源文件按原目录结构复制，另有 G1 新增的 10 个图标 PNG。

`static/icons/badge_mute.png` 于 2026-12-16 按最新交互稿把图形改成白色（交互稿 `.g-cell-mic` 取 `#fff`，仅用于多人宫格按人静音角标；原源端为红色）。同目录其他图标仍保持源端原样，唯一消费方是 `utils/icons.uts::getVolumeLevelIcons()` 的 `Mute`。

### 8. 宿主 `pages/call/`（不进模块）

源 `pages/scenes/call` 是应用侧入口，按 `pages/live/*` 的既有做法留在宿主。

逐文件职责与状态见「四、模块文件表 / 0. 宿主 `pages/call/`」，这里不重复维护文件树。入口页、选人页、设置页及基础控件均已完成（未编译）。

`CalleeInput` 的草稿提交不再用 `defineExpose({ flush })` 与父页面组件 ref，改为 `:draft` + `@update:draft` 显式双向绑定，由入口页在拨号、跳选人页前调 `commitDraft()`；理由见「七、已知转换点」。

## 五、多语言

沿用目标端现有方式，不做模块级统一表：

- 组件词条放各自 `locales/`，`zh-CN.uts` / `en.uts` 导出 `Map<string, string>`，`index.uts` 汇总。
- 组件内 `const localeMessages = new Map<string, Map<string, string>>()` 后 `registerComponentLocale(localeMessages)`。
- 模板里只能调 `tt` / `ttp`（`i18n/index.uts` 的箭头函数版），不能直调 `t`。
- key 前缀保持源工程：`call.`、`ic.`、`cp.`、`acv.` 等。
- `utils/callEndReason.uts`、`utils/incomingBanner.uts` 属于核心层，直接向根 i18n 注册，不依赖 `components/*/locales`。

## 六、样式

- 每个组件独立 `.scss`，`.uvue` 内 `<style lang="scss" src="./index.scss">` 或 `@import`，按 module 内既有写法统一。
- uvue 无 `display` 简写默认值差异：`view` 默认 `flex-direction: column`，源 `.nvue` 里写 `flex-direction: row` 的地方要逐条核对，未声明的 row 布局需补上。
- 不用 `*` 选择器、后代选择器、属性选择器。源 `.nvue` 里若存在，改为扁平 class。
- `scoped` 保留。

## 七、已知转换点

| 源写法 | 目标写法 | 结论 |
|---|---|---|
| `declare const uni: any` | 删除，直接用全局 `uni` | 已核实。UTS 下 `uni` 是编译期确定类型 |
| `declare function getCurrentPages(): any[]` | 删除，用 `getCurrentPages(): Array<UniPage>` | 已核实。4.31+ 返回 `UniPage` |
| `uni[TUICALLKIT_KEY]`、`uni.$lastPage` | 模块级 `let instance: XImpl \| null` 或导出的单例对象 | 已核实。不能给 `uni` 动态挂属性，编译不通过 |
| `uni.navigateTo({ events, success: res.eventChannel })`、`getOpenerEventChannel()` | 去程用 URL 参数加 `onLoad(options)`（`OnLoadOptions`）；回程用 `uni.$emit/$on`，或 `UniPage.$vm.$callMethod('method')` | 已核实。`NavigateToSuccess` 只有 `errMsg`，无 `eventChannel`；`getOpenerEventChannel` 文档零命中 |
| `uni.onAppShow` / `uni.onAppHide` | `import { onAppShow, onAppHide } from '@dcloudio/uni-app'` | 已核实。目标工程 `livekit-uvue/components/Pusher/usePusherAppHideShow.uts` 已是这个写法 |
| `page.$page.fullPath` | `UniPage.route: string` + `options: UTSJSONObject` | 已核实。`UniPage` 没有 `fullPath` |
| `plus.screen.lockOrientation('landscape-primary')` | `getCurrentPages().at(-1)!.setPageStyle({ pageOrientation: 'landscape' } as UTSJSONObject)` | 已核实。只有 `auto` / `portrait` / `landscape`，没有方向细分；鸿蒙 VDOM 模式不支持，iPad 需在 `Info.plist` 配置 |
| `plus.android.requestPermissions` | `uni.requestSystemPermission({ permissions, success, fail } as RequestSystemPermissionOptions)` | 已核实。5.25+，Android 与鸿蒙可用，iOS 不适用 |
| `plus.io.convertLocalFileSystemURL` | `uni.convert2AbsFullPath(path)`（5.32+） | 已核实。`<image>` 与 `InnerAudioContext.src` 直接用工程相对路径即可，不必转换 |
| `playCallRingtone` / `stopCallRingtone` | `uni.createInnerAudioContext()`，用完 `destroy()` | 已核实。Android、鸿蒙的业务主路径是 JS 侧播放器（P4 给鸿蒙补了 AVPlayer 兼容兜底，Android 桥接仍为空实现）；iOS 自 2026-12-08 起由 `Ringtone.uts` 条件编译改走桥接 `CallRingtonePlayer`（TRTC `startPlayMusic`，自带 `fallbackPath` 回退），解决切后台、开麦后无声，见 `ALIGNMENT_PLAN.md` 同日记录 |
| `warmUpCallDevice()` | 保持 `warmUpCallDevice()` | 已核实。源端 `CallState.bindEvent()` 第 677 行确实调用；P4 已补齐三端桥接（Android 走 `CallDeviceWarmUp`、iOS 走 `CallStateStore.ensureStarted()`、鸿蒙取 `RoomStore.shared()`），不再用 `useDeviceState()` 替代 |
| `getNavigationBarInset()` | 保持 | P4 已补齐。`controlPanelMetrics.uts` 用它计算底部安全区；Android 走 `SystemInsetsHelper`，iOS 返回 `-1`，鸿蒙由 `getWindowAvoidArea` 异步缓存后返回，未取到时仍为 `-1` |
| `showNativeToast()` | 保持 | P4 已补齐。`useCallToast.ts` 用它显示提示；Android / iOS 走 `ToastManager`，鸿蒙用 `uni.showToast` |
| `uni[__TUIKIT_CALL_STATE__]` 全局状态 | 模块级 `ref` 与 `Map` 常量 | 已核实。目标端 `LiveListState.uts` 也是模块级单例 |
| `initCallEngine()` | 不调用 | 已核实。Android / iOS 为空实现，鸿蒙 P4 改为显式日志；源端 `CallState` 也从未调用，引擎由 `CallModule.createModule` 起 |
| `startFloatWindow(options, callback?)` | `startFloatWindow(options, callback)`，callback 必填 | 已核实。目标端 `startFloatView` 第二参数必填 |
| `defineExpose({ flush })` | 保持 `defineExpose({ flush })` | 已核实。目标工程已有 5 处使用，见 `tuikit-atomicx-uvue/components/common/ActionSheet/index.uvue` |
| `uni.getSystemInfoSync().safeArea` | 保持，或改用 `uni.getWindowInfo().safeAreaInsets` | 已核实。两种写法目标工程都在用 |
| `Record<string, T>` | `Map<string, T>` 或 `UTSJSONObject` | 项目既有约定 |
| `interface X` | `type X = { ... }` | 项目既有约定 |
| 可选属性 `a?: T` | 保留，但给默认值避免 `null` 判定散落 | 项目既有约定 |
| `<call-core-view>` 的事件 `@viewtap`、`@captiontopchange` | 确认 uvue 组件 `emits` 声明与 native 事件名一致；`captiontopchange` 按「数字 / JSON 归一化」解析 | 声明已核对，iOS 回包形态待真机核对（P9） |
| `<call-control-view>` 的 `buttontap` / `insetchange` | iOS 是 `Map{detail:Map{key/bottom}}`、Android 是直接 string/Float，业务层统一按「数字 / 字符串 / JSON 归一化」解析 | P6 已实现，逐条真机核对留 P9 |
| `uni.requireNativePlugin('animation')` 的头像脉冲 | CSS `transition: transform` + `setInterval` 切 scale | uvue 不支持 nvue/weex 动画插件 |
| `useStatusBarHeight()` / `useBottomInset()` | `uni.getSystemInfoSync().statusBarHeight` / `safeAreaInsets?.bottom` | 目标端无这两个工具 |
| `:lines="1"` | CSS `overflow: hidden; text-overflow: ellipsis; white-space: nowrap;` | uvue `<text>` 无 `lines` 属性 |
| `v-model:visible` | `:visible` + `@update:visible` | 与 P5 `InputDialogSheet` 一致 |
| `Promise.all` + `Record` 头像映射 | 串行 `async/await` + `UTSJSONObject` + token 防迟到 | UTS 下 `JSON.stringify(Map)` 不可靠，iOS prop 需要 JSON 字符串 |
| 正则分隔多 User ID | `split(separator).join(' ')` 后 `split(' ')` | 与 i18n 的字符串替换做法一致 |
| `uni.$lastPage` 回退 | 当前只 `uni.navigateBack({ delta: 1 })`，延迟 200ms 再起悬浮窗；`CallLauncher` 内部另有模块级 `lastPage` 供离场回退 | P8 抽成跨页面导航单例 |
| `uni.onAppShow` / `uni.onAppHide` | `onAppShow` / `onAppHide` from `@dcloudio/uni-app` | P7 在 `CallLauncher.startWatchingCall()` 注册前后台标记 |
| `plus.screen.lockOrientation` | `UniPage.setPageStyle({ pageOrientation } as UTSJSONObject)` | 只有 `auto` / `portrait` / `landscape`；鸿蒙 VDOM 不支持，页面内 try/catch 静默跳过 |
| `plus.android.requestPermissions` | `ensureAndroidPermission('android.permission.POST_NOTIFICATIONS')` | 目标端权限工具已封装 `UTSAndroid.requestSystemPermission`，调用方不再判系统版本 |
| `getStaticResourcePath` 二次转换横幅图标 | 直接用 `getCallIconPath()` / `getDefaultAvatarPath()` | P5 起图标工具已统一返回本地绝对路径 |
| `navigateTo({ complete })` / `navigateBack({ success, fail })` 的导航锁 | 发起后 `setTimeout(400ms)` 解锁 + `needsReroute` 补跳，延时任务用 `callId\|status` 快照 | 不依赖 uvue 回调签名，忽略迟到任务 |
| `page.$page.fullPath` | `UniPage.route` 前补 `/` | P0 已核实，`getCurrentPages()` 在 `.uts` 模块内可用 |
| `useTranscription()` watcher | `CallLauncher.startWatchingCall()` 内增加 `enableAITranscriber\|callId\|status` watch | P10。并入启动器 App 级监听，避免页面级 effect scope 卸载后丢失 |
| `useTUICallKit()` 首次实例化时启动 watcher | `App.uvue onLaunch` 单点调 `useCallLauncher().startWatchingCall()`，facade 不启动 | P8-1。避免宿主页面首次调用 facade 时把 watcher 绑进页面 effect scope 后被销毁；App 级 `onAppShow` / `onAppHide` 存活情况待 P9 真机核对 |
| facade 的 `params?: any` / `completion?: CompletionHandler` | `params: CallParams \| null = null` / `completion: CompletionHandler \| null = null`，构造 `CallsOptions` 时直接 `params: params`，调用点可显式传 `null` | P8-1 目标 SDK 已有 `CallParams` 与强类型 options；第六轮编译实测类方法 `?:` 在 Kotlin 侧仍生成必填参数，默认值是否生成 Kotlin 默认实参待复编确认 |
| `// @ts-ignore` + `declare const uni: any` 调 `hybirdCallExperimentalAPI` | 直接 `import { hybirdCallExperimentalAPI } from '@/uni_modules/tuikit-atomicx-uvue'`，用 `CallExperimentalAPIOptions` 构造 | P8-1。与 `tuikit-atomicx-uvue/utils/keyMetrics.uts` 写法一致 |
| `interface CompletionHandler` | `export type CompletionHandler = { ... }` | P8-1。项目既有约定 |
| `@/uni_modules/tuikit-call` 包根 | `@/uni_modules/callkit-uvue/index.uts` 显式路径 | P8-1。模块声明是 `component-uts`，包根留给 utssdk 插件解析；目标工程其余 import 都写全 `.uts` 路径 |
| `navigateTo({ events, success: res.eventChannel.emit })` | 好友选人已并入首页，`ContactsPanel` 用 `modelValue` / `update:modelValue` 双向绑定回传 | G1 重构。uvue 无 `eventChannel`，且不再有跨页选人 |
| `defineExpose({ flush })` + 父页面 `ref<any>` | 组件用 props / emit 显式双向绑定，列表行点击立即提交，主入口不持有输入草稿 | G1 重构。避免组件实例方法在 UTS 下类型不稳定 |
| `Set<string>` ID 去重 | `Map<string, boolean>` | P8-2 |
| `uni.getStorageSync()` 存整个设置对象 | 五个独立 key 分存 string / boolean / number | P8-2。UTS 不解析对象返回值 |
| `env(safe-area-inset-bottom)` / `constant()` | `uni.getSystemInfoSync().safeAreaInsets?.bottom ?? 0` 拼 `:style` 字符串 | P8-2。与 `livekit-uvue/components/Common/Drawer` 一致 |
| `overflow-y: auto` + `100vh` | `<scroll-view scroll-y>` + 根 view `flex: 1` | P8-2。uvue 容器不支持 CSS 滚动 |
| 后代选择器 `.toggle-on .toggle-knob` | `.toggle-knob-on` 独立 class | P8-2 |
| 模板对象 `:class` / `:style` | 脚本 computed 字符串或字符串数组字段 | P8-2，与 P6 组件一致 |
| `VideoQuality` enum 传给 `quality: number` | `VideoQualityValue.XXX`（`tuikit-atomicx-uvue/types/live/enumValues.uts` 的 number 常量），不用 `as number` | 第七轮编译实测：enum 成员放进对象字面量再整体 `as Type` 会触发编译期 `ClassCastException: VideoQuality cannot be cast to java.lang.Number`；公共常量表的值与 enum 逐项一致 |
| 模板 `{{ t('key') }}` | `{{ tt('key') }}`，脚本内仍用 `t()` / `t(key, params)` | 模板只能调用 const 箭头函数，见 `i18n/index.uts` |
| `getOpenerEventChannel()` + `channel.on('init')` / `channel.emit('confirm')` | 无跨页传递，`ContactsPanel` 直接 `emit('update:modelValue', ids)` | G1 重构。独立好友选人页已下线 |
| `friendList.filter/map/find/concat` | for 循环构造 `FriendRow[]` 行模型，模板只渲染字段 | P8-3。UTS 数组高阶函数与模板函数调用均收敛到脚本 |
| `v-show` 抽屉 | `v-if` | P8-3，uvue 不支持 `v-show` |
| `display: grid` + `grid-template-columns` | `flex-direction: row; flex-wrap: wrap;` + `width: 25%` | P8-3，uvue 不支持 grid |
| `max-height: 70vh` / `60vh` | 固定 `height: 420px` / `360px` | P8-3，uvue 不支持 vh |
| `profileTick` 强制刷新 computed | 直接读 `useLoginState().loginUserInfo` 响应式 ref | P8-3。facade 的 `setSelfInfo` 成功后写回登录态 |
| `background-image: linear-gradient(...)` | 纯色 `background-color` | P8-3，uvue 不支持 CSS 渐变 |
| 五个 toggle 的对象 `:class` | `computed<ToggleClasses>` 一次生成十个字符串字段 | P8-3 |
| 字符串 `enum`（`SourceLanguage` / `TranslationLanguage` / `InterpretationVoice`） | 字符串常量 + `type` 别名 | P10。UTS 枚举只承载数值，协议字符串用常量表达 |
| `Record<string, string>` 译文映射 | `UTSJSONObject` + `getString(targetLanguage)` | P10。去掉 `Object.keys` / `Object.values` 遍历 |
| `uni[__TUIKIT_AI_TRANSCRIBER_STATE__]` | 模块级 `Map<string, AITranscriberStateImpl>` | P10，与 P3/P5 单例写法一致 |
| `stateChanged` / `queryState` 的 `JSON.parse` 任意类型 | `parseJsonObject` / `JSON.parseArray<UTSJSONObject>` + `getStringOr` / `getNumberOr` | P10。沿用目标端 `roomParsers.uts` 与 `utsUtils.uts` |
| 字幕偏好整个对象存 storage | 四个分键 storage（`showOriginal` / `fontSize` / `targetLanguage` / `isDefault`） | P10，与 P8-2 设置页一致 |
| 具名插槽 `<template #close>` | header 内联在 Sheet 内 | P10。抽屉仍复用 `CallKitBottomSheet` |
| 原生 `<switch>` + `@change` | 自定义 toggle view + `@click` | P10。目标端无 `<switch>` 先例，统一用 P8 设置页写法 |
| `:style` 返回对象、`lines="1"` | 行模型里的 `rowStyle` / `textStyle` 字符串、CSS 省略号 | P10 |
| 退场行的 `position: absolute` | 透明度淡出后移除 | P10。uvue 下绝对定位与高度联动不稳定，视觉差异待 P9 核对 |
| `defineExpose({ showHintOnce })` | 只保留 `trigger` prop 驱动 | P10。宿主未调用暴露方法 |
| `CallModule.queryRecentCalls` 传 `cursor` / `count` | 传 `resultType`（`cursor` 的整数偏移）/ `count`，解 `data` 中的 snake_case 数组 | 2026-12-09。`cursor` 是 `CallStore` 公开接口参数，原生引擎接口用 `resultType`；鸿蒙无 CallStore 旧通道，详见 `ALIGNMENT_PLAN.md` 同日完成记录 |

依据：离线 uni-app x 文档库逐条比对（`api/navigator.md`、`api/event-bus.md`、`api/unipage.md`、`api/request-system-permission.md`、`api/convert2-abs-full-path.md`、`api/create-inner-audio-context.md`、`collocation/pagesjson.md`、`collocation/app.md`）。本次只做静态核对，未编译、未真机运行。

## 八、与源工程的差异（有意为之）

| 差异 | 原因 |
|---|---|
| 模块名 `callkit-uvue` | 与 `livekit-uvue`、`education-uvue` 的 `<域>-uvue` 命名一致 |
| 入口页留在宿主 `pages/call` | 与 `pages/live/*` 一致，入口页属于应用侧 |
| 通话页留在模块内 `pages/call` | `CallLauncher` 必须能独立跳转，模块需自带该页 |
| 每组件 `index.ts` 合并进 `index.uvue` | uvue 组件不需要单独的组件名导出文件 |
| 来电横幅三端各写一份 | 决策 5。源端本就是加到 window / decorView 的应用内原生视图，目标端补同构实现 |
| 底部控制面板三端全 native | 决策 7。Android 与 iOS 移植，鸿蒙新写 ArkTS 版（`arkts/call/CallControlView.ets`），理由见 `ALIGNMENT_PLAN.md`「二点一」与「二点二」 |
| 来电横幅鸿蒙挂窗口 overlay 而非 `decorView` / `keyWindow` | 鸿蒙无 decorView；用 `window.getLastWindow` 的 `UIContext.getOverlayManager()` + `ComponentContent`，同为应用内顶层视图 |
| 鸿蒙 `startFloatView` 明确降级 | 系统级浮窗需 `ohos.permission.SYSTEM_FLOAT_WINDOW`，且业务层已无调用方；回 `-3`（`FloatWindowCodeValue.UNSUPPORTED`）并给明确错误信息，不伪装成已实现。2026-12-09 曾试系统画中画，同日按用户决定收回；顶栏最小化入口改弹「暂不支持最小化」 |
| `<call-control-view>` 的事件 `@buttontap`、`@surfacetap`、`@insetchange` | 与 `call-core-view` 一样需确认 uvue 组件事件声明与 iOS 回包形态，见第七节 |
| P6 首版 `ActiveCallView` 不含 AI 字幕视图 | P10 已补齐四个字幕组件与 `toggle-captions` 接线；控制面板按钮状态跟随 `CallKitConfig.enableAITranscriber` |
| `CallLauncher` 先落最小动作版 | P6 来电控件与控制面板需要 `acceptIncoming` / `rejectIncoming` / `hangup`；页面联动、铃声、横幅与前后台在 P7 补 |
| uvue 组件 `<style>` 不加 `scoped` | 与 `education-uvue` / `livekit-uvue` 目标工程既有写法一致，样式靠独立 `.scss` 隔离 |
| 通话页 `pageOrientation: auto` + 运行时 `setPageStyle` | 源端用 `plus.screen` 锁方向；uvue 只有三档，鸿蒙 VDOM 不支持锁定 |
| `CALL_PAGE` 定义在 `CallLauncher` 而非 `index.uts` | 避免入口与启动器循环引用，`index.uts` 只做 re-export |
| facade 落在 `TUICallKit.uts` 而非 `index.uts` 内 | 与源端 `TUICallKit.ts` 一一对应，`index.uts` 保持纯 re-export；类名沿用 `TUICallKitImpl` |
| facade 不在内部启动通话 watcher | 只在 `App.uvue onLaunch` 单点启动，避免页面级 effect scope 卸载后监听丢失；源端在 `useTUICallKit()` 首次实例化时启动 |
| `App.uvue` 用显式 `index.uts` 路径 | `component-uts` 模块的包根由 utssdk 插件解析，普通 UTS 入口必须写全路径 |
| 来电响铃全屏背景图先下载到本地再赋值 | 鸿蒙 uvue 的 `UniImageElementImpl` 把 `<image>` 隐藏到 `onComplete` 且 `loadingStatus=0` 才显示，铺满全屏的 `<image>` 直接用 http(s) 头像 URL 表现为纯黑（前景头像用同一 URL 正常，且无 `error` 回调）。`IncomingRingingView` 用 `backdropSrc` + `avatarCache.downloadAvatar()` 的 `tempFilePath` 绕开，只影响背景节点；用户已真机确认，排查过程见 `ALIGNMENT_PLAN.md` 2026-12-09 完成记录 |
