# education-uvue 工作记录

更新时间：2026-12-02（教育演示页迁入模块 `uni_modules/education-uvue/pages/education/`，页面路径同步迁移，均未编译。逐项记录见 `ALIGNMENT_PLAN.md`，文件职责见 `FILE_MAP.md`）

2026-12-02：教育演示页迁入模块。用 `git mv` 把 `pages/education/lobby.uvue`、`index.uvue` 移到 `uni_modules/education-uvue/pages/education/`，保留已暂存的改动与重命名；两页样式拆成同名 `.scss`。页面路径统一为 `/uni_modules/education-uvue/pages/education/<页面名>`，同步迁移 `pages.json` 的两条注册路径、`pages/index/home-config.uts` 的教育卡片路由、`uni_modules/education-uvue/index.uts` 的 `EDU_CLASSROOM_PAGE`、`lobby.uvue` 的 `navigateTo`。`FILE_MAP.md` 新增模块内页面小节，模块外文件表改为宿主接线；`ALIGNMENT_PLAN.md` 描述当前流程的路径已同步。下文历史记录里的 `pages/education/*` 均为迁移前路径，不再代表当前位置。未编译。

2026-12-02：移除教育场景内的退出登录。删除 `EduLogoutDialog`、账号弹层的退出按钮与样式、`logout.png`、`preclassAccount` 的确认与登出状态、`courseSource` 和 `preclassState` 的 `logout`、`EduPreclassView` 的 `logout` 事件、`lobby` 的 `onLogout`、`education.preclass.logout/logoutConfirm/loggedOut` 词条。退出登录只保留在 demo 的 `mine` 页。均未编译。

2026-12-02：竖屏聊天输入框键盘避让改为「输入条浮在键盘正上方、页面不上顶」。`EduChatComposer` 从 `EduChatPanel` 提到 `EduChatDock` 与聊天面板平级，按 `windowMetrics.layout.chat` 的左右位置在整个聊天区容器上绝对定位，`bottom` 取面板底边距加 `keyboardState.height`，不再被 56px 占位块和面板圆角裁掉（uvue 的 `view` 默认 `overflow: hidden`，删掉 `overflow: hidden` 并不会变成可见）；`EduChatPanel` 只保留 56px 占位、列表末尾占位与贴底跟随。键盘高度在组件 `keyboardheightchange` 之外补 `uni.onKeyboardHeightChange` 全局监听（`onMounted` 注册、`onUnmounted` 释放），覆盖部分 App-Android 版本组件事件不上报的情况，`blur` 仍清零。输入框自读 `chatState` 的禁言态与占位文案并直接发送，`:adjust-position="false"` 保持页面不被上推，横屏 `EduBarrage` 不变。未编译、未真机验证，键盘高度是否已含底部安全区需真机确认。

## 一、目标

在 uni-app x 上用 uvue 实现 H5 教育场景（学生端，1v1）。H5 参考源码：`TUIRoom/miles-hybrid_uikit/hybrid_uikit/conference/packages/TUIRoomKit-web-atomicx-vue-next/roomkit`。
不含白板。视频区域参考标准会议的原生视图方案。

## 二、代码位置

迁移后的代码仓库：`TUIRoom/miles-atomic-uikit/atomic_uikit/uniapp/hbuilder_uniappX`。此前的试验目录 `~/Demos/uniappx` 不再使用。

| 路径 | 说明 |
|---|---|
| `uni_modules/education-uvue/` | 教育组件，本文档所在目录。`components`、`pages`、`state`、`i18n`、`locales`、`theme`、`utils`、`static` |
| `uni_modules/tuikit-atomicx-uvue/` | 原生 SDK 封装。`utssdk/app-android/kotlin/room`、`utssdk/app-ios/swift/room` 下有房间渲染视图（`RoomRenderView`、`StandardRoomView`、`roomcoreview.vue`），另有 `state`、`types`、`components` |
| `uni_modules/tuikit-live-next/` | 直播组件，可作为 uvue 组件写法和 `tuikit-atomicx-uvue` 调用方式的参考 |
| `uni_modules/education-uvue/pages/education/lobby.uvue` | 课前页 demo 入口，模块内页面 |
| `uni_modules/education-uvue/pages/education/index.uvue` | 课堂页 demo 入口，模块内页面 |
| `pages/index/home-config.uts` | 首页卡片配置。已有“教育”卡片，路由 `/uni_modules/education-uvue/pages/education/lobby`，`enabled: true` |
| `pages/login/login.uvue` | 登录页 |
| `pages.json` | 已注册 `uni_modules/education-uvue/pages/education/lobby` 和 `uni_modules/education-uvue/pages/education/index`，页面级 `pageOrientation: auto`，没有全局横竖屏配置 |

### 组件分层（2026-11-24 五批完成，尚未编译）

三层结构：入口 → 屏幕 → 砖。入口只做页面事件转发（`join` / `leave` / `exit` / `logout`），屏幕只做装配加窗口尺寸跟踪，砖自己读状态、自己管开关。判断标准：只被一个屏幕使用的留在该屏幕目录，出现两个屏幕的真实使用方才进 `shared/`（以 grep 实际引用为准）。

```
components/
├── entry/                    页面直接引用这一层，各 28 到 36 行
│   ├── EducationView/        课堂入口：监听退出原因与离房信号
│   ├── EduPreclassView/      课前入口：监听进房与登出信号
│   ├── EduPrecheckView/      课前设备检测入口：确认进入或返回
│   └── EduEntryLoading/      进房 loading，仅 pages/education/index 使用
├── classroom/
│   ├── ClassroomScreen/      装配：Topbar、Stage、ChatDock 加 8 个浮层，onResize
│   ├── Topbar/               EduTopbar  EduIconButton  EduMicButton  EduCameraButton  EduNetworkBadge
│   ├── Stage/                EduStage  EduStageSlot  EduVideoSurface  EduStageEmpty  ParticipantTileEduMobile
│   ├── ChatDock/             EduChatDock  EduChatPanel  EduBarrage  EduChatComposer
│   └── overlays/             EduInviteDialog  EduTrophyFx  EduToast
│       └── Popups/           EduSheet  EduLeaveCard  EduInfoSheet  EduNetworkSheet  EduFaultSheet
├── precheck/
│   └── PrecheckScreen/       装配：PrecheckPreview  PrecheckDevices  PrecheckSelect（各一个目录）
├── preclass/
│   ├── PreclassScreen/       装配：Topbar、DatePanel 加 CourseList、Detail、Account
│   ├── EduPreclassTopbar/  EduCourseDetail/
│   ├── Calendar/             EduDatePanel  EduDateHead  EduWeekChips  EduMonthGrid
│   ├── CourseList/           EduCourseList  EduCourseCard  EduCourseEmpty  EduCourseSkeleton
│   └── Account/              EduAccountSheet  EduLogoutDialog
└── shared/                   EduConfirmDialog  EduMicLevel  EduSlashIcon  EduSwitch
```

说明：课前首页的设备预览（`ReadyPreview`、`EduReadyPreview`、`EduPreviewCard`）已在对齐交互稿 P1 删除，设备预览改在进入课堂前的检测页（`precheck/`，P20）。批次 5 里对应的描述是历史记录。

页面引用写法：`@/uni_modules/education-uvue/components/entry/EducationView/EducationView.uvue`。`EducationView` 不再有 `roomName` / `durationMinutes` props，标题与时长由砖直接读 `useEduSettings()`，`pages/education/index.uvue` 已同步去掉传参。

状态归属规则：

- 浮层开关：`state/overlayState.uts` 单例（leave / info / network），故障弹窗的开关在 `faultState.activeDevice`，邀请与录制弹窗由各自 state 的数据驱动。
- 窗口尺寸：`state/windowMetrics.uts` 单例（`box`、`layout`、`landscape`、`anchorTop`、`anchorLeft`），课堂与课前共用，由两个屏幕各自的 `onResize` 刷新。
- 离房、进房、登出：用递增计数器信号（`leaveFlow.left`、`preclassNav.joinSeq`、`preclassAccount.loggedOutSeq`），砖只写信号，入口 `watch` 后 `emit`，避免逐层转发事件。
- 课前页的页面状态（当前屏、选中课程、账号面板、复制反馈）在模块级单例里，`PreclassScreen` 卸载时 `nav.reset()` 清空。

## 二点五、组件分层重构

| 批次 | 内容 | 状态 |
|---|---|---|
| 1 | 目录分层，纯搬家改 import，零逻辑改动 | 已完成，未编译 |
| 2 | 删除 23 个文件里的 `theme` prop，组件改读 `useEduSettings().theme` | 已完成，未编译 |
| 3 | `EduStage` + `EduStageSlot` + `EduChatDock`，`windowMetrics` 取代入口里的布局计算；`EduChatPanel` / `EduBarrage` 改读 `chatState` | 已完成，未编译 |
| 4 | `EduMicButton` / `EduCameraButton`（经 `deviceControl.uts`）、`overlayState`、浮层自持开关、`extrasSource`（343 行）拆为 `faultState` / `invitationState` / `trophyState` / `networkState` / `classroomNotices` 后删除 | 已完成，未编译 |
| 5 | 课前页对称：`PreclassScreen`、`EduPreclassTopbar`、`EduReadyPreview`、`EduCourseList`、`EduAccountSheet`、`EduLogoutDialog`，加 `preclassNav` / `preclassAccount` / `preclassCopy` | 已完成，未编译 |

验收指标（2026-11-24 脚本统计）：

| 指标 | 目标 | 实测 |
|---|---|---|
| 入口文件行数 | 不超过 120 | `EducationView` 36，`EduPreclassView` 28 |
| 单组件 props 数 | 不超过 6 | 最大 7（`EduConfirmDialog`，通用确认框，未动），其余不超过 6 |
| 入口持有浮层开关 | 0 | 0 |
| 入口里的业务判断（故障、全员静音） | 0 | 0，分别在 `deviceControl`、`faultState` |
| 单个 state 文件行数 | 不超过 100 | `invitationState` 128、`faultState` 104 略超；`roomSource` 304、`courseSource` 292、`chatSource` 269 是 SDK 适配层，本轮没有动 |
| 单目录子项 | 不超过 8 | `components/` 下全部满足；`state/` 仍是平铺的 30 多个文件，没有分子目录 |

校验方式：脚本检查 383 条 import 全部能解析到文件、所有具名导入在目标文件里有导出；全局检索没有 `useExtrasSource`、`extras.`、`:theme=`、`props.theme` 的残留；IDE lint 无告警。没有编译，也没有在真机或模拟器上运行。

已知风险，编译后优先确认：

1. `EduStage`、`EduChatDock`、`EduAccountSheet` 的根节点是铺满父级的绝对定位透明 view（uvue 不确定是否支持多根节点，所以没用 fragment）。需要确认它们不拦截下层触摸，课堂里 Stage 下面没有可交互元素，Dock 的聊天面板在它之上。
2. `onResize` 现在放在 `ClassroomScreen` / `PreclassScreen` 里，原来在入口组件里。需要确认嵌套组件里这个生命周期仍会触发（横竖屏切换）。
3. `useClassClock` 在 `setup` 里调用了 `onMounted` / `onUnmounted`，计时器按持有者计数启停。
5. 邀请的拒绝提示、设备故障的权限引导（`denied` 时跳系统设置）从入口搬到了 `invitationState.reject` 与 `EduFaultSheet`。

批次决定：

- 组件名只在被重写的批次里改名，纯搬家的保持原名。
- `shared/` 只留真正跨屏的 3 个；`EduSheet`、`EduToast`、`EduVideoSurface`、`EduStageEmpty`、`EduEntryLoading` 都只有单侧使用，放在对应屏幕目录。
- 这个模块在 `HEAD` 里还没有文件，`git mv` 没有历史可保留，`git diff -M` 看不到重命名。
- 做批次 1 时对 `education-uvue` 与 `pages/education` 执行过 `git add -A`，没有提交。

## 二点六、走查清单（注释与方法命名）

每次改完代码、提交前按这份清单过一遍。最近一次走查：2026-11-26，结果见各项后面的状态。

### 1. 注释

- [x] 模块内 `.uvue`、`.uts`、`.scss` 不留任何注释（`//`、`/* */`、`<!-- -->`），意图靠命名表达。条件编译指令（`#ifdef`、`#ifndef`、`#else`、`#endif`）不算注释，必须保留。
- [x] 检查命令：`grep -rnE "(^|[^:'\"])//|/\*|<!--" --include='*.uvue' --include='*.uts' --include='*.scss' . | grep -v "#ifdef\|#ifndef\|#endif\|#else"`，结果应为空。本次走查结果为空，没有需要删除的注释。

### 2. 方法命名

