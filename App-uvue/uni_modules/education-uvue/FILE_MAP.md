# education-uvue 文件职责表

教育场景学生端 1v1 与 1v6 小班画面宫格（含横竖屏）的 uni-app x 模块。范围不含白板、举手与上台授权；1v6 按成员列表（房主以外）取最多 6 名学生，不含上台语义。课中模式由 `classroomMeta.isSmallRoom(roomID)` 判定，`eduLayout.computeEduLayout(box, small, count)` 的 `railStudents` 长度即要画的学生格数。代码按 `components`、`pages`、`state`、`utils`、`i18n`、`locales`、`theme`、`static` 分层。每个文件只做表里写的那一件事。

## 一、分层与依赖方向

| 层 | 职责 | 允许依赖 |
|---|---|---|
| `components/entry` | 对外入口组件，只做事件转发和页面级编排 | `components/*`、`state` |
| `components/ClassroomScreen`、`components/PreclassScreen`、`components/PrecheckScreen` | 课中、课前、设备检测的界面组件，各屏幕域之间不互相引用 | `components/shared`、`state`、`utils`、`i18n`、`theme` |
| `components/shared` | 课前和课中都用的基础组件 | `state/eduSettings`、`utils`、`theme` |
| `pages/education` | 模块自带的课前页与课堂页，只做页面级生命周期、导航与状态联动 | `components/entry`、`components/shared`、`state`、`utils`、`i18n`、`locales` |
| `state` | 状态与业务编排，对外只暴露 `useXxx()`，内部持有 `tuikit-atomicx-uvue` 的 Store | `tuikit-atomicx-uvue`、`utils`、`i18n` |
| `utils` | 纯函数，不持有状态，不依赖组件 | 无 |
| `i18n`、`locales` | 多语言查询与词条 | 无 |
| `theme` | SCSS 颜色令牌和公共样式 | 无 |
| `static` | 图标与音频资源 | 无 |

组件只读 `state`，不直接调用 `tuikit-atomicx-uvue`。唯一的例外是 `EduVideoSurface`，它需要读成员的流状态来决定是否渲染原生视图。

## 一点五、对外入口

| 文件 | 职责 |
|---|---|
| `index.uts` | 模块唯一对外入口，导出 `login`、`logout`、`enterClassroom`。`EDU_CLASSROOM_PAGE` 为默认课堂页路由，接入方只从这里调用，不直接引用 `state`、不直接引用 `tuikit-atomicx-uvue` 的 `LoginState` |

## 一点六、页面 `pages/`

宿主 `pages.json` 注册 `uni_modules/education-uvue/pages/education/lobby` 与 `uni_modules/education-uvue/pages/education/index`，跳转路径统一为 `/uni_modules/education-uvue/pages/education/<页面名>`。

| 文件 | 职责 |
|---|---|
| `pages/education/lobby.uvue`、`lobby.scss` | 课前页。挂载 `EduPreclassView` 与退出提示弹窗，处理状态栏颜色与方向、退出提示、课前状态进入与离开、课堂链接配置，点「进入课堂」写入会话参数后跳到课堂页 |
| `pages/education/index.uvue`、`index.scss` | 课堂页。先显示 `EduPrecheckView`，点「进入课堂」后才加入房间并换成 `EducationView`；管理进房加载页的最短展示与超时兜底、状态栏方向、返回与退出提示 |

## 二、命名约定