- [x] 方法名以动词开头，读名字就能说出它做什么。判断：把名字念成「去做某事」，通顺即可。
- [x] 独立函数名要带上对象，不能只有一个泛动词。`reset`、`select`、`toggle`、`measure`、`rebuild`、`answer`、`run`、`track` 这类单词单独出现时都要补对象，例如 `selectDay`、`toggleMenu`、`measureTextWidth`。挂在状态对象上的方法可以靠对象名补语义（`keyboard.reset()`、`menu.close()`），不强求。
- [x] 返回布尔值用 `is` / `has` / `should` 开头；返回数量用 `count`；返回文本用 `format`。名字不能和返回类型对不上（`countUnreadText` 返回数字，改为 `countUnreadMessages`）。
- [x] 同一件事全模块一个叫法：`copyRoomID` 与 `copyRoomId` 统一为 `copyRoomID`，`goToday` 与 `backToday` 统一为 `goToToday`，`activate` 这类含糊的生命周期名按真实动作命名（`resumeClock` / `pauseClock`、`enterPreclass` / `leavePreclass`）。
- [x] 例外，不改：
  - `t`：i18n 约定入口，全模块通用。
  - `useXxx`：Vue 组合式函数约定。
  - `onXxx`：事件处理函数，`Xxx` 是事件名；含糊的（`onStart`、`onTest`、`onPick`）已改为说明做什么（`onEnterClass`、`onTestSpeaker`、`onPickOption`）。
  - `getXxx`、`readXxx`、`buildXxx`、`computeXxx`、`formatXxx`、`isXxx`、`hasXxx`、`shouldXxx`：已是动词，职责由后半段说明。
- [x] 已知遗留已处理（2026-11-26）：
  - `padTwoDigits`：只保留 `utils/clock.uts` 里导出的一份，`scheduleTime.uts` 改为导入。
  - `getRoomID`、`getSelfID`：合并到新增的 `state/identity.uts`，导出 `getCurrentRoomID`、`getLoginUserID`；`chatSource`、`roomSource`、`trophyState`、`classroomNotices` 改为调用，`trophy.uts` 里内联读取房间号的写法一并换成 `getCurrentRoomID`。`chatSource` 里的 `getOwnerID` 只此一处使用，保留原位。
  - `readTrophyCount`：只保留 `classroomMeta.uts` 的一份，`trophy.uts` 改为导入；两处实现逻辑等价。
  - `foldOrSend`：拆出 `collapseBarrage`（折叠，与 `expandBarrage` 对称），按钮的点击处理改名为 `pressActionButton`，只负责按当前模式分发到 `collapseBarrage` 或 `sendDraft`。模板里不用三元表达式直接调用，避免 uvue 事件表达式兼容问题。
  - 未合并：`userName`、`userAvatar`、`userID` 在 `courseSource`、`precheckState` 里各有一份读取登录用户资料的计算属性，与上面同类，但不在本次范围内，需要时单独处理。

### 3. 改名操作规程

- [x] 一次只在明确的文件范围内按词边界替换，不做全仓盲替换。
- [x] 不能被误改的三类字符串：i18n 词条 key（`education.preclass.backToday` 是 key，不是方法）、日志文本（`'[education] answer invitation failed'`）、事件名（`emit('select')`、`@start`）。本次走查中这三类都出现过误改，已发现并还原。
- [x] 改完全仓按旧名 `grep -w` 一遍，代码里不应有残留；记录类文档（`ALIGNMENT_PLAN.md`）里的旧名是历史，不改。
- [x] 校验命名导入都有对应导出，词条 key 都在 `locales/` 里有定义（动态拼接的前缀除外）。
- [x] 脚本读写文件要保持原换行符。`utils/trophyBanner.uts` 是 CRLF，文本模式读写会变成 LF，导致 diff 虚高，已还原。
- [x] 没有编译，也没有设备验证。

### 4. 本次改名对照

| 旧名 | 新名 | 位置 |
|---|---|---|
| `tReplace` / `tFormat` | `translateWithParam` / `translateWithParams` | `i18n/index.uts` 及全部调用处 |
| `activate` / `deactivate` | `resumeClock` / `pauseClock` | `courseSource`、`sourceTypes` |
| `activate` / `deactivate` | `enterPreclass` / `leavePreclass` | `preclassState`、`pages/education/lobby.uvue` |
| `goToday`、`backToday` | `goToToday` | `preclassCalendar`、`EduDateHead`、`EduCourseEmpty` |
| `reset` | `resetToToday` | `preclassCalendar`、`preclassState` |
| `shift` | `shiftPeriod` | `preclassCalendar`、`EduDateHead` |
| `shiftBack` / `shiftForward` | `goToPreviousPeriod` / `goToNextPeriod` | `EduDateHead` |
| `buildCell` | `buildCalendarCell` | `preclassCalendar` |
| `askLogout` | `openLogoutConfirm` | `preclassAccount`、`EduAccountSheet` |
| `toggle`（账号） | `toggleSheet` | `preclassAccount` |
| `toggleAccount` | `toggleAccountSheet` | `EduPreclassTopbar` |
| `reply` / `answer` / `closeIfSame` | `submitInviteReply` / `respondToInvite` / `closeInviteIfSame` | `invitationState` |
| `trackLeave` | `registerPendingLeave` | `leaveGuard`、`roomSource` |
| `rebuild` / `findSilence` | `rebuildChatRows` / `isChatSilenced` | `chatSource` |
| `measure` | `measureTextWidth` | `utils/trophyBanner.uts` |
| `runCamera` / `playTest` / `stopTest` | `startCameraPreview` / `playSpeakerTest` / `stopSpeakerTest` | `precheckState` |
| `runLoad` | `loadCoursePages` | `courseSource` |
| `runPrimary` | `handlePrimaryAction` | `EduFaultSheet` |
| `readCount` | `readTrophyCount` | `trophy.uts` |
| `initialOf` | `getNameInitial` | `EduChatPanel` |
| `teacherToast` | `showTeacherToast` | `classroomNotices` |
| `markTouched` / `trackScroll` | `markScrollTouched` / `updatePinnedOnScroll` | `EduChatPanel`、`EduBarrage` |
| `pressButton` | `emitPress` | `EduIconButton` |
| `countUnreadText` | `countUnreadMessages` | `chatRows`、`EduChatPanel`、`EduBarrage` |
| `copyRoomId` | `copyRoomID` | `EduCourseCard`、`EduInfoSheet` |
| `copyLink` | `copyRoomLink` | `EduCourseDetail`、`preclassCopy` |
| `select`（组件内） | `selectDay` | `EduWeekChips`、`EduMonthGrid` |
| `toggle`（组件内） | `toggleSwitch` / `toggleMenu` | `EduSwitch` / `EduPrecheckSelect` |
| `onStart` / `onTest` / `onPick` | `onEnterClass` / `onTestSpeaker` / `onPickOption` | `EduPrecheckView`、`PrecheckScreen`、`EduPrecheckDevices`、`EduPrecheckMenu`、`EduPrecheckSelect`、`precheckMenu` |
| `bindWatcher` | `subscribeTrophyMessages` | `trophyState` |
| `readSwapped` | `readStageSwapped` | `classroomMeta`、`classroomState` |

## 三、已完成

| 模块 | 组件或文件 |
|---|---|
| 课前页 | `EduPreclassView`（入口）、`PreclassScreen`、`EduDatePanel` 一组日历组件、`EduCourseList`、`EduCourseCard`、`EduCourseEmpty`、`EduCourseSkeleton`、`EduCourseDetail`（含成员页）、`state/preclassCalendar.uts`、`state/preclassState.uts` |
| 课前设备检测 | `EduPrecheckView`（入口）、`PrecheckScreen`、`PrecheckPreview`、`PrecheckDevices`、`PrecheckSelect`、`EduSwitch`、`state/precheckState.uts`。点课程进入课堂后先显示检测页，点「进入课堂」才加入房间 |
| 课堂主视图 | `EducationView`（入口）、`ClassroomScreen`、`EduStage`、`EduTopbar`、`EduVideoSurface`、`EduStageEmpty`、`ParticipantTileEduMobile`、`EduMicLevel` |
| 课后 | `EduConfirmDialog`、`state/eduSession.uts`（退出原因、`exitNoticeKey`）。课堂内被结束、被踢、超时后回到大厅并弹通知 |
| 进房 | `EduEntryLoading` |
| 聊天（竖屏） | `EduChatPanel`、`EduChatComposer` |
| 聊天（横屏） | `EduBarrage`（折叠、未读角标、新消息胶囊、空态提示） |
| 面板与弹窗 | `EduSheet`、`EduInfoSheet`、`EduNetworkSheet`、`EduFaultSheet`、`EduInviteDialog`、`EduLeaveCard`、`EduToast` |
| 动画 | `EduTrophyFx`（弹出并飞向学生格） |
| 旋转 | 教育两个页面 `pageOrientation: auto`，布局随窗口尺寸重算 |
| 状态层 | 直接对接 `tuikit-atomicx-uvue` 的 store：`roomSource`、`courseSource`、`chatSource`，`extrasSource` 已拆除，上层 `classroomState`、`chatState`、`preclassState` 只做面向 UI 的派生。mock 层已移除，`EDU_USE_MOCK` 开关不再存在 |
| 国际化 | `locales/zh-CN.uts`、`locales/en.uts`，约 200 条词条 |
| 入口 | 首页“教育”卡片进入课前页，课前页进入课堂页 |

### 2026-11-25 老师下课后课程列表仍在（按房间结束事件处理）

- 复现场景（用户确认）：老师下课时学生停在课堂页，预约结束时间未到；H5 同流程列表里没有这门课。
- 读到的事实：引擎 `RoomModule::HandleRoomDestroyedNotify` 只在操作人不是自己时才发 `onRoomEnded`（学生满足），事件带完整 `roomInfo`；`RoomState.applyRoomEvent` 收到后会 `removeScheduledRoom`，再 `emit`。`RoomStatus` 只有 None、Scheduled、Running，没有「已结束」，所以不能靠状态值判断下课。H5 的 `ScheduledListMobile` 不订阅事件、不看状态，只按预约结束时间过滤，列表靠 `tuikit-atomicx-vue3` 自己维护，该包本地没有，没读到它的实现。
- 问题点：学生在课堂页时，课前页的 `courseSource` 订阅了 `onRoomEnded`，但只把房间号放进 `removedIds`，而 `removedIds` 在完整拉取时会被清理（原始列表里已没有就删掉）。一旦服务端或旧缓存之后又把这门课带回列表，课程就重新出现，因为没有任何地方永久记住「这门课已经下课」。
- 现做法：`courseSource` 新增 `endedIds`，`onRoomEnded` 与 `onScheduledRoomCancelled` 时记下房间号（事件没带房间号就取 `currentRoom`），`rebuildCourses` 直接过滤，立即重建一次，之后照常重拉；`onAddedToScheduledRoom` 再次收到同一间课才清除。`resolveSource` 的缩水保护保持原样，没有再动。新增日志 `[education] room ended 房间号`。
- 没做的：没有按 `roomStatus` 过滤。该字段没有「已结束」取值，且解析时未知值会落成 None，按它过滤可能误藏正常课程。
- 局限：`endedIds` 只在内存里，退出登录或杀进程后清空，之后是否再出现取决于服务端是否还在列表里返回这门课；老师重新开同一间课也不会再显示，直到收到「被加入预约」事件。尚未编译、未真机验证。

### 2026-11-25 复制邀请几次后课程列表消失

- 现象：从详情页回到课程列表，点几次「复制邀请」，列表被清空。
- 链路：`copyInvite` → `getAttendees` → 首次无缓存时 `loadAttendees` → `RoomState.getScheduledAttendees`。这个调用会让 `mergeScheduleAttendees` 整体重写 `scheduledRoomList`，原生侧也会推 `scheduledRoomList` 的状态变更；`resolveSource` 当初就是为了挡住这类「列表瞬间缩水」才保留旧列表（注释日志 `scheduled list shrank` 即为此）。
- 判断为我上一条改动引入的回归：撤掉保护后，只要此时没有完整拉取在进行，缩水的原始列表就被直接信任，课程全部消失。已还原，复制邀请现在会和之前一样保留旧列表。这是依据代码链路的推断，没有真机复现，也没看到缩水时 `scheduledRoomList` 的真实内容。
- 遗留：「下课后课程还在列表里」那一条因此退回原状，仍未解决，等 `[education] scheduled rooms loaded` 日志里下课课程的状态再判断；不要再靠放宽「列表缩水即移除」来修，那会和这里冲突，应靠 `onRoomEnded` 等事件加 `roomStatus` 过滤。尚未编译。

### 2026-11-25 聊天输入框占位文字偏大

- 竖屏 `EduChatComposer` 与横屏 `EduBarrage` 的输入字号本来就是 12（设计稿 `body.is-class` 下 `--fs-md` 为 12），但 `placeholder-class` 里只写了颜色。uni-app x 的 `input` 占位文字有独立字号，不继承输入框的 `font-size`，没写就按默认大小，所以「发送消息」提示看起来偏大。四个占位类（浅深色各两个）都补上 `font-size: 12px`。输入后的文字原本就是 12，没动。尚未编译，未真机验证。

### 2026-11-25 课堂名过长时顶栏时长与网络图标被挤到右侧

- 原因：`EduTopbar` 竖屏标题上限写死 200，加上返回键、时长、箭头、网络图标、右侧麦克风与摄像头，总宽超出屏宽，flex 收缩时时长和网络图标被挤向右边。设计稿里 `.topbar__left` 是 `flex: 1 1 auto; overflow: hidden`、右侧 `flex: 0 0 auto`，标题先省略，其他不动。
- 修复：标题最大宽度改为「屏宽减去其余固定项」与原上限取小：安全区、内边距 2+8、返回键 32、标题区内边距与间距 6、时长（分隔线与内边距 19 + 文本约 56）、箭头 20、网络图标 28、右侧两颗设备按钮 70、余量 6，下限 60。竖屏上限仍是 200，横屏仍是 `min(42% 屏宽, 280)`（设计稿 `min(42vw, 280px)`）。标题区与网络图标加 `flex-shrink: 0`。这些固定宽度是按组件样式估的，时长文本宽取 `hh:mm:ss` 的估值，未在真机量过。
- 横屏：原来就有 `min(42% 屏宽, 280)` 的上限，所以我没看出「没有做长度限制」具体指什么，现在横屏也按剩余空间再取小，保证不会压到右侧设备按钮。如果横屏仍觉得标题太长，需要告诉我想要的上限。尚未编译。
- 第二次修（上一版无效）：真机上竖屏仍被挤右。判断是 uvue 的 `text` 在 iOS 上不一定遵守 `max-width`，长标题按完整文本宽度参与布局，把后面的时长、箭头、网络图标顶向右边（与课程号被缩成「…」、复制按钮被挤出去是同一类问题）。改为按字符估算标题宽度（中日韩 13、其他 8，字号 12 半粗），估算值达到上限就直接写 `width: 上限`，否则仍用 `max-width`；标题与时长文本 `flex-shrink: 0`，`edu-topbar-left` 加 `overflow: hidden`。估算偏小时（实际比估算宽）会回到 `max-width` 行为，仍可能被顶；估算偏大时短标题后会多留一点空白，没在真机量过。尚未编译。
- 第三次修（按真机截图）：截图里标题已显示为「tom的课堂...」，宽度很短，但时长离它很远，说明被撑开的不是标题文本本身，而是 `text` 的布局宽度仍按完整标题（`maxWidth`、`width`、`text-overflow` 都没约束住）。改为在代码里截断：`EduTopbar` 按字符估算宽度（中日韩 12、其他 7），超出可用宽度时直接截成「前几个字 + …」，`text` 按自然宽度渲染，不再依赖任何样式约束。不拆分代理对。估算偏小会多留空白、偏大会多省略，未量。尚未编译。

### 2026-11-25 老师下课后学生端课程仍在列表里

- 引擎侧能确定的：老师下课销毁房间后，服务端推 `kCmdRoomDestroyRoomNotify`，`RoomListModule::HandleRoomDestroyedNotify` 会先发 `onScheduledRoomCancelled`，再从本地预约列表删除该房间；但这条通知只在列表同步完成（`sync_state_` 为已同步）时才处理，否则打印 `ignore s2c` 丢弃。
- 教育侧改动（已撤销，见下一条）：曾把 `courseSource.resolveSource` 改成「只在拉取进行中才保留旧列表」，想让下课后被原生移除的课程不再被旧列表补回。这个改动有副作用，已还原为只在完整拉取（`authoritative`）后才信任原始列表。`inflight` 声明仍留在 `resolveSource` 之前，无影响。
- 仍可能的原因（未确认）：服务端下课后仍在 `getScheduledRoomList` 里返回该房间，且预约结束时间在未来，`rebuildCourses` 只按结束时间过滤、不看 `roomStatus`，就会一直显示。已在每次完整拉取后打印 `[education] scheduled rooms loaded 房间号:状态`（状态 0 无、1 预约、2 进行中），真机复现时看下课那间的状态：若仍是 1 或 2，说明服务端没移除，要改过滤规则；若列表里已没有它但界面还在，才是事件或缓存问题。尚未编译、未真机验证。

### 2026-11-25 详情页老师名不显示、竖屏聊天字号对齐

- 老师名不显示：`EduCourseDetail.scss` 的 `.detail-value-gap` 写了 `flex: 0`，等于 `flex: 0 1 0%`，flex-basis 为 0，文字宽度为 0，所以老师名和成员人数「N 人」都看不见（与课程号只剩省略号是同一类问题：uvue 里不要给文本写 `flex: 0` 或让它收缩）。改为不带 flex 的 `.detail-inline`，老师名与人数都用它。取名逻辑未动：`roomOwner.userName` 为空时回退成 userID，引擎端会按 IM 资料填昵称，老师没设昵称时仍会显示 userID。成员为空那条之前判断的「人数」这部分，很可能也是这个原因，不是数据问题；成员页本身（`detail-member`）没用这个样式，是否有数据还要看 `[education] attendees loaded` 日志。
- 竖屏聊天字号：设计稿 `body.is-class rk-room-chat[classroom]` 把 `--fs-sm` 压到 10px、`--fs-md` 压到 12px、`--lh-md` 压到 16px，所以实际是：消息正文 12/16（原 13/18），昵称 10（原 11），系统消息 10/14（原 11/16），输入框 12（原 13），空态文案 13/19（原 14/20）。老师标签 11、行高 14 本来就对。
- 横屏弹幕：逐项对过 `ChatOverlay-edu`，正文 12/16、昵称 11（浅色 500、深色 600）、老师标签 10、输入框 12、行高 34，现有 `EduBarrage` 已一致，未改。设计稿与现有实现都没指定字体族，沿用系统默认。尚未编译。

### 2026-11-25 复制不弹提示、详情页复制图标、成员列表为空

- 复制提示：设计稿 `copyText(text, button)` 只有传了 `rk-copy-button` 才走 `button.flash()`（图标变绿对勾），没有按钮（复制邀请）才 `showToast`。`preclassCopy.copyText` 加 `withToast`，只有 `copyInvite` 弹提示，房间号、链接、UserID 都不弹；课堂 `EduInfoSheet` 的复制同样去掉提示，设计稿里只有 `flash()`。
- 详情页复制图标：设计稿 H5 页（`body.is-h5`）的 `rk-copy-button` 是 24px 按钮、16px 图标、`--fg-tertiary` 色。`EduCourseDetail` 原先 26px/14px 且是主文字色，现改为 24/16，用 `copy-tertiary`。
- 复制成功态：设计稿是 `color-mix(success 80%, fg-primary)` 的对勾、`success 12%` 的底、圆角为边长 1/4。新增 `check-success.png`（浅 #2FA54D、深 #5AD078，取自 `check.png` 的形状重着色；`checkSm.svg` 的对勾占 24 视口的 16，与 `check.png` 在 96 中占 64 一致），详情页与课程卡片复制成功时换用，并加 `rgba(52,199,89,0.12)` 底（卡片圆角 4，详情页圆角 6）。设计稿的弹入动画（0.6 到 1 缩放，0.26s）没做。
- 成员为空：引擎端返回的 `list` 键名（`userID`/`userName`/`avatarURL`）与解析一致，没发现解析问题。已确定的缺陷：`courseSource.loadAttendees` 拉完后再回头去 `scheduledRoomList` 里按房间号找成员，找不到（列表刚被整体替换等）就把空数组永久写进缓存、不再重试。改为直接用 `getScheduledAttendees` 的返回值，并打印 `[education] attendees loaded 房间号 数量`。**这只是排除了一条路径，是否就是你看到的原因未确认**：如果日志数量为 0，说明服务端没返回成员（该课程没邀请学生，或 `GetScheduleInviteeList` 没返回），要查老师端预约时是否带了成员；如果数量大于 0 但页面仍空，再查渲染。尚未编译。
- 未处理：`EduAccountSheet` 的 UserID 复制图标（设计稿 `size="xs"`，16/12）和 `EduInfoSheet` 的复制图标尺寸与颜色没有对齐，成功态也还是旧的 `check`。

### 2026-11-25 课程卡片复制图标与 Toast 对齐设计稿

- 设计稿：`uikit_interaction_design/room-next/demos-edu/h5/index.html` 只是 iframe 外壳，真正页面是 `views-edu/h5/index.html`，样式在 `views-edu/web/page.css`、`views-edu/h5/page.css`，组件在 `base/CopyButton`、`base/Toast`。
- 复制图标：设计稿课程卡片用 `rk-copy-button size="xs"`，按钮 16px、图标 12px、颜色 `--fg-tertiary`；SVG 在 16 视口里字形占 12，即 PNG 的 75%。原先图标 16px 且是主文字色，偏大偏深。现在 `EduCourseCard` 图标 12px、按钮 16×16，新增 `copy-tertiary.png`（浅 #8e8d8e、深 #6e6e6e，保留 `copy.png` 的透明度形状仅重着色）。已复制态仍用 `check.png`，尺寸同为 12px。
- Toast：H5 页的 `#toasts` 用的是 `web/page.css` 的 `.toast`，不是 `base/Toast` 的移动端黑色药丸。`EduToast` 改为：面板底色、1px 边框、圆角 10、内边距 8×14、字号 11、正文色、阴影 `0 8px 32px rgba(0,0,0,0.12)`，最大宽度窗口宽减 24，随主题切换；仍居中、2 秒、最多两行。尚未编译。
- 未处理：`EduCourseDetail`、`EduInfoSheet`、`EduAccountSheet` 的复制图标同样用主文字色，设计稿里按钮是移动端默认 24px/16px 图标且为三级文字色，尚未改。
- 课程卡片 `sub` 行此前为了不被裁，字号 13、分隔点边距 6、时间块 72，与设计稿的 14/8/76 有出入，保持不变。

### 2026-11-25 课程卡片课程号后复制图标被裁

- 被挤出去的是课前页 `EduCourseCard` 的「课程号」行，不是课堂内的 `EduInfoSheet`。前三次改动误改了 `EduInfoSheet`，已全部还原。
- 原因：`sub` 行里时长、分隔点、课程号、复制按钮都按内容宽度排，整行比卡片宽约 8pt，复制图标被裁。
- 第一次让课程号文本 `flex-shrink: 1` 加省略号，在 iOS 上文本被缩到 0 宽，只剩「…」，无效，已撤销。不要在这一行依赖文本收缩。
- 现做法：不收缩，直接让这一行变窄。时间块宽 76 改 72，`sub` 行字号 14 改 13，分隔点左右边距 8 改 6，共省约 19pt，留足余量。课程号特别长时复制图标仍可能被裁，未处理。尚未编译。
- 教训：用户说「课堂信息卡片」指课程卡片，先确认具体界面再改。

### 2026-11-25 横屏无课空态等高

- `EduCourseEmpty` 横屏下高度取窗口高减去顶栏（48 + `safeTop`）与上下外边距，撑满右侧列表区，不再因无课缩成 220 高的卡片；横屏插画缩到 160×120、纵向内边距收到 12，避免矮屏溢出。尚未编译。
- iOS 横屏看不到顶部「导航栏」：不是代码丢了。两个教育页都是 `navigationStyle: custom`，顶部那一条是系统状态栏。iPhone 横屏时 iOS 会自动隐藏状态栏，`safeAreaInsets.top` 为 0；Android 横屏状态栏仍在，`safeTop` 非 0。自绘的课前顶栏与课堂顶栏两端都在。

## 三点四、与 H5 对齐的三处修正

| 项 | 做法 |
|---|---|
| 麦克风、摄像头关闭图标 | `EduSlashIcon` 新增必填 `kind`（`mic` 或 `camera`），斜线按 H5 SVG 端点计算长度、粗细、中心与 45° 旋转，颜色用危险红。底图 PNG 未重绘 |
| 老师邀请开启设备弹窗 | 标题 `通知`，正文 `{name}邀请您开启麦克风` 或 `邀请您打开摄像头`，按钮 `开启麦克风` / `打开摄像头` 与 `保持关闭`，点遮罩不关闭。学生拒绝后不再弹 toast，老师侧弹 `您的{device}请求已被拒绝` |
| 奖杯文案与音效 | toast 为 `恭喜{name}获得奖励`、`恭喜你获得奖励`、`发奖杯失败，请重试`；横幅为 `祝贺 {name} 获得奖杯`，名字单独着色。每次收到 `award` 消息从头播放 `static/audio/trophy-award.mp3`，由 `utils/awardChime.uts` 的 `uni.createInnerAudioContext()` 实现 |

以上改动未编译、未真机运行，音效与斜线对齐需在设备上确认。