- 组件目录名与组件名一致，目录内放同名的 `.uvue` 与 `.scss`。
- 业务组件统一 `Edu` 前缀；屏幕骨架用 `XxxScreen`（`ClassroomScreen`、`PreclassScreen`、`PrecheckScreen`），对外入口用 `XxxView`（`EducationView`、`EduPreclassView`、`EduPrecheckView`），检测页组成件统一 `EduPrecheck*`（屏幕骨架 `PrecheckScreen` 例外）。
- `components/` 下每个屏幕一个目录，目录名就是屏幕骨架组件名：`ClassroomScreen/`、`PreclassScreen/`、`PrecheckScreen/`，不再套一层 `classroom/` 之类的外层目录。骨架拼装的区域目录和组件都放在它里面，不与骨架平级（例如 `ClassroomScreen/Topbar/EduTopbar`）。
- `shared/` 只放两个以上屏幕域都在用的组件，只在单个屏幕域内部复用的放回该屏幕域（跨区域目录也算，例如 `ClassroomScreen/Topbar/EduMicLevel`）；两个屏幕域都挂载的 `EduToast` 在 `shared/`。

## 三、组件 `components/`

每个组件目录下都有同名的 `.uvue`（结构与逻辑）。除下列没有独立样式的以外，都有同名 `.scss`：`entry/` 下的 `EducationView`、`EduPreclassView`、`EduPrecheckView`，`EduMicButton`、`EduCameraButton`、`EduInviteDialog`、`EduResendDialog`、`EduLogoutDialog`。下表只写 `.uvue`。

### 1. `entry/` 对外入口

| 文件 | 职责 |
|---|---|
| `EducationView/EducationView.uvue` | 课堂入口。挂载 `ClassroomScreen`；主动离开时抛 `leave`；被动退出（被踢、课堂结束等）时关闭浮层与故障弹层，再抛带原因的 `exit` |
| `EduPreclassView/EduPreclassView.uvue` | 课前入口。挂载 `PreclassScreen`，向外抛 `join`（进入课堂，携带房间号）和 `logout` |
| `EduPrecheckView/EduPrecheckView.uvue` | 课前设备检测入口。挂载时开始检测，点「进入课堂」抛带开关结果的 `confirm`，返回抛 `back`，卸载时停止检测 |

### 2. `ClassroomScreen/` 课中