| 项 | 做法 |
|---|---|
| 发消息顶起输入框 | 新增 `state/keyboardState.uts` 记录键盘高度，输入框的组件 `keyboardheightchange` 与 `uni.onKeyboardHeightChange` 全局监听都写入、`blur` 清零。竖屏页面不上顶、列表不收缩：`EduChatComposer` 与聊天面板平级渲染在整个聊天区容器上，`left`/`width` 取 `layout.chat`、`bottom` 取面板底边距加键盘高度，输入条浮在键盘正上方而不会被面板裁掉；`EduChatPanel` 保留 56px 输入条占位，列表末尾占位在键盘弹起时加高到键盘高度加输入条高度，贴底时跟随滚到最新消息；横屏弹幕条 `EduBarrage` 的 `bottom` 加键盘高度 |
| 弹幕未读角标被遮挡 | 折叠按钮外加 34px 的外层容器，角标挂在外层而不是圆形按钮内部，不再被圆角裁掉 |
| 公告 | H5 的 1v1 不显示公告，已删除 `EduChatNotice` 及 `notice` 数据链路和词条。「老师更新了课堂公告」的聊天系统提示保留 |

| 课中回课前预览不开（课前首页预览已删除，`leaveGuard` 现在由检测页 `precheckState.begin()` 等待） | 退课堂时 `leaveRoom` 没被等待，页面立刻返回，课前页 `startPreview` 与退房并行，退房末尾的 `closeLocalCamera`、`closeLocalMicrophone` 又把刚打开的预览设备关掉。新增 `state/leaveGuard.uts`，`leaveRoom` 登记为进行中，原 `startPreview` 先等它结束再开摄像头和麦克风，期间被 `stopPreview` 或再次 `startPreview` 会作废 |

## 三点五、真实 store 接入

课前页、课堂页都走真实 store，没有 mock 分支。文件都在 `state/` 下（没有 `real/`、`mock/` 子目录）。

| 文件 | 作用 |
|---|---|
| `state/sourceTypes.uts` | `RoomSource`、`ChatSource`、`CourseSource` 三个数据源的契约类型 |
| `state/protocol.uts` | 自定义消息信封 `{businessID, event, data}` 的解析、发送、`latestProtocolEvent`（只认 `SEND_SUCCESS`）。会话 ID 为 `group_<roomID>`（已向用户确认）。四个协议 ID：`edu_class_event`、`silence_all_event`、`mic_mute_all_event`、`edu_trophy_event` |
| `state/memberNotice.uts` | 进出房公告，每个房间只发一次，离房前尽力发出，失败不阻断 |
| `state/roomSource.uts` | 进房离房、席位数据、网络质量、说话音量、开关麦（开麦 `openLocalMicrophone` + `unmuteMicrophone`，关麦只 `muteMicrophone`，不调 `closeLocalMicrophone`）、开关摄像头、退出原因。`enterRoom(roomID, openCamera, openMic)` 进房成功后按课前页快照开设备 |
| `state/chatSource.uts` | 消息映射（文本、撤回、系统公告），全员禁言由时间线推导，公告取最后一条 `notice-update`，发送文本 |
| `state/faultState.uts` `invitationState.uts` `trophyState.uts` `networkState.uts` `classroomNotices.uts` | 原 `extrasSource` 按职责拆开：设备故障分类与弹窗目标、设备邀请、奖杯实时事件、网络详情、房间事件 toast。都是懒创建单例，由第一次使用它的砖触发订阅 |
| `state/deviceControl.uts` `overlayState.uts` `windowMetrics.uts` `classClock.uts` `leaveFlow.uts` | 课堂砖共用：麦克风与摄像头开关（含故障、全员静音判断）、浮层开关、窗口尺寸与布局、房间标题与计时、离房信号 |
| `state/preclassNav.uts` `preclassAccount.uts` `preclassCopy.uts` | 课前页：当前屏与进房信号、账号面板与登出、复制反馈 |
| `state/trophy.uts` | 奖杯：每人 1 秒节流、每人一条发送队列、先写 `metaData` 再发实时消息、等计数落地最长 3 秒 |
| `state/courseSource.uts` | 课前页：预约列表（只取 `edu_` 开头的房间）、成员、登录用户。预览设备开关已移出，归 `precheckState` |
| `state/precheckState.uts` | 课前设备检测：摄像头 `startCameraTest`、麦克风 `openLocalMicrophone`，默认都开；扬声器测试、前后置与听筒切换、上课倒计时；`end()` 停掉检测并返回两个开关值 |

字段差异处理：`userId` 改为 `userID`，`loginUserInfo.userName` 对应 `nickname`，`REVOKED` 对应 web 的 `Recalled`，`onParticipantMessageMuted` 对应 `onUserMessageDisabled`，设备故障映射 `NO_SYSTEM_PERMISSION` 为 denied、`NO_DEVICE_DETECTED` 为 noDevice、`OCCUPIED_ERROR` 为 occupied、其余为 startFailed。

## 三点七、设备默认开启策略（与 H5 对齐）

H5 参考实现在 demo 工程而不是 roomkit 包：`conference/demos/web-vite-education-vue3-next/src/features/Preclass/PreclassMobile/PreclassPreviewMobile.vue` 和 `src/views/home/HomeView.vue`。roomkit 包内部没有任何进房自动开设备的逻辑，房间内按钮全部是用户点击触发。

对齐后的时序：

1. 点课程「进入课堂」后进入 `pages/education/index`，先显示检测页 `EduPrecheckView`，此时还没加入房间。挂载时 `precheckState.begin()`：摄像头走 `startCameraTest`（350ms 延迟 + 占用重试），麦克风走 `openLocalMicrophone`。两个默认都是 on，权限弹窗由这两个调用隐式触发，不额外写权限预热代码。（课前首页的设备预览已在 P1 删除，不再有 `startPreview`。）
2. 用户在检测页可以手动关掉任一项，开关状态只存内存，不做持久化（H5 同样没有 storage 记忆）。
3. 点「进入课堂」：`end()` 停掉预览采集并返回 `PrecheckResult { openCamera, openMic }`，页面直接传给 `enterRoom`；点返回则 `navigateBack`，没有加入过房间。
4. `enterRoom(roomID, openCamera, openMic)`：先 `joinRoom`，进房成功后才按快照 `openLocalCamera()`、`openLocalMicrophone()` + `unmuteMicrophone()`。

与 H5 保持一致的一点：进房开设备前不判断 `isAllMicrophoneDisabled` / `isAllCameraDisabled`，也不判断席位，失败只 `console.error`，不回滚、不提示。H5 就是 `.catch(console.error)`。

### 不能照搬 H5 的 `startMicrophoneTest`（已踩坑）

H5 课前页麦克风用的是 `startMicrophoneTest({interval})`，移动端**不能**照抄。真机报 `Error: Microphone testing is not supported`。

原因在引擎 C++ 层，`atomic_engine/src/engine/basic/trtc/trtc_adapter/v2/cpp/trtc_adapter_wrapper_cpp.cc:2137` 的 `StartMicDeviceTest` 只在桌面端有实现：

```
#if defined(_WIN32) || (defined(__APPLE__) && !TARGET_OS_IPHONE) || \
    (defined(__linux__) && !defined(__ANDROID__) && !defined(__OHOS__))
```

iOS 和 Android 落到基类 `trtc_adapter_v2_wrapper.h:220` 的默认实现，直接 `error_callback(Error::kFailed, "Microphone testing is not supported")`。Swift 的 `DeviceStoreImpl.startMicrophoneTest` 和 Kotlin 的 `DeviceStore.startMicrophoneTest` 都只是转发，API 存在不代表平台支持。`startSpeakerTest`、`GetCurrentDevice`、`SetCurrentDevice`、设备枚举同样是桌面端限定。

移动端取麦克风实时电平的正确路径：直接 `openLocalMicrophone()`。引擎在开麦成功后会调 `EnableAudioVolumeEvaluation(true, kVolumeEvaluationIntervalMs)`（`device_module.cc:365`），`OnUserVoiceVolume` 取 userID 为空串的本地项，经 `PublishMicrophoneLevel` 上报 `microphoneInputLevel` 和兼容字段 `currentMicVolume`。不需要进房。

### `captureVolume` 不是实时电平（已修正的旧 bug）

`captureVolume` 是采集增益设置值（0-100），由 `setCaptureVolume` 写入后回推（`device_module.cc:1302`），和说话音量无关。课前页原先用 `device.captureVolume` 画音量条是错的，显示的是增益常量。

`tuikit-atomicx-uvue/state/common/DeviceState.uts` 本轮新增 `microphoneInputLevel` ref，订阅 `microphoneInputLevel` / `currentMicVolume` 两个 property，`courseSource` 的 `previewMicVolume` 改用它。`EduMicLevel` 的 `SPEECH_PEAK = 40` 按 0-100 量纲，不需要换算。

没对齐的一项：H5 在预览前会 `updateVideoQuality({ quality: VideoQuality.Quality720P })` 让预览取景和房间内一致，uni-app x 侧没调，预览与进房后可能有取景跳变。

### 课堂内关麦必须用 `muteMicrophone`，不能用 `closeLocalMicrophone`（已踩坑）

现象：学生自己关麦后，点图标开不回来；但老师邀请开麦、点同意可以打开。当时房间没有做全员静音。

原因是两个模块对 `microphoneStatus` 的影响不对称：

| 调用 | 引擎行为 | 是否改 `microphoneStatus` |
|---|---|---|
| `DeviceModule.closeLocalMicrophone` | `StopLocalAudio` | 置 0 |
| `RoomModule.muteMicrophone` | `MuteLocalAudio` | 不改 |
| `DeviceModule.openLocalMicrophone` | `StartLocalAudio`（带回调） | 置 1 |
| `RoomModule.unmuteMicrophone` → `OpenLocalDevice` | `StartLocalAudio(nullptr)` + `UnmuteLocalAudio` | 不改（回调传 nullptr） |

旧实现关麦走 `closeLocalMicrophone`，把采集整个停掉。再开麦时 `openLocalMicrophone` 要重新 `StartLocalAudio`，是一次冷启动（重新占用音频设备、重建采集链路），比 H5 的"仅解除静音"重得多，失败面也大；一旦失败 `microphoneStatus` 停在 0，图标不亮，表现为点击无反应。而当时 `syncRoomMicrophone` 把 `unmuteMicrophone` 的错误整个吞掉，只剩一行 `sync room microphone failed`。

邀请路径能开，是因为 `acceptOpenDeviceInvitation` 在引擎内部就直接 `OpenLocalDevice`（`participant_device_handler.cc:255`），原 `extrasSource`（现 `invitationState`）之后又补一次 `openLocalMicrophone`，等于开了两次且其中一次由引擎自己发起；这条路径也从不调 `closeLocalMicrophone`，没有冷启动问题。

改法与 H5 `MicButtonMobile.vue:66-71` 对齐：关麦只 `muteMicrophone`，开麦 `openLocalMicrophone` + `unmuteMicrophone`。摄像头没有这个问题（`closeLocalCamera` / `openLocalCamera` 是同一模块的对称操作），保持原样。`leaveRoom` 里的 `closeLocalMicrophone` 是离房释放设备，语义正确，保留。

同时删掉 `micDesired` / `cameraDesired` 影子状态和 `micGuardTimer` / `cameraGuardTimer` 兜底定时器：影子状态只在 `!micBusy` 时跟随 `microphoneStatus`，而邀请路径改的是 `microphoneStatus`、完全绕过影子状态，一旦错位，下一次点击算出的 `next = !micDesired` 就是反的，表现为"点一下没反应、再点一下才行"。现在方向直接取发布状态，只保留 `micBusy` / `cameraBusy` 防重。

### 麦克风图标要读成员数据，不能读 `DeviceState.microphoneStatus`（已踩坑）

改成 `muteMicrophone` 后的新现象：关麦成功（对方听不到），但图标仍显示开启。

原因是 `MuteLocalAudio` 的通知只流向成员列表，不回到 `DeviceModule`：

```
void ParticipantListHandler::OnLocalAudioMuteStateChanged(bool /* muted */) {
  UpdateParticipantDeviceStatus(im_adapter_->GetUserId());
}
```

`participant_list_handler.cc:1458`。`DeviceModule` 没有订阅这个回调，它的 `microphoneStatus` 只被 `openLocalMicrophone` / `closeLocalMicrophone` 改写。

所以两个字段语义不同，不能混用：

- `DeviceState.microphoneStatus`：麦克风**采集**是否开启。`muteMicrophone` 后仍是 ON。适合做设备故障判断。
- `RoomParticipantState.localParticipant.microphoneStatus`：是否在**发布**音频，即别人能否听到。`muteMicrophone` 后变 OFF。这才是图标和 toggle 方向该读的。

`roomSource` 新增 `microphonePublishing`（取 `participants.localParticipant` 那条），`classroomState.localMicOn` 和 `toggleLocalMicrophone` 的 `wasOn` 都切过去。`microphoneStatus` 保留在契约里给故障判断，当前没有业务消费点。

H5 的 `MicButtonMobile.vue:41` 虽然也读 `microphoneStatus`，但 web adapter 的 mute 实现路径和原生不同，这一处不能照搬。

摄像头不受影响：`closeLocalCamera` / `openLocalCamera` 是 `DeviceModule` 内部的对称操作，`cameraStatus` 会正常翻转，所以 `localCameraOn` 继续读 `DeviceState.cameraStatus`。

另外 `enterRoom` 里原先有 `device.microphoneStatus.value != DeviceStatus.ON` 的前置判断，会在采集已开时跳过 `unmuteMicrophone`，导致进房后不发布音频。H5 的 `openPreviewDevices` 没有这类判断，已一并去掉（摄像头的同类判断也去掉）。

### `RoomModule.muteMicrophone` 引擎不回调，不能 await（已踩坑）

现象：自己关麦后点图标开不回来；之后远端邀请开麦，再点图标关不掉。图标口径修正后仍复现。

原因：`room_module.cc:2622-2625` 的 `muteMicrophone` 分支直接 `device_handler_->MuteMicrophone(); return true;`，`callback` 从头到尾没被调用，`OnCall` 末尾也没有统一兜底，原生桥（`invokeAtomicApi` 的 iOS / Android 实现）也没有超时。所以 `await participants.muteMicrophone()` 永远不 resolve，`toggleLocalMicrophone` 的 `micBusy` 卡在 `true`，之后所有点击都被防重拦掉。

这是我删除 `micGuardTimer`（5 秒兜底）时引入的回归：旧代码能工作只是因为那个定时器在替引擎兜底。

同模块旁证：`LiveSeatState.muteMicrophone` 就是 fire-and-forget（回调为空、返回 `void`）。`unmuteMicrophone` 不受影响，它走 `NOTIFY_CALLBACK_IF_EXIST(callback, kOk...)`（`participant_device_handler.cc:613`）会正常回调。

改法：`tuikit-atomicx-uvue/state/room/RoomParticipantState.uts` 的 `muteMicrophone` 发出调用后直接返回已 resolve 的 Promise，不再等回调；错误码本来也拿不到。结果由 `OnLocalAudioMuteStateChanged` → `localParticipant` 推送回到 UI。以后凡是引擎分支里没有 `NOTIFY_CALLBACK_IF_EXIST` 的接口，封装层都不能用 `invokeVoid` 等回调。

## 三点六、原生视频视图（utssdk，本轮新增）

位置：`tuikit-atomicx-uvue/utssdk`，只新增文件，没有改动已有文件。

| 文件 | 作用 |
|---|---|
| `app-android/kotlin/education/EduParticipantRenderView.kt` | 单路视频渲染。包一层 atomicxcore 的 `RoomParticipantView`，按 `roomID` 订阅 `RoomParticipantStore` 的 `participantList`、`participantWithScreen`、`localParticipant`，按 `userID` 找到成员后 `init(streamType, participant)`，之后用 `updateParticipant` 跟随状态 |
| `app-ios/swift/education/EduParticipantRenderView.swift` | iOS 同构实现，Combine 订阅同样三个字段 |
| `app-android/eduparticipantview.vue`、`app-ios/eduparticipantview.vue` | 标签 `<edu-participant-view>`，props：`roomID`、`userID`、`streamType`（0 摄像头，1 屏幕共享）、`fillMode`（0 铺满，1 完整）、`active`、`cornerRadius` |

设计取舍：

1. 命名规则：教育场景新增的原生类、标签、目录一律带 `Edu` / `edu` 前缀，和标准会议区分开。类名 `EduParticipantRenderView`，标签 `<edu-participant-view>`，目录 `kotlin/education/`、`swift/education/`。标准会议的是 `room-core-view`（整张会议网格）和 `kotlin/room/`、`swift/room/`，不要混用。
2. 不用 `RoomParticipantView` 作类名还有一个技术原因：iOS 同模块的 `RoomViewCell.swift` 无前缀引用 atomicxcore 的 `RoomParticipantView`，同名会把它遮住，破坏会议网格。
3. 老工程（`hbuilderx/uni_modules/tuikit-atomic-x`）用的是 `RoomModule.bindView` 低层调用。新仓库的会议网格直接用 atomicxcore 的 `RoomParticipantView`，这里跟新仓库保持一致，不依赖引擎内部接口。
4. 只有对应流已开启才创建渲染器：摄像头流要 `cameraStatus == ON`，屏幕共享流要 `screenShareStatus == ON`。关掉时释放，由 uvue 显示头像。
5. 本人的流取自 `localParticipant`，优先于列表里的副本。
6. Android 成员数据不读 `RoomParticipantStore` 的 state，改为直接用引擎：监听 `RoomParticipantStore.stateChanged` 通道，`participantList` 或 `reset` 变化时重新查询 `RoomModule.queryParticipantList`，初始化时也查一次。原因（真机日志已证实）：`RoomParticipantStore` 在第一次 `create` 时才订阅通道，教育页面里视图挂载时进房的全量成员通知已经发完，store 的 `queryState` 取不回来，之后只有增量更新（`modifyType=2`），在空列表上做增量永远是空列表，`StateFlow` 值不变，连 `collect` 都不再触发。标准网格不受影响，因为它的 store 在进房前后就被创建。
7. Android 宿主视图自己给渲染器做测量和布局（`layoutRenderer`）。渲染器在数据到达后才 `addView`，此时宿主首轮布局已结束，uni-app x 不保证再次测量子视图。这是推断性修复，还没验证是否必要。
8. 排查日志：Android 过滤 logcat 标签 `EduParticipantView`，每个视图只在状态变化时打一行：`no participant`（引擎里没有该 userID，带当前成员 id 列表）、`stream off`（成员在但摄像头或共享不是 ON）、`bound`（已创建渲染器，带宿主尺寸和 active）、`renderer inactive`（渲染器在但尺寸为 0 或 active 为 false）。UTS 侧的 `[EduDebug]` 诊断日志已全部删除。
9. iOS 的 `EduParticipantRenderView.swift` 已按同样方式改：用插件自己的 `EngineBridge.subscribe` 监听 `RoomParticipantStore.stateChanged`，`participantList` 或 `reset` 变化时 `EngineBridge.query` 查 `RoomModule.queryParticipantList`，用 AtomicXCore 公开的 `RoomParticipant()` 和字段自行构造成员，不再读 `RoomParticipantStore.create(roomID:)` 的 state。iOS 的 store 实现（`RoomParticipantStoreImpl.swift`）和 Android 同构，创建时订阅再 `queryState`，所以按代码判断有同样的创建时机风险，但没有在 iPhone 上复现过，也没有编译。日志用 `NSLog`，前缀 `[EduParticipantView]`。

教育组件侧的接入：

- `EduVideoSurface` 只渲染 `<edu-participant-view>`，`roomID` 和 `userID` 都不为空才创建，占位色块和假幻灯片已删除。`roomID` 是必传 prop。
- `roomID` 由 `EduStage` 传给舞台视频和两个 `ParticipantTileEduMobile`，再传给 `EduVideoSurface`。
- 舞台和视频格传 `cornerRadius = 8`，因为 `overflow: hidden` 不一定能裁掉原生视图。

没做：单击回调和屏幕共享缩放手势。缩放由 atomicxcore 自带的视图处理，单击在学生端没有用到。

## 四、验证状态

以下验证都发生在旧试验目录。代码迁入新仓库后，还没有在新仓库里重新编译或运行过。

| 项 | 状态 |
|---|---|
| Android 编译（旧目录，`cli launch app-android --compile true`） | 通过 |
| 新仓库命令行编译 | 被 `tuikit-live-next` 的 `@keyframes` 选择器错误挡住，教育模块没有报错，但无法据此确认通过。需要在 HBuilderX 里运行一次 |
| 真实 store 接入（`state/` 下各 Source） | 只通过了 lint，没有编译，没有联调 |
| 课前设备检测页（`camera-test-view` + `startCameraTest`、扬声器测试、前后置切换） | 没有编译，没有运行。间距按浏览器实测设计稿对过，真机截图未比对 |
| 对齐交互稿 P1 到 P20 | 全部只做了源码修改和 lint，没有在 HBuilderX 编译，没有真机运行。Kotlin 层的类型与模板调用限制只有编译才能暴露，已出现过两次（`String?` 传参、模板直接调用 import 函数） |
| 课堂内开关麦（关麦改 `muteMicrophone`、图标改读发布状态、删影子状态） | 关麦后图标不翻转的问题是真机验证发现的，已定位并修正为读 `localParticipant.microphoneStatus`。修正后只过了 lint，没有再上真机复验 |
| 设备默认开启策略（课前页默认开麦开摄像头、进房按快照开流） | 旧实现用 `startMicrophoneTest`，真机报 `Microphone testing is not supported`（用户反馈，已定位到引擎桌面端限定）。改为 `openLocalMicrophone` 后只过了 lint，没有重新在真机验证权限弹窗和音量条 |
| 原生视图（`EduParticipantRenderView` Kotlin 和 Swift） | 没有编译。只做了括号配平和同名冲突检查，用到的 atomicxcore API 都在仓库里找到了现成用法。`tuikit-atomicx-uvue` 含三方依赖，需要自定义基座才能跑 |
| Android 模拟器运行 | 旧目录里，课前页和课堂页前一版跑过。聊天与细小组件这一版未运行 |
| iOS 真机 | 未运行 |
| 重力感应旋转 | 只有编译，未实测 |
| 聊天贴底、新消息胶囊 | 只有编译，未实测 |

## 五、已知缺口

1. 真实 store 已接入，没有 mock 回退。未联调，需要测试账号和有老师端的房间。
2. 课堂视频区域（舞台、老师格、学生格、屏幕共享）已全部换成 `<edu-participant-view>`，没有占位。原生视图没编译、没联调。
3. 键盘避让已做（`keyboardState` 记录高度，竖屏输入条悬浮在键盘上方、页面不上顶，横屏弹幕条上移），未真机验证。
4. 奖杯特效已改为原地 1.5 秒并有提示音；H5 的星星、方块、彩带碎片、径向暗角和丝带弧形文字没做。
5. 设备故障按 `DeviceState` 的采集错误分类映射，没有真机验证。
6. 公告卡只读，老师编辑入口不做（学生端）。
7. `pages/login` 登录后进首页，教育入口从首页进，登录态由 `LoginState` 提供，已接入真实课前页。
8. `package.json` 已声明依赖 `tuikit-atomicx-uvue`。
9. 被移出课堂的原因目前不能区分。`RoomState` 收到 `onKickedFromRoom` 只清空 `currentRoom`，不经 `eventBus` 抛出。`roomSource` 的做法是订阅 `RoomParticipantEvent.onKickedFromRoom`（若上层会发）取 `reason`，否则 `currentRoom` 变空后 300ms 兜底为统一的“已被移出”。是否让 `RoomState` 转发该事件，待用户调试后决定。
10. 课堂内 `swap` 写入（老师端）不做，学生端只读 `edu.swap`。`sendTrophy` 已实现但学生端没有入口，留给老师端。
11. 奖杯动画目标固定为学生格，`trophyTargetID` 已就绪，1v6 时再用。
12. 设备预览现在在检测页 `PrecheckPreview`（课前首页预览已删），用 `<camera-test-view>`。原生 `DeviceStore` 有 `startCameraTest(cameraView, completion)` 和 `stopCameraTest()`，`tuikit-atomicx-uvue` 的 `DeviceState` 原先没实现，已补上 `startCameraTest` 和 `stopCameraTest`（参数 `{view: viewID}`，桥接层把 viewID 换成原生视图指针），`courseSource` 直接用它们。时序沿用旧工程 `CoGuestRequestPanel`：页面显示后延迟 350ms 启动，返回 -1（被占用）时每 100ms 重试，最多 10 次。检测页挂载时启动，卸载或点「进入课堂」时停止。摄像头开关：预览中则停止，否则重新启动。没编译、没联调。新仓库 `tuikit-live-next` 的预览只调 `openLocalCamera`，不调 `startCameraTest`，真机上若教育预览没画面，先对照这条路径。
13. 原生视图依赖 `RoomParticipantStore` 里已有成员列表。教育侧 `roomSource` 在进房和成员进出后会调 `getParticipantList` 拉取，联调时要确认原生 store 能拿到老师。
14. 检测页设备启动失败只 `console.error`，没有故障分类与权限引导弹窗。房间内的 `EduFaultSheet` 走的是 `faultState` 的 `DeviceError`，不覆盖检测页。权限被永久拒绝时当前没有任何可见提示。
15. 课前列表的「学生 N 人」取 `getScheduledAttendees` 第一页的个数，未确认是否含老师，设计稿的人数不含老师。
16. 预约课程的实时刷新依赖原生事件送达 JS，未确认；真机上看控制台有没有 `[education] scheduled room event`。

## 六、uvue 踩坑记录