| 文件 | 职责 |
|---|---|
| `ClassroomScreen/ClassroomScreen.uvue` | 课堂页面骨架。拼装顶栏、舞台、聊天区和所有浮层；绑定课堂通知；监听窗口尺寸变化 |
| `ClassroomScreen/Topbar/EduTopbar/EduTopbar.uvue` | 顶栏。返回按钮、课程标题与计时、网络状态、麦克风和摄像头按钮 |
| `ClassroomScreen/Topbar/EduIconButton/EduIconButton.uvue` | 顶栏圆角图标按钮基础件。支持故障态黄色「!」角标、可选淡色底、可调圆角 |
| `ClassroomScreen/Topbar/EduMicButton/EduMicButton.uvue` | 顶栏麦克风按钮，显示电平，点击切换 |
| `ClassroomScreen/Topbar/EduCameraButton/EduCameraButton.uvue` | 顶栏摄像头按钮，关闭时叠加斜线 |
| `ClassroomScreen/Topbar/EduNetworkBadge/EduNetworkBadge.uvue` | 顶栏网络质量标识，点击打开网络详情 |
| `ClassroomScreen/Topbar/EduMicLevel/EduMicLevel.uvue` | 麦克风图标加电平动画，关闭时叠加斜线。顶栏麦克风按钮与舞台成员格（`ClassroomScreen/Stage/EduParticipantTile`）共用，主要使用方在顶栏，所以放在 `Topbar/` 下，不放 `shared/` |
| `ClassroomScreen/Topbar/EduSlashIcon/EduSlashIcon.uvue` | 麦克风和摄像头关闭用的斜线图标。斜线位置按 H5 SVG 端点计算。只被 `EduMicLevel` 与 `EduCameraButton` 使用 |
| `ClassroomScreen/Stage/EduStage/EduStage.uvue` | 舞台布局。按 `StageModel` 摆放主画面和小画面，处理老师与学生位置对调 |
| `ClassroomScreen/Stage/EduStageSlot/EduStageSlot.uvue` | 舞台中单个槽位的定位与背景 |
| `ClassroomScreen/Stage/EduStageEmpty/EduStageEmpty.uvue` | 老师未入课时的空舞台占位 |
| `ClassroomScreen/Stage/EduParticipantTile/EduParticipantTile.uvue` | 单个成员画面卡片。视频、关摄像头时的首字圆标、姓名、麦克风状态、奖杯数、等待态 |
| `ClassroomScreen/Stage/EduVideoSurface/EduVideoSurface.uvue` | 原生视频视图的封装，按成员流状态决定是否渲染 |
| `ClassroomScreen/ChatDock/EduChatDock/EduChatDock.uvue` | 聊天区容器。竖屏把聊天面板与悬浮输入条平级渲染，横屏渲染弹幕条 |
| `ClassroomScreen/ChatDock/EduChatPanel/EduChatPanel.uvue` | 竖屏聊天面板。消息列表、输入条占位与贴底跟随；长按文本气泡弹出复制 / 删除菜单 |
| `ClassroomScreen/ChatDock/EduChatComposer/EduChatComposer.uvue` | 输入框。自读禁言态与占位文案并发送；用组件事件与全局监听维护 `keyboardState`，按聊天区位置悬浮在键盘正上方 |
| `ClassroomScreen/ChatDock/EduBarrage/EduBarrage.uvue` | 横屏弹幕条。折叠按钮与未读角标、展开后的消息列表与输入，随键盘上移 |
| `ClassroomScreen/overlays/EduTrophyFx/EduTrophyFx.uvue` | 收到奖杯时的原地祝贺特效（1.5 秒，圆底、杯子、丝带横幅，文案「恭喜{name}！」，自己显示「你」；名字比其他字大一号并着深橙色，整行过长时按估算宽度等比缩小） |
| `ClassroomScreen/overlays/EduInviteDialog/EduInviteDialog.uvue` | 老师邀请开启麦克风或摄像头的确认弹窗 |
| `ClassroomScreen/overlays/EduResendDialog/EduResendDialog.uvue` | 发送失败消息的重发确认弹窗，由聊天面板的失败图标触发 |
| `ClassroomScreen/overlays/EduSheet/EduSheet.uvue` | 弹层基础件。竖屏底部面板（把手可下拉关闭），横屏贴课堂名的卡片。是 `EduInfoSheet`、`EduNetworkSheet`、`EduFaultSheet` 的公共底座 |
| `ClassroomScreen/overlays/EduInfoSheet/EduInfoSheet.uvue` | 课堂信息弹层。标题、上课时间、时长、房间号、房间链接，房间号与链接可复制；内容放在固定高度的滚动区里，高度按窗口剩余高度收敛 |
| `ClassroomScreen/overlays/EduNetworkSheet/EduNetworkSheet.uvue` | 网络详情弹层。标题为网络等级，延迟与上下行丢包三个指标，按阈值着色 |
| `ClassroomScreen/overlays/EduFaultSheet/EduFaultSheet.uvue` | 设备故障引导弹层。权限被拒、无设备、被占用、启动失败；课堂与课前检测页共用，App 回到前台时刷新权限角标 |
| `ClassroomScreen/overlays/EduLeaveCard/EduLeaveCard.uvue` | 离开课堂的确认卡片 |

### 3. `PreclassScreen/` 课前