| 现象 | 处理 |
|---|---|
| 模板里不能直接调用 import 进来的函数，报“找不到名称 invoke” | 在 `<script>` 里先算成 `computed` 或数据再绑定 |
| 模板里 `$event` 是 `Any`，传给 `String` 参数报类型不匹配 | 写显式处理函数，参数标类型 |
| `max-width` 不支持百分比 | 改成固定 px |
| 不支持后代选择器、grid、`aspect-ratio` | 单类选择器加 flex，宽度算高度 |
| `tone()` mixin 生成 `.name-light` 和 `.name-dark`，主题靠 class 绑定 | 组件里统一用 `:class="'xxx-' + theme"` |
| 命令行单条命令超过 8000 字节会被拒绝 | 大文件用逐文件写入 |
| shell 里 `=====` 会被当命令 | echo 分隔线要加引号 |
| `String.charCodeAt` 返回 `Number?`，传给 `Number` 参数 Kotlin 编译失败 | 写成 `text.charCodeAt(i) ?? 0` |
| 类型或返回对象里重复声明成员报 `Conflicting declarations` | `DeviceState.uts` 的 `startCameraTest` / `stopCameraTest` 已去重 |
| 全透明 view 在 Android 上可能收不到点击 | 横屏 `EduSheet` 的 `sheet-mask-clear` 改用 `rgba(0,0,0,0.012)`，肉眼不可见 |
| 横屏信息卡打开后，点顶部栏左侧一条（与信息卡同宽）收不起，且遮罩、顶部栏都没有任何点击事件 | 根因是 `.sheet-card` 的 `box-shadow: 0 12px 40px` 向上扩出约 28px，盖进 40px 高的顶部栏，华为真机上阴影区域吞掉点击。已去掉横屏卡片阴影；遮罩 `touchstart` 立即关闭保留（`click` 在这台设备上没触发过）。如需恢复阴影，上扩量要小于顶部栏与卡片的间距（8px） |

### 本轮改动（未真机验证）

- 课前列表下拉刷新转圈停不下来：转圈由 `EduCourseList` 的 `refreshing` 控制，在 `state.reload()` 结束时置回 false，所以只有 `reload` 永不结束才会卡死。`courseSource.loadCourses` 有两处会导致这一点：1) 原生 `getScheduledRoomList` 不回调（断网、引擎未就绪）时没有超时，`reload` 永不结束，且 `refreshList` 开头的防重判断会让后续下拉全被忽略；2) `loadCoursePages` 里 `await` 之外的 `rebuildCourses`、`refreshCachedAttendees` 抛错时，`.then` 里的 `inflight = null` 不执行，之后每次刷新都复用同一个失败的 Promise。修复：`loadCourses` 把 `loadCoursePages` 包进带 10 秒超时（`COURSE_LOAD_TIMEOUT_MS`）的 Promise，超时或失败都视为结束并释放 `inflight`，日志 `[education] load scheduled rooms timed out` 可用来确认是不是超时。这是按代码推断的原因，没有在设备上复现；如果仍转圈，且日志里既没有 timed out 也没有 load courses failed，说明 `reload` 已正常结束，问题在 `scroll-view` 自身的 `refresher-triggered` 在鸿蒙上没有收起，需要另行处理。

- 走查遗留重复实现收拢：`padTwoDigits`、`getRoomID` / `getSelfID`、`readTrophyCount` 各合并为一份，新增 `state/identity.uts`；`foldOrSend` 拆出 `collapseBarrage`。校验了相对路径、命名导入与导出、未使用导入，均无问题。没有编译。

- 注释与方法名走查：模块内本来就没有注释，无需删除；走查 261 个函数名，改了约 50 个不是动词或不能说明职责的名字，对照表和走查清单见「二点六」。改名中误改过词条 key、日志文本，并把一个 CRLF 文件改成了 LF，都已发现并还原。没有编译。

- 补漏：上一条的路径改写脚本只匹配 `from '...'` 与 `@import`，漏了没有 `from` 的副作用 import，`ClassroomScreen.uvue`、`PreclassScreen.uvue` 里的 `import '../../../locales/index.uts'` 没跟着少一级，编译报 `Could not resolve`，已改为 `../../locales/index.uts`。校验脚本同步扩到 `import '...'`、`require(...)`、`import(...)` 三种写法，全仓再检查均可解析（仅 `pages/index/index.uvue` 的 `./home-config` 无扩展名，与本次无关）。

- 去掉外层目录：`classroom/`、`preclass/`、`precheck/` 各自只剩一个 `XxxScreen/`，外层没有存在意义，改为 `components/ClassroomScreen`、`components/PreclassScreen`、`components/PrecheckScreen`，目录名即组件名。`components/` 现在只有这三个屏幕目录加 `entry/`、`shared/`。`git mv` 后用同一脚本改写 78 个文件的相对引用，并重新校验路径与模板标签，均通过（仅 `pages/index/index.uvue` 的 `./home-config` 无扩展名，与本次无关）；`entry/` 三个入口的 import 随之改为 `../../ClassroomScreen/...` 等。未编译。`FILE_MAP.md` 小节标题、命名约定、分层表同步。

- 屏幕骨架包住区域（按确认）：`classroom/`、`preclass/`、`precheck/` 下原本 `XxxScreen/` 与区域目录、组成件平级，现全部放进 `XxxScreen/` 里面：
  - `classroom/ClassroomScreen/{Topbar,Stage,ChatDock,overlays}`；
  - `preclass/PreclassScreen/{Topbar,Calendar,CourseList,CourseDetail,Account}`；
  - `precheck/PrecheckScreen/{EduPrecheckPreview,EduPrecheckDevices,EduPrecheckSelect,EduPrecheckMenu,EduSwitch}`。
  - `EduToast` 原在 `classroom/overlays/`，但课前页 `PreclassScreen` 也在用，造成课前域引用课堂域内部，改放 `shared/EduToast`。
  - 全部 `git mv`，用脚本按“旧位置解析、新位置重算相对路径”改写 74 个文件的 import 与 `@import`；再校验 `components/` 与 `pages/` 下所有相对引用可解析、模板里的组件标签都有对应 import（仅 `pages/index/index.uvue` 的 `./home-config` 无扩展名，与本次无关）。`entry/` 下三个入口引用 `XxxScreen` 的路径不变。未编译。
  - `FILE_MAP.md` 的路径、命名约定、分层表同步修改。

- 其他屏幕域按“根下只放骨架与区域目录”再查一遍，改了两处：
  - `classroom/overlays/Popups/` 去掉这一层，`EduFaultSheet`、`EduInfoSheet`、`EduLeaveCard`、`EduNetworkSheet` 提到 `overlays/` 下，与 `EduSheet`、`EduToast` 等平级（`overlays/` 是纯组件区域，`Popups/` 这层分组没有区分度）。`ClassroomScreen` 的四处 import 改为 `../overlays/<组件>/...`。
  - `preclass/` 根下的 `EduPreclassTopbar`、`EduCourseDetail` 分别放进新的 `Topbar/`、`CourseDetail/` 区域目录，与 `Account/`、`Calendar/`、`CourseList/` 平级；`PreclassScreen` 的 import 同步。
  - `entry/`、`precheck/`、`shared/` 都是纯平铺，不动。
  - 全部 `git mv`；用脚本按“旧位置解析目标、新位置重算相对路径”统一改写了 14 个文件的 import 与 `@import`，随后重新校验 `components/` 与 `pages/` 下所有相对引用均可解析（仅 `pages/index/index.uvue` 的 `./home-config` 不带扩展名，与本次无关）。未编译。

- `classroom/` 根下收拢：`EduMicLevel`、`EduSlashIcon` 原先与 `Topbar/`、`Stage/` 等区域分组目录平级，现用 `git mv` 移入 `classroom/Topbar/`（使用方是 `EduMicButton`、`EduCameraButton` 与 `Stage/EduParticipantTile`）。`classroom/` 根下现在只剩 `ClassroomScreen` 与四个区域目录。组件内 `@import` 与 `utils`、`state` 的相对路径各加一级；`EduMicButton`、`EduCameraButton` 改为同级引用 `../EduMicLevel`、`../EduSlashIcon`，`EduParticipantTile` 改为 `../../Topbar/EduMicLevel/...`。脚本检查 `components/` 下所有相对 import 与 `@import` 均能解析，未编译。`FILE_MAP.md` 命名约定新增「屏幕域根下只放骨架与区域目录」一条。`overlays/Popups/` 与 `preclass/` 根下的同类混合暂不动。

- 修复编译报错并收拢进房加载页：
  - `EduSheet` 上移一层后，`<script>` 里三处 `../../../../../` 的 import（`iconSrc`、`eduSettings`、`windowMetrics`）没有同步改成四级，编译报 `Could not resolve ../../../../../utils/iconSrc.uts`，已改为 `../../../../`。上一轮只改了 `.scss`，漏了 `.uvue`。其他被移动的组件深度没变（`EduMicLevel`、`EduSlashIcon`、`EduSwitch`、`EduParticipantTile`、`EduPrecheck*` 都在 `components/<域>/<组件>/` 下），已逐个核对 import 层级。
  - `EduEntryLoading` 从 `entry/` 移到 `shared/`（`git mv`），`entry/` 只剩三个对外入口。`pages/education/index.uvue` 的 import 路径同步改为 `components/shared/EduEntryLoading/...`；目录深度不变，组件内相对路径无需改。`FILE_MAP.md` 对应条目移到 `shared/` 小节。
  - 未编译。

- 目录与命名走查续（按确认执行第 2、3 条）：
  - `precheck/` 下四个组成件补 `Edu` 前缀：`PrecheckDevices` → `EduPrecheckDevices`、`PrecheckPreview` → `EduPrecheckPreview`、`PrecheckSelect` → `EduPrecheckSelect`、`PrecheckMenu` → `EduPrecheckMenu`。目录、`.uvue`、`.scss` 一并改名，`PrecheckScreen` 作为屏幕骨架保持原名。`PrecheckScreen` 里的标签与 import、`EduPrecheckDevices` 里对 `EduPrecheckSelect` 的 import 都已更新。`state/precheckMenu.uts` 里的类型名 `PrecheckMenu` 与 `usePrecheckMenu` 属于状态层，不改名。
  - `classroom/overlays/Popups/EduSheet` 上移到 `classroom/overlays/EduSheet`，作为四个 sheet 的公共底座；`EduInfoSheet` 与 `EduNetworkSheet` 的 import 改成 `../../EduSheet/EduSheet.uvue`，`EduSheet.scss` 的令牌相对路径由五级上跳改为四级。
  - 两处都是 `git mv` 加相对路径修正，样式类名不变，未编译。

- 目录与命名走查：按 `FILE_MAP` 里记录的批次决定（组件名只在重写批次改名、`shared/` 只留真正跨屏的组件、新增原生件一律 `Edu`/`edu` 前缀）核对了一遍，改了三处不成立的地方。
  - `EduMicLevel`、`EduSlashIcon` 只在 `classroom/` 内部使用（`EduMicButton`、`EduCameraButton`、`EduParticipantTile`），不算跨屏，从 `shared/` 移到 `components/classroom/` 根下；`EduSlashIcon` 的引用改为 `../EduSlashIcon/EduSlashIcon.uvue`。
  - `EduSwitch` 只有 `PrecheckDevices` 用，从 `shared/` 移到 `components/precheck/EduSwitch/`。
  - `shared/` 现在只剩真正跨屏的 `EduAvatar`（课前、课中、检测三处都在用）与 `EduConfirmDialog`（课堂邀请弹窗、课前退出登录共用）。
  - `ParticipantTileEduMobile` 前缀位置不对（`Edu` 在词尾），改名为 `EduParticipantTile`，目录、`.uvue`、`.scss` 同步改，`EduStage` 的两处标签和 import 一并更新。
  - 以上都是 `git mv` 加相对路径修正，`@import` 的 `theme/tokens.scss` 相对层级没变（移动前后目录深度一致），不需要改。`participant-tile` 的样式类名保持不变。
  - `FILE_MAP.md` 同步：新增「命名约定」一节（组件目录=组件名、`Edu` 前缀、`XxxScreen`/`XxxView`/`Precheck*` 的分工、`shared/` 的判定标准），补上漏记的 `EduAvatar`，移除已移走的三个组件，`courseLink.uts` 与 `statusBar.uts` 的职责按现在的实现重写，章节序号顺延。
  - 未编译。移动的是文件和相对引用，没有改逻辑；`pages/education` 侧没有引用这几个组件，不受影响。

- 安卓左滑未禁用：安卓的侧滑返回是系统返回手势，最终表现为一次 back 事件（`onBackPress` 的 `from` 为 `backbutton`），之前只在 `APP-HARMONY` 分支返回 true，安卓返回 false 所以放行。两个教育页面的 `onBackPress` 拦截分支改为 `#ifdef APP-ANDROID || APP-HARMONY`。iOS 仍用 `pages.json` 的 `disableSwipeBack`（文档标注 iOS 支持该配置；`onBackPress` 在 iOS 不响应侧滑）。

- 状态栏最终方案（用户确认）：鸿蒙完全不隐藏状态栏，横屏也保留。理由：鸿蒙上要让状态栏恢复必须切 `setWindowLayoutFullScreen`，而那样会额外产生底部预留区和底色，反复调色也消不掉。因此：
  - `utils/statusBar.uts`：`isStatusBarHiddenInLandscape()` 只在 `APP-ANDROID` 返回 true，鸿蒙返回 false，`shouldHideStatusBar` 在鸿蒙恒为 false。
  - 删除 `tuikit-atomicx-uvue` 里的 `SystemBarController` 类和 `@ohos.window` 导入，两个页面的 `applyStatusBarByOrientation` 只保留 `syncStatusBarByOrientation`（鸿蒙分支是空实现），不再碰任何窗口 API。
  - 效果：鸿蒙上状态栏一直显示、始终沉浸布局，`resolveSafeTop` 在横竖屏都使用真实的 `safeAreaInsets.top`，不会再把状态栏位置压成 0。Android 保持横屏隐藏。侧滑返回仍由 `onBackPress` 拦截。

- 竖屏状态栏必须切布局全屏才出现，但切了之后底部多出一条带底色的空白：确认这条空白的颜色来自窗口底色而不是系统栏（上一版把三个系统栏颜色都设成透明，底部仍然有底色）。`SystemBarController.setStatusBarVisible(visible, dark)` 恢复 `setWindowLayoutFullScreen(!visible)`，并在之后调用 `win.setWindowBackgroundColor(dark ? '#0A0A0A' : '#F5F4F5')` 把窗口底色设成页底色，系统栏颜色保持透明。这样顶部状态栏那一带和底部预留区都透出页底色，视觉上连成一片。

- 竖屏底部多出状态栏底色与空白：上一版在显示状态栏时切了 `setWindowLayoutFullScreen(false)`，退出沉浸布局后系统同时为底部导航区留了位置，即使底部系统栏没显示也占一条带底色的空白。改为始终不切布局全屏（保持沉浸）：`SystemBarController.setStatusBarVisible(visible, dark)` 只做两件事——`setWindowSystemBarProperties({ statusBarColor: 透明, statusBarContentColor, navigationBarColor: 透明 })` 加 `setWindowSystemBarEnable(['status'] | [])`。状态栏浮在页面之上、背景透明，页面底色直接透出来，不再有独立色条，也不会挤压底部。页面顶部避让继续由 `resolveSafeTop`（竖屏用 `safeAreaInsets.top`，横屏隐藏时为 0）负责。

- 状态栏颜色：上一版为让状态栏恢复，把窗口切出沉浸布局，状态栏露出系统默认底色，变成一条突兀的色条。`SystemBarController.setStatusBarVisible(visible, dark)` 增加第二个参数：显示时同时 `setWindowSystemBarProperties({ statusBarColor })`，浅色主题 `#F5F4F5`、深色 `#0A0A0A`（对应页底色令牌 `$light-bg-page` / `$dark-bg-page`），`statusBarContentColor` 深色白、浅色黑；隐藏时底色透明。两个页面调用处传入 `settings.isDarkTheme.value`。

- 横屏转竖屏状态栏仍不恢复（第二次）：单靠 `setWindowSystemBarEnable(['status'])` 无效，判断鸿蒙上 `hideStatusBar` 是通过窗口全屏布局实现的，只切系统栏的显隐不足以退出沉浸。`SystemBarController.setStatusBarVisible` 改为先 `win.setWindowLayoutFullScreen(!visible)`，成功后再 `setWindowSystemBarEnable(['status'] | [])`。若这次仍不恢复，剩余方案是鸿蒙一律不隐藏状态栏（横屏也保留），保证没有卡死隐藏的路径。

- 横屏转竖屏状态栏仍不恢复：`setPageStyle({ hideStatusBar })` 在鸿蒙上把页面样式记成 `hideStatusBar: true`，旋转后框架会重新应用这份样式，把我们原生恢复的结果又压回去，所以两个写入方在互相覆盖。改为鸿蒙只用原生一个通道：`syncStatusBarByOrientation` 里的 `setPageStyle` 用 `#ifndef APP-HARMONY` 包住，鸿蒙的显隐完全由页面里的 `new SystemBarController().setStatusBarVisible(...)` 决定。

- `setStatusBarVisible` 在页面 `.uvue` 里 import 仍是 `undefined`：说明该插件对外可见的导出只有类（`CameraTestView` 这类能正常用），新增的导出函数拿不到。改为在 `tuikit-atomicx-uvue/utssdk/app-harmony/index.uts` 定义 `export class SystemBarController`，实例方法 `setStatusBarVisible(visible)` 内部走 `window.getLastWindow` + `setWindowSystemBarEnable`；`pages/education/index.uvue` 和 `lobby.uvue` 改为 `new SystemBarController().setStatusBarVisible(...)`。状态栏的其余逻辑不变（`statusBar.uts` 只保留纯函数，`shouldHideStatusBar` 决定横屏是否隐藏）。

- 跨模块调用在 `.uts` 里拿不到函数：`statusBar.uts` 里 `import { setStatusBarVisible } from '@/uni_modules/tuikit-atomicx-uvue'` 运行时报 `undefined is not callable`，补 `interface.uts` 声明也没用。同样写法在 `App.uvue` 里是正常的，所以判断是「uni_modules 内的普通 `.uts` 文件跨模块 import UTS 插件函数」不生效。改为在页面里调用：`utils/statusBar.uts` 只保留纯函数并新增 `shouldHideStatusBar(landscape)`，删掉 `syncStatusBarByWindow`；`pages/education/index.uvue` 与 `pages/education/lobby.uvue` 各自新增 `applyStatusBarByOrientation` / `applyStatusBarByWindow`，在 `onReady`、`onShow`、`onResize` 里调用，鸿蒙分支 try/catch 调 `setStatusBarVisible`。
- 禁用侧滑退出：`pages.json` 的 `disableSwipeBack` 在鸿蒙上不生效，改用页面 `onBackPress`：`from == 'navigateBack'` 返回 false（自己调的 `uni.navigateBack()` 不受影响），其余在鸿蒙返回 true，拦截系统返回键与返回手势。两个教育页面都加了。
- 待观察：若鸿蒙上 `uni.navigateBack()` 的 `from` 不是 `navigateBack`，返回按钮会被一起拦掉。

- `setStatusBarVisible` 运行时报 `undefined is not callable`：跨模块调用拿不到这个函数。这个插件的新能力除在三端 `index.uts` 实现外，还必须在 `utssdk/interface.uts` 声明签名（`requestLivePermissions` 就是这种写法），上次漏了。已在 `interface.uts` 的「Harmony 独有」追加 `export type SetStatusBarVisible = (visible: boolean) => void`。另外 `syncStatusBarByOrientation` 改成先走 `setPageStyle`（所有平台），鸿蒙再 try/catch 调 `setStatusBarVisible`，避免像上次那样抛错打断页面 `onReady`。

- 鸿蒙横屏转竖屏后状态栏不恢复 + 禁用侧滑返回：
  - 原因判断：`setPageStyle({ hideStatusBar })` 在鸿蒙上能把状态栏隐藏，但传 `false` 时不会恢复（`unipage.md` 的动态 pageStyle 表格里 `hideStatusBar` 只标了 HarmonyOS(Vapor) 5.0），所以横屏隐藏后转回竖屏仍然是隐藏的。
  - `tuikit-atomicx-uvue/utssdk/app-harmony/index.uts` 新增 `setStatusBarVisible(visible)`，走系统窗口 API：`window.getLastWindow(ctx)` 后 `setWindowSystemBarEnable(['status'])` / `setWindowSystemBarEnable([])`，两个方向都确定性生效。
  - `utils/statusBar.uts`：`APP-HARMONY` 分支改为调用 `setStatusBarVisible(!hidden)`，其他平台仍走 `setPageStyle`；`isStatusBarHiddenInLandscape()` 现在对 Android 和 Harmony 都返回 true（鸿蒙能恢复，所以允许横屏隐藏）。
  - 侧滑返回：`pages.json` 给 `pages/education/lobby` 和 `pages/education/index` 加 `"disableSwipeBack": true`。
  - 未验证：`@ohos.window` 的导入与 `setWindowSystemBarEnable` 是否一次编译通过；另外若鸿蒙上 `onResize` 在旋转时没有触发，这套逻辑不会执行，需要改用窗口 `windowSizeChange` 监听。

- 进房 loading 鸿蒙改走原生 ArkUI（第九次，等价于下沉原生）：uvue 层已试过 `v-if` 动态插入、常驻挂载 + class 切显隐、`absolute`、`fixed`、JS 量窗口尺寸、`flex: 1`、`width/height: 100%`，均无效；课堂内自绘覆盖层（`EduToast` 等）在第二次进房正常，所以不是渲染通路整体失效，而是这个“页面无内容时的全屏层”本身。改为原生视图，复用 `CameraTestView` 的桥接机制：
  - 新增 `tuikit-atomicx-uvue/utssdk/app-harmony/arkts/education/EduLoadingRender.ets`：`@Observed` holder（`visible` / `text` / `dark`）+ `@Component` renderer，ArkUI `Stack` 铺满，`Column` 卡片内 `LoadingProgress` + `Text`，未显示时 `Stack` 内为空、背景透明。
  - 新增 `tuikit-atomicx-uvue/utssdk/app-harmony/eduloadingview.vue`：`name: "edu-loading-view"`，`native-view` + `@init`，`visible` / `text` / `dark` 三个 prop 透传，`unmounted` 时销毁。
  - `tuikit-atomicx-uvue/utssdk/app-harmony/index.uts`：新增 `EduLoadingView` 桥接类，与 `CameraTestView` 同构。
  - `EduEntryLoading.uvue` 按平台分支：`APP-HARMONY` 渲染 `<edu-loading-view>`，其他平台保持原 uvue 卡片；`EduEntryLoading.scss` 新增 `.entry-native`（宽高 100%，不用定位）。
  - 之前几轮加的排查 `console.log` 已全部删除；官方 `uni.showLoading` 与 `openDialogPage` 方案均已撤销，客户不需要注册页面。
  - 未验证：新原生组件是否能编译通过、是否在鸿蒙上正常绘制，都需在 HBuilderX 编译后真机确认。

- 进房 loading 二次进房不显示（第八次，改结构）：已确认课堂内的自绘覆盖层（`EduToast`、`EduNetworkSheet`、`EduInfoSheet`）在第二次进房正常，只有进房 loading 不行，所以不是渲染通路问题，也不是状态问题（日志已证 `confirm` 触发、`show 352x759` 尺寸正常），而是这一类“页面还没有任何内容时的全屏定位覆盖层”在鸿蒙上不可靠。改用最普通的 flex 布局，不再用 `position` / JS 量尺寸：`EduEntryLoading` 去掉 `visible` prop 和 `layerStyle`（不再读 `readWindowBox()`），根节点改为 `flex: 1` 居中；`pages/education/index.uvue` 用 `v-if="entering && !ready"` 把它作为页面唯一子节点渲染（此时检测页已卸载、课堂页未挂载）。这是“阶段切换”而不是“覆盖层”，不依赖定位。`pages.json` 的 `pages/education/index` 仍保留 `disableScroll: true`，保证根节点铺满视口。前两版的官方 `showLoading` 与 `openDialogPage` 方案已全部撤销。

- 进房 loading 鸿蒙不渲染（第七次，回归最小改动）：已撤销前两版的官方 `uni.showLoading` 和 `openDialogPage` 方案（dialogPage 需要客户在 `pages.json` 注册新页面，不可接受），`EduEntryLoading` 恢复为纯 uvue 自绘、页面内 `:visible="entering"`，同时删掉全部 `[EduEntry]` / `[EduEntryLoading]` 排查日志。当前唯一剩下的、有文档依据的原因：鸿蒙蒸汽模式下页面默认可滚动，框架会给页面套一层 `scroll-view`（`page.md` 可滚动性一节、`release-note` 中「App平台 蒸汽模式 调整 页面默认可滚动，除非配置 disableScroll:true」）。全屏遮罩作为这层 `scroll-view` 的子节点时可能拿不到盒子。为此 `pages.json` 的 `pages/education/index` 增加 `"disableScroll": true`。此前的证据：日志显示 `show 352x759` 与 `hide` 间隔约 0.7 秒、逻辑正常但画不出来，说明问题在页面布局容器，不在事件链。该假设未验证；若无效，uvue 层不再继续尝试。

- 进房 loading 鸿蒙改用官方 `uni.showLoading`（第六次）：真机日志显示 `[EduEntryLoading] show 352x759` 到 `hide` 约 0.7 秒、逻辑链路正常，但自绘遮罩层在鸿蒙上始终不渲染（改常驻挂载、改 fixed、改内联尺寸都无效）。官方文档：`showLoading` 在 HarmonyOS 4.61 起支持，5.0 起用 dialogPage 里的 loading 组件实现，悬浮在页面之上，是模态的。`pages/education/index.uvue` 里用 `// #ifdef APP-HARMONY` 把 `useOfficialLoading` 置为 true：`entering` 变 true 时调用 `uni.showLoading({ title, mask: true })`，变 false 或页面卸载时 `uni.hideLoading()`；此时自绘的 `EduEntryLoading` 传 `visible=false`。Android 与 iOS 仍用自绘 `EduEntryLoading`。注意官方文档写明：showLoading 绑定当前页面栈顶，之后若再打开新页面会被覆盖；本流程不再跳转新页面，不受影响。`[EduEntry]`、`[EduEntryLoading]` 日志仍保留，确认官方 loading 出现后统一删除。