| 文件 | 职责 |
|---|---|
| `PreclassScreen/PreclassScreen.uvue` | 课前页面骨架。顶栏、日期面板加课程列表为首页内容（横屏左右排，竖屏上下排）；选中课程后叠加课程详情；挂载账号弹层、退出登录确认与 Toast |
| `PreclassScreen/Topbar/EduPreclassTopbar/EduPreclassTopbar.uvue` | 课前顶栏。品牌标识、学生角色标签、用户头像（点击打开账号弹层） |
| `PreclassScreen/Calendar/EduDatePanel/EduDatePanel.uvue` | 日期面板。竖屏渲染周 chips，横屏渲染月历，上方是日期头 |
| `PreclassScreen/Calendar/EduDateHead/EduDateHead.uvue` | 日期头。月标题、「今天」、上下翻页 |
| `PreclassScreen/Calendar/EduWeekChips/EduWeekChips.uvue` | 竖屏的一周七天 chips。今天、有课圆点、选中态 |
| `PreclassScreen/Calendar/EduMonthGrid/EduMonthGrid.uvue` | 横屏月历网格。星期头、日期格、有课圆点、选中态 |
| `PreclassScreen/CourseList/EduCourseList/EduCourseList.uvue` | 选中日的课程列表，支持下拉刷新；加载中显示骨架，无课显示空态 |
| `PreclassScreen/CourseList/EduCourseEmpty/EduCourseEmpty.uvue` | 当日无课的空态。插画、标题、提示，非今天时有「回到今天」；横屏下高度撑满列表可视区（窗口高减顶栏），与有课时的列表等高，不随内容缩小 |
| `PreclassScreen/CourseList/EduCourseSkeleton/EduCourseSkeleton.uvue` | 课程列表首次加载的骨架卡片。形状同课程卡：左侧时间块加右侧三行与两个按钮 |
| `PreclassScreen/CourseList/EduCourseCard/EduCourseCard.uvue` | 单个课程卡片，无时间轴。左侧时间块（班型标签、开始、结束），右侧标题与状态（正在上课、即将开始）、「时长 · 课程号」加复制、底部老师头像与名字、复制邀请与进入课堂；进行中的卡片整体着品牌色，进入课堂为主按钮 |
| `PreclassScreen/CourseDetail/EduCourseDetail/EduCourseDetail.uvue` | 课程详情页。时间、时区、房间号、课堂链接、成员叠放头像、进入与复制邀请。铺满整屏，按安全区加左右内边距 |
| `PreclassScreen/Account/EduAccountSheet/EduAccountSheet.uvue` | 账号弹层。头像、昵称、UserID、退出登录入口，可拖拽关闭，按安全区加左右内边距 |
| `PreclassScreen/Account/EduLogoutDialog/EduLogoutDialog.uvue` | 退出登录二次确认 |

### 4. `PrecheckScreen/` 课前设备检测

进入课堂页后、加入房间之前显示。读写 `precheckState`，不直接调用 `tuikit-atomicx-uvue`。

| 文件 | 职责 |
|---|---|
| `PrecheckScreen/PrecheckScreen.uvue` | 检测页骨架。返回与标题、提示语、预览与设备列表、底部提示和「进入课堂」；竖屏上下排，横屏左右排并按窗口高度算预览尺寸。预览固定不滚，只有设备列表在自己的 `scroll-view` 里滚；预览在两种方向下位置不变，避免旋转时被重建 |
| `PrecheckScreen/EduPrecheckPreview/EduPrecheckPreview.uvue` | 摄像头预览卡片。原生预览视图，未出画面时显示头像与姓名，右上角上课倒计时，左下角「仅自己可见」 |
| `PrecheckScreen/EduPrecheckDevices/EduPrecheckDevices.uvue` | 摄像头、麦克风、扬声器三张设备卡。开关、音浪条、扬声器测试；摄像头与麦克风图标复用 `EduIconButton`，无权限时显示故障角标（设备下拉组件保留，当前未挂载） |
| `PrecheckScreen/EduPrecheckSelect/EduPrecheckSelect.uvue` | 设备下拉的触发字段。点击时量出自身位置，交给 `precheckMenu` 打开菜单；展开时描品牌色边 |
| `PrecheckScreen/EduPrecheckMenu/EduPrecheckMenu.uvue` | 设备下拉的菜单层。铺满检测页的透明遮罩加浮动面板，选中项带品牌色底和对勾，点遮罩或横竖屏切换收起；全页只挂一份 |
| `PrecheckScreen/EduSwitch/EduSwitch.uvue` | 开关。32×18 轨道，开为品牌色，关随主题；滑块为流内布局，用 translateX 位移加 0.18s 过渡；触摸区比轨道大。只有检测页用，所以随检测页放在这里 |