- 进房 loading「confirm 日志有但不渲染」（第五次修）：真机日志确认事件链路已走到 `[EduEntry] confirm`，问题在渲染层。参考 `tuikit-live-next` 的 `EndConfirmPanel` / `Drawer`（鸿蒙上能正常显示）：它们的遮罩常驻挂载，用 class 切显隐，关闭态在鸿蒙上收成 0 尺寸并移到屏外，不用 `v-if` 动态插入。`EduEntryLoading` 改为同样写法：根 view 常驻，`entry-layer-open`/`entry-layer-closed` 切换，关闭态 `width/height: 0`、`top/left: -9999px`、`visibility: hidden`、`pointer-events: none`，打开态用内联像素宽高铺满。仍是推断，`[EduEntry]`、`[EduEntryLoading]` 日志暂时保留，确认渲染出来后再统一删除。

- 进房 loading 只有首次有（第四次修）：之前用 `classroom.roomID` 变化判断入房完成，而 `roomID` 是跨次保留的单例状态，第二次进房时它可能没有经历“清空再赋值”，watch 不触发或时机不对，loading 就消失或关不掉。改为在 `roomSource.uts` 新增 `joinSeq`（每次 `joinRoom` 成功后加 1，经 `sourceTypes.uts`、`classroomState.uts` 透出），`pages/education/index.uvue` 改为监听 `classroom.joinSeq`，每次进房都会触发一次。日志新增 `[EduEntry] joined`。这是根据“首次正常、之后异常”做的推断，未被日志证实；若第二次仍无，请看 `[EduEntry] confirm` 与 `[EduEntryLoading] show` 是否出现。

- 进房 loading 鸿蒙仍无（第三次修，带排查日志）：前两次都是推断。这次改两处并加日志。1) `EduEntryLoading` 遮罩原来是 `position: absolute` + `top/left/right/bottom: 0`，依赖父 view 的 `flex: 1` 撑出高度，鸿蒙上父级高度可能为 0 导致遮罩 0 高；改为 `position: fixed`，并在显示时用 `readWindowBox()` 的宽高写成内联像素尺寸。2) 入房成功后 loading 至少显示 600ms（`ENTER_MIN_VISIBLE_MS`），避免入房很快时一闪而过。日志前缀 `[EduEntry]`（confirm、enterRoom start、finish wait）与 `[EduEntryLoading]`（show 带尺寸、hide），用于确认是没渲染还是看不见；确认后需删除这些 `console.log`。

- 进房 loading 在鸿蒙上仍看不到（第二次修）：上一次只调了时序，用户反馈鸿蒙仍无 loading。新的判断是 loading 被原生视图盖住：检测页的 `camera-test-view`、课堂里的 `edu-participant-view` 都是原生视图，鸿蒙上普通 view（即使 `z-index: 200`）盖不过它们，而 loading 卡片正好在屏幕中间。`pages/education/index.uvue` 改为：点开始后立即卸载检测页（原生预览随之释放），页面只剩主题底色 + loading；不再提前挂载课堂页，等入房成功（`classroom.roomID` 等于目标房间）才设 `ready` 挂载 `EducationView` 并关闭 loading；入房失败（`exitReason` 出现）时课堂页还没挂载，没人转发 `exit`，所以由本页直接 `onExit(reason)` 返回并带上原因；15s 兜底到点也会挂载课堂页。副作用：`bindClassroomNotices()` 在课堂页挂载时才执行，入房瞬间的成员通知不会触发提示。这是推断，不是日志证实；若仍看不到，下一步用 `console.log` 在 `entering` 变化与 `EduEntryLoading` 的 `onMounted` 打点，确认是没渲染还是被盖住。

- 课堂链接对齐 H5 的 `shareLink` 配置（H5 取 `conference.getFeatureConfig('shareLink')`，没配则回退默认生成）。本端 `utils/courseLink.uts` 改为：默认没有链接，不再写死 `https://web.sdk.qcloud.com/edu/class/{roomId}`；新增 `setCourseLink(link)`（可含 `{roomId}` 占位，会被替换）与 `hasCourseLink()`。没配置时：课程详情的「课堂链接」行不渲染、复制邀请文案不含链接行、`copyLink` 直接返回、课堂信息弹层的「房间链接」行不渲染（高度按 4 行算，房间号行变为最后一行）。接入方要展示就在进入前调用一次 `setCourseLink('https://your-domain/room?roomId={roomId}')`；demo 已在 `pages/education/lobby.uvue`（教育入口页）调用 `setCourseLink('https://web.sdk.qcloud.com/edu/class/{roomId}')`，所以 demo 里展示；不调用则全部隐藏。

- 横屏左右最小边距：`utils/statusBar.uts` 新增 `LANDSCAPE_SIDE_MIN = 24` 与 `resolveSafeSide`，横屏时 `safeLeft`、`safeRight` 取 `max(系统避让, 24)`；`readWindowBox` 与 `windowMetrics.refresh` 都经过它（refresh 用新窗口尺寸判断，不依赖旧读数）。所有页面都读这两个值，一起生效。注意各页在 safe 值之外还有自己的内边距（课前列表 16、课堂 6、检测页 20），实际总边距比 24 大，需要时调整 `LANDSCAPE_SIDE_MIN`。
- 横屏隐藏状态栏后 UI 上移：所有页面的顶部留白都来自 `WindowBox.safeTop`（`safeAreaInsets.top`），文档没说隐藏状态栏后这个值是否归零，且 `onResize` 里重读时隐藏还没生效，容易读到旧值。`utils/statusBar.uts` 新增 `resolveSafeTop`：Android 且横屏时直接按 0 处理（与隐藏状态栏同条件），`readWindowBox` 与 `windowMetrics.refresh` 都经过它；鸿蒙与 iOS 仍用系统值（鸿蒙普通模式不支持隐藏，iOS 横屏本来就是 0）。课前列表、课程详情、检测页、课堂顶栏与布局都读 `safeTop`，因此一起上移。
- 横屏隐藏顶部状态栏：新增 `utils/statusBar.uts`，用 `getCurrentPages()` 取当前页再调 `setPageStyle({ hideStatusBar })`（官方文档：Android 4.31 起、鸿蒙蒸汽模式 5.0 起支持动态设置，普通模式不支持）。`pages/education/lobby.uvue` 与 `pages/education/index.uvue` 在 `onReady`、`onShow`、`onResize` 里按 `windowWidth > windowHeight` 切换。未处理底部导航栏。待真机确认：横竖屏来回切换后状态栏能否保持隐藏与恢复、隐藏后 `safeAreaInsets.top` 是否变 0（课堂布局用 `safeTop` 留顶栏位置）。
- 奖杯消失无动画：`EduTrophyFx` 原来淡出那一刻才把 `transitionProperty` 从 `opacity,transform` 改成 `opacity`、时长也同时改变，原生端可能把这次变化当成无过渡直接跳变；且 1500ms 到点就隐藏，会把 225ms 淡出截掉。改为全程固定 `transitionProperty`，淡出前 60ms 先用不变的视觉值把 225ms 时长生效（hold 阶段），再改 `opacity: 0`，并把隐藏时机延后 80ms。节奏仍对齐设计稿 `eduAwardBurstH5`（10% 淡入、85% 起淡出）。
- 进房 loading（鸿蒙上看不到）：原来 `pages/education/index.uvue` 点开始后同帧切到课堂页并调用 `enterRoom`，loading 只是固定 900ms 的定时器，课堂页首次挂载和原生入房占住主线程时，loading 还没画出来就被定时器关掉了。改为：先显示 loading，等 80ms 让这一帧画出来，再切课堂页并入房；关闭时机改为真正入房成功（`classroom.roomID` 等于目标房间）或出现退出原因（入房失败），另设 15s 兜底。需鸿蒙真机验证。
- 下拉菜单对齐方式以用户要求为准：左边缘与触发器左边缘对齐，宽度等于触发器宽（不低于 160，不再限制 280 上限，超出屏幕时整体左移）。上一条「按右边缘锚定」已撤销；`precheckMenu` 恢复 `left`。
- 头像优先、无头像再用首字母：新增 `components/shared/EduAvatar`（有 `url` 且未加载失败时显示图片 `aspectFill`，否则显示首字母，加载失败自动回退）。接入处：课堂画面格子（`TileData.avatarUrl`）、聊天气泡（`ChatMessage.senderAvatar` / `ChatRow.avatarUrl`，取自消息 `from.avatarURL`）、课前顶栏与账号弹层（`preclass.userAvatar`）、课程卡与课程详情的老师和成员（`ClassCourse.teacherAvatar`、`Attendee.avatarUrl`）、课前检测预览（`precheck.userAvatar`）。各处外层的圆形底色与尺寸保持不变。
- 发奖杯只留动画和提示音，不再弹 toast：老师端发送成功的提示、学生端与其他人收到奖杯的提示都已去掉，对应词条 `education.toast.trophy`、`education.toast.trophySelf` 删除，`applyTrophyAward` 删除。发送失败的提示 `education.toast.trophyFailed` 保留。
- 横屏网络质量卡对齐设计稿（`views-edu/h5/page.css` 的 `rk-local-network-info .rk-net-card` 与 `features/RoomInfo/LocalNetworkInfo`）：卡片锚在网络图标下方（左边与图标左边对齐，上边为图标底部 + 8），宽度 `min(224, 屏宽-40)`，圆角 12；标题 11/18，关闭键上移 1；指标区底部内边距 12、小方格圆角 8；标签 10、数值 11、单位 10 且与数值间距 4。`overlayState` 新增 `openAt` 与锚点，`EduSheet` 新增 `anchorLeft/anchorTop/cardRadius`。卡片阴影仍保持去掉（见上表）。
- `PrecheckMenu` / `PrecheckSelect`：下拉菜单对齐设计稿 `base/Select`：面板圆角 12、阴影 `0 8px 24px`（深色 `rgba(10,10,10,.45)`）、与触发器间距 6、选项高 30（padding 6 + 行高 18）、勾与文字间距 8、宽度取触发器宽并限制在 160~280、右对齐、最大高 240 超出滚动。
- `EduCourseCard`：房间号单独一行；老师名按可用宽度估算截断，避免被「复制邀请」盖住、复制图标不再被右缘裁掉。
- `EduSheet.scss`：横屏点击顶部栏收起课堂信息，原因推测为透明遮罩收不到点击。
- `EduTopbar`：标题截断的 `charCodeAt` 加 `?? 0`。

## 七、环境备注

| 项 | 说明 |
|---|---|
| HBuilderX | 5.34，命令行 `/Applications/HBuilderX.app/Contents/MacOS/cli` |
| 运行方式 | 用户自行在设备上启动验证，不由 agent 启动模拟器或真机 |
| Android 模拟器 | `Pixel_3a_API_35`，当前已关闭 |
| iOS 设备 | `Miles`，ID `00008110-000C044422DA801E`，HBuilderX 能识别。命令行默认标准基座，真机不能运行未签名的标准基座 |
| Xcode | 16.2，系统 macOS 26.6.1，`devicectl` 和 `xctrace` 因 `CoreDevice` 加载失败不可用。没有修改过 Xcode 配置 |
| `.hbuilderx/launch.json` | 旧试验目录里，命令行运行会回写。新仓库里没有改过 |

## 八、下一步建议

1. 在新仓库里编译一次，确认迁移后没有路径或依赖问题。组件分层五批改动后，import 与具名导出已静态校验，但没有编译过，这一步优先做，并按上面“已知风险”逐条确认。
2. 用户自行在设备上验证聊天、弹幕、各面板和旋转，记录问题。
3. 真机联调：课堂视频（摄像头流、屏幕流）、课前预览。重点确认原生 `RoomParticipantStore` 里能拿到老师，以及 `startCameraTest` 能出画面。
4. 横竖屏各截一张检测页、课前页、详情页，与设计稿逐项对比（刘海屏安全区也要看）。
5. 确认学生人数是否应排除老师，确认预约课程事件日志。

- 1v6 画面宫格：classroomMeta 增模式判断；classroomState 席位数组；eduLayout 增 1v6 竖屏/横屏布局；EduStage 遍历 railStudents。未编译、未真机验证。
- 消息操作：chatSource 增 deleteText（按 msgID 取原始消息调 deleteMessages）；chatState 增 remove；EduChatPanel 长按菜单与 unreadIDs 未读对账；chatRows 增 collectUnreadIDs。未编译、未真机验证。