### 5. `shared/` 公共

只放两个以上屏幕域都在用的组件。

| 文件 | 职责 |
|---|---|
| `EduAvatar/EduAvatar.uvue` | 头像。有图片地址时显示图片，否则显示姓名首字圆形底色块；课前顶部、课程卡、课程详情、检测预览、聊天与成员格共用 |
| `EduConfirmDialog/EduConfirmDialog.uvue` | 通用确认弹窗。标题、正文、取消与确认按钮，可设危险色，可设点遮罩是否关闭；课堂内的邀请弹窗与课前的退出登录确认共用 |
| `EduEntryLoading/EduEntryLoading.uvue` | 进入课堂加载页，由 `text` 控制文案、显隐由父级 `v-if` 控制；鸿蒙走原生 `edu-loading-view`（`tuikit-atomicx-uvue`），其他平台为 uvue 卡片。不属于任何屏幕域，由模块内 `pages/education/index.uvue` 直接挂载，所以放在 `shared/` |
| `EduToast/EduToast.uvue` | 全局轻提示的渲染。屏幕居中，2 秒，最多两行，课堂与课前页都挂载，所以放在 `shared/`。样式取自设计稿 H5 的 `.toast`：面板底色、1px 边框、圆角 10、内边距 8×14、11px 正文色、阴影 `0 8px 32px`，最大宽度为窗口宽减 24，随主题切换 |

## 四、状态 `state/`

文件按职责分三组：数据源（直接对接 `tuikit-atomicx-uvue`）、视图状态（给组件用的 `useXxx`）、领域工具。

### 1. 数据源

| 文件 | 职责 |
|---|---|
| `roomSource.uts` | 房间数据源。进房、退房、成员列表加载与重试、设备开关、进退房通知、退出原因。其他状态文件都从这里取房间事实 |
| `chatSource.uts` | 聊天数据源。订阅消息列表，识别自定义协议消息（全员静音、聊天禁用、课堂事件）并转成系统消息行；消息状态为发送失败（status 3）时本人消息带 `sendFailed`，聊天与弹幕在气泡旁显示失败图标；按 msgID 取原始消息调用 `MessageListState.deleteMessages` |
| `courseSource.uts` | 课前数据源。拉取预约课程列表（合并并发请求）、成员缓存、登录用户、退出登录；订阅预约新增、移除、取消与房间结束事件，事件后立即与 2 秒后各拉一次。不再包含设备预览，预览归 `precheckState` |
| `sourceTypes.uts` | 房间、聊天、课程三个数据源的对外类型 |

### 2. 视图状态

| 文件 | 职责 |
|---|---|
| `eduSession.uts` | 跨页面的会话状态。主题（默认 `dark`）、待进入的房间参数、退出提示 |
| `eduSettings.uts` | 对外读写会话的封装。主题、房间号、课程名、开课时间、时长，设置与读取退出提示。`ClassroomEntryOptions` 里是否开设备的两个字段已不再读取，开关值由课前设备检测传入 |
| `classroomState.uts` | 课中视图状态。老师和学生画面、舞台布局、本地设备状态、全员禁用状态、网络等级 |
| `classroomActions.uts` | 课中动作。开关麦克风、摄像头，进房、退房 |
| `classroomMeta.uts` | 房间 metaData 的读写规则。老师学生对调标记、奖杯数（`readTrophyCount`，`trophy.uts` 复用）、舞台主画面判定 |
| `classroomNotices.uts` | 绑定课堂内的通知与提示，如全员禁用事件、老师拒绝请求 |
| `classClock.uts` | 课堂标题与已上课时间 |
| `deviceControl.uts` | 顶栏设备按钮的逻辑。开关、故障态、被全员禁用时的拦截与提示 |
| `faultState.uts` | 设备故障状态。按 SDK `LastError` 分类故障原因，决定是否弹故障引导；从系统设置返回且权限已授予时清除无权限角标 |
| `networkState.uts` | 网络详情，来自 `DeviceState` 的网络质量数据 |
| `overlayState.uts` | 当前打开的是哪个弹层（离开、信息、网络、无），保证只开一个 |
| `invitationState.uts` | 老师邀请开启设备。持有邀请，处理接受与拒绝 |
| `leaveFlow.uts` | 离开课堂流程。防重、调用退房、发出 `leave` 事件 |
| `leaveGuard.uts` | 记录进行中的退房任务，供课前设备检测等它结束后再开设备 |
| `precheckMenu.uts` | 设备下拉菜单的共享状态。当前打开的是哪一个字段、选项、位置、宽度和选中回调，保证同一时刻只开一个；含菜单高度计算 |
| `precheckState.uts` | 课前设备检测状态。摄像头与麦克风开关默认关，只在设备真实打开成功后置开，已无权限时点击开关弹故障引导；启动前先 `updateVideoQuality`（720P，方向跟随窗口方向，旋转时重启预览），摄像头走 `startCameraTest`（延迟启动加占用重试），麦克风走 `openLocalMicrophone` 并换算音浪条，扬声器测试播放 `speaker-test.mp3`，前后置与听筒切换，上课倒计时；`end()` 停掉全部检测并返回两个开关值 |
| `chatState.uts` | 聊天视图状态。消息列表、是否全员禁言、输入框是否禁用与占位文案、发送、删除；持有待重发的消息 ID，确认后调用重发 |
| `trophyState.uts` | 奖杯视图状态。当前获奖人、是否自己、事件序号，触发祝贺音效 |
| `trophy.uts` | 奖杯业务。写入成员奖杯数、发送庆祝协议消息、接收后的去抖与提示 |
| `keyboardState.uts` | 软键盘高度的全局状态，供竖屏输入条定位、列表末尾占位与横屏弹幕条上移使用 |
| `windowMetrics.uts` | 窗口尺寸、安全区、横竖屏，以及据此算出的布局 |
| `preclassState.uts` | 课前页视图状态。用户名、课程分组、当日课程、参与者、邀请文案 |
| `preclassCalendar.uts` | 课前日历状态。选中日、周起点、月视图、周 chips、月网格、有课圆点、当日课程；进入时复位到今天 |
| `preclassNav.uts` | 课前页内导航。首页与详情之间切换 |
| `preclassAccount.uts` | 账号弹层与退出登录确认的开关与流程 |
| `preclassCopy.uts` | 复制邀请文案与房间号到剪贴板，记录“已复制”的项并定时清除，同一时刻只高亮一个 |
| `eduToast.uts` | 全局轻提示。设置文案与序号，`EduToast` 渲染 |

### 3. 协议与类型

| 文件 | 职责 |
|---|---|
| `identity.uts` | 读取当前房间号与当前登录用户 ID。`chatSource`、`roomSource`、`trophy`、`trophyState`、`classroomNotices` 共用，不再各自重复实现 |
| `protocol.uts` | 与 H5 对齐的自定义消息协议。事件 ID 常量、消息信封的解析与构造、会话 ID、发送与查找最近一条协议消息 |
| `memberNotice.uts` | 成员进入与离开通知。取自己的显示名、发送进入和离开消息、重置去重 |
| `types.uts` | 模块内共用的数据类型与常量。成员、课程、聊天行、网络、故障码、录制阶段、设备类型 |

## 五、工具 `utils/`

| 文件 | 职责 |
|---|---|
| `trophyBanner.uts` | 奖杯横幅文字的字号常量，和按估算宽度算出的缩放系数（超过可用宽度时整行等比缩小，不截断） |
| `awardChime.uts` | 奖杯音效。懒创建一个 `InnerAudioContext`，每次从头播放，失败只打日志 |
| `chatRows.uts` | 把消息列表转成聊天行，处理系统消息的文案与名字；收集新到的他人文字消息 id（未读计数由其派生） |
| `chatScroll.uts` | 聊天列表贴底判断与可视区高度测量 |
| `clock.uts` | 把秒数格式化为计时文案，并导出补零函数 `padTwoDigits` 给 `scheduleTime` 复用 |
| `statusBar.uts` | 状态栏策略的纯函数。判定横竖屏、系统状态栏在横屏是否隐藏（仅 Android）、据此算顶部安全留白与横屏最小侧边距，`syncStatusBarByOrientation` 用 `setPageStyle` 应用到当前页（鸿蒙为空实现，状态栏始终显示） |
| `eduLayout.uts` | 竖屏与横屏下舞台、侧栏、聊天区的矩形计算 |
| `iconSrc.uts` | 按主题拼出图标路径，默认头像路径 |
| `courseLink.uts` | 课堂链接。默认没有（对齐 H5 的 `shareLink` 设置：客户没配就不展示），`setCourseLink` 配置模板（可含 `{roomId}` 占位），`hasCourseLink` 判断是否已配，`buildCourseLink` 按房间号生成 |
| `singletonScope.uts` | 单例状态共用的 `effectScope`，让模块级单例里的 `computed`、`watch` 不随首个使用组件卸载而失效 |
| `scheduleTime.uts` | 课程与日历的时间工具。日起点、加减天、月起点与天数、月标题、时区、时刻、日期键与标签、时长、时间范围、房间号分组、姓名首字 |

## 六、多语言

| 文件 | 职责 |
|---|---|
| `i18n/index.uts` | 查询入口。注册模块词条，按系统语言取值，提供 `t`、`translateWithParam`、`translateWithParams` |
| `locales/index.uts` | 汇总各语言词条并注册 |
| `locales/zh-CN.uts` | 中文词条 |
| `locales/en.uts` | 英文词条 |

## 七、样式 `theme/`

| 文件 | 职责 |
|---|---|
| `tokens.scss` | 深浅两套颜色令牌，以及 `tone()` 混入，按主题类名切换属性值 |

## 八、资源 `static/`

| 路径 | 内容 |
|---|---|
| `static/icons/light/` | 浅色主题图标，40 个，含 `copy-tertiary`（由 `copy` 的形状重着三级文字色 #8e8d8e）、`check-success`（由 `check` 的形状重着绿色 #2FA54D，复制成功态） |
| `static/icons/dark/` | 深色主题图标，40 个，含 `copy-tertiary`（#6e6e6e）、`check-success`（#5AD078） |
| `static/icons/color/` | 不随主题变色的彩色图标，20 个 |
| `static/audio/trophy-award.mp3` | 奖杯祝贺音效，来自 H5 |
| `static/audio/speaker-test.mp3` | 扬声器测试音，来自 H5 `features/Device/TestSpeaker.mp3` |

## 九、其他

| 文件 | 职责 |
|---|---|
| `package.json` | uni_modules 插件声明 |
| `WORKLOG.md` | 迁移与修正的工作记录 |
| `FILE_MAP.md` | 本文件 |

## 十、模块外的相关文件

| 路径 | 职责 |
|---|---|
| `pages.json` | 注册模块内两个演示页，路径为 `uni_modules/education-uvue/pages/education/lobby` 与 `uni_modules/education-uvue/pages/education/index`，带页面级 `pageOrientation`、`disableScroll`、`disableSwipeBack` |
| `pages/index/home-config.uts` | 首页「教育」卡片路由，指向 `/uni_modules/education-uvue/pages/education/lobby` |
| `uni_modules/tuikit-atomicx-uvue` | 房间、成员、设备、登录、消息的 Store 与原生视图 `edu-participant-view`，本模块只通过 `state` 层使用它 |
