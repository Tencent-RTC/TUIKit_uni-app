/**
 * RoomParticipantView —— 鸿蒙端房间成员流渲染的业务实现
 *
 * 对应：
 *   Android: kotlin/room/RoomParticipantView.kt
 *   iOS:     swift/room/RoomParticipantView.swift
 *
 * 行为与两端一致：
 *   - UI 层只下传 roomID / userID / streamType / fillMode / active / cornerRadius，
 *     成员的头像、昵称等由上层 RoomParticipantCell 自己渲染，这里只负责视频流
 *   - 没有 userID 时不创建渲染器
 *   - 屏幕共享流被单击时通过 onTap 回调抛给上层（摄像头流不拦截触摸）
 *
 * 缩放、绑定、尺寸上报都在 SDK 的 api/view/room/RoomParticipantView.ets 里完成：
 *   双指缩放 1~5 倍、单击回调、RoomModule.bindView / updateViewSize / unbindView。
 *   这里不重复实现，只管理 RoomParticipantController 的生命周期。
 *
 * 鸿蒙特有约束（与 education/EduParticipantRender.ets 相同）：
 *   RoomParticipantView 用 RoomStore.shared().state.currentRoom 取房间号，读不到就不绑定。
 *   RoomStoreImpl 只订阅推送、不查询初始状态，首次进房时可能错过 currentRoom，
 *   所以创建控制器前先校验，缺失就用已知的 roomID 补一个最小的 RoomInfo。
 *
 *   RoomParticipantView 只在 XComponent 加载完成、currentRoom 变化、controller.onUpdate 三种时机
 *   绑定，而 onUpdate 要到它自己 aboutToAppear 才注册。控制器的状态变化早于视图组合时会被丢掉，
 *   所以控制器就绪后重试若干次 updateParticipant，每次都无条件触发 onUpdate 重新计算绑定条件。
 */

import {
  FillMode,
  RoomInfo,
  RoomParticipant,
  RoomParticipantController,
  RoomParticipantView,
  RoomState,
  RoomStore,
  VideoStreamType,
} from '@tencentcloud/atomicxcore'

const TAG = '[UTS-Harmony-Room]'
const STREAM_TYPE_SCREEN = 1
const FILL_MODE_FIT = 1
const REBIND_DELAYS: number[] = [100, 300, 600, 1200, 2000, 3000, 5000]

// ================= ArkUI Builder / Component =================

/**
 * @Observed 容器：controller 变化由 @ObjectLink 驱动 UI 重新组合（ArkUI 文档行为）。
 */
@Observed
export class RoomParticipantHolder {
  controller: RoomParticipantController | null = null
  cornerRadius: number = 0
}

@Component
struct RoomParticipantRenderer {
  @ObjectLink holder: RoomParticipantHolder

  build() {
    Stack() {
      if (this.holder.controller != null) {
        RoomParticipantView({ controller: this.holder.controller! })
          .width('100%')
          .height('100%')
      }
    }
    .width('100%')
    .height('100%')
    .borderRadius(this.holder.cornerRadius)
    .clip(true)
    .backgroundColor(Color.Transparent)
  }
}

/**
 * 导出的 @Builder：UTS 侧通过 `wrapBuilder(buildRoomParticipant)` 挂到 ArkUI 节点。
 */
@Builder
export function buildRoomParticipant(params: ESObject) {
  RoomParticipantRenderer({ holder: params.holder as RoomParticipantHolder })
}

// ================= 业务类（对标 Android kotlin/room/RoomParticipantView.kt） =================

export class RoomParticipantRender {
  private holder: RoomParticipantHolder = new RoomParticipantHolder()
  private controller: RoomParticipantController | null = null
  private retryTimers: number[] = []
  private roomID: string = ''
  private userID: string = ''
  private streamType: VideoStreamType = VideoStreamType.camera
  private fillMode: FillMode = FillMode.fill
  private active: boolean = false
  private rendered: boolean = false
  private disposed: boolean = false
  private onTap: (() => void) | null = null

  getHolder(): RoomParticipantHolder {
    return this.holder
  }

  isDisposed(): boolean {
    return this.disposed
  }

  /** 屏幕共享画面被单击时回调；UTS 组件把它转成 onTap 事件。 */
  setOnTap(listener: (() => void) | null): void {
    this.onTap = listener
  }

  update(
    roomID: string,
    userID: string,
    streamType: number,
    fillMode: number,
    active: boolean,
    cornerRadius: number
  ): void {
    if (this.disposed) return
    const nextStreamType: VideoStreamType =
      streamType == STREAM_TYPE_SCREEN ? VideoStreamType.screen : VideoStreamType.camera
    const nextFillMode: FillMode = fillMode == FILL_MODE_FIT ? FillMode.fit : FillMode.fill
    const isUserChanged: boolean = userID != this.userID

    this.roomID = roomID
    this.userID = userID
    this.fillMode = nextFillMode
    this.active = active

    if (this.holder.cornerRadius != cornerRadius) {
      this.holder.cornerRadius = cornerRadius
    }

    const current: RoomParticipantController | null = this.controller
    if (current == null) {
      this.streamType = nextStreamType
      this.ensureController()
      this.startRendering()
      return
    }
    try {
      if (nextStreamType != this.streamType) {
        this.streamType = nextStreamType
        current.updateStreamType(nextStreamType)
      }
      if (isUserChanged) {
        current.updateParticipant(this.buildParticipant())
      }
      current.setFillMode(this.fillMode)
      current.setActive(this.shouldRender())
    } catch (e) {
      const err = e as Error
      console.error(`${TAG} update failed room=${this.roomID} user=${this.userID}:`, err.message)
    }
    this.startRendering()
  }

  destroy(): void {
    if (this.disposed) return
    this.disposed = true
    this.clearRetries()
    this.onTap = null
    const current: RoomParticipantController | null = this.controller
    if (current != null) {
      try {
        current.setActive(false)
      } catch (e) {}
      this.controller = null
    }
    this.holder.controller = null
    console.log(`${TAG} RoomParticipantRender destroyed`)
  }

  private shouldRender(): boolean {
    return this.active && this.userID.length > 0
  }

  /**
   * RoomParticipantController 的 create / updateParticipant 只接受完整的 RoomParticipant，
   * 渲染只用到 userID，其余字段保持默认。
   */
  private buildParticipant(): RoomParticipant {
    const participant: RoomParticipant = new RoomParticipant()
    participant.userID = this.userID
    return participant
  }

  /**
   * 只在还没有控制器、且有 userID 时创建。控制器写入 holder 后由 @ObjectLink 驱动视图组合。
   */
  private ensureController(): void {
    if (this.controller != null) return
    if (this.userID.length == 0) return
    this.seedCurrentRoom()
    try {
      const created: RoomParticipantController =
        RoomParticipantController.create(this.streamType, this.buildParticipant())
      created.setFillMode(this.fillMode)
      created.setActive(this.shouldRender())
      created.setOnClickAction((): void => {
        const listener: (() => void) | null = this.onTap
        if (listener != null) listener()
      })
      this.controller = created
      this.holder.controller = created
      console.log(`${TAG} controller created room=${this.roomID} user=${this.userID} streamType=${this.streamType} active=${this.active}`)
    } catch (e) {
      const err = e as Error
      console.error(`${TAG} create controller failed room=${this.roomID} user=${this.userID}:`, err.message)
      this.controller = null
    }
  }

  private seedCurrentRoom(): void {
    if (this.roomID.length == 0) return
    try {
      const state: RoomState = RoomStore.shared().state as RoomState
      const currentID: string = state.currentRoom != undefined ? state.currentRoom.roomID : ''
      if (currentID == this.roomID) return
      const info: RoomInfo = new RoomInfo()
      info.roomID = this.roomID
      state.currentRoom = info
      console.log(`${TAG} seed currentRoom room=${this.roomID} previous=${currentID}`)
    } catch (e) {
      const err = e as Error
      console.error(`${TAG} seed currentRoom failed room=${this.roomID}:`, err.message)
    }
  }

  /**
   * 激活之后按固定间隔重试若干次。每次 updateParticipant 都会触发 RoomParticipantView.onUpdate ->
   * updateBinding，用来兜住「视图组合 / XComponent 加载」晚于控制器状态变化的情况。
   */
  private startRendering(): void {
    if (this.rendered) return
    if (!this.shouldRender() || this.controller == null) return
    this.rendered = true
    const current: RoomParticipantController = this.controller!
    REBIND_DELAYS.forEach((delay: number): void => {
      const timer = setTimeout((): void => {
        if (this.disposed || this.controller !== current) return
        if (!this.shouldRender()) return
        try {
          this.seedCurrentRoom()
          current.updateParticipant(this.buildParticipant())
        } catch (e) {
          const err = e as Error
          console.error(`${TAG} rebind retry failed user=${this.userID}:`, err.message)
        }
      }, delay)
      this.retryTimers.push(timer)
    })
    console.log(`${TAG} start rendering user=${this.userID} delays=${REBIND_DELAYS.length}`)
  }

  private clearRetries(): void {
    if (this.retryTimers.length == 0) return
    this.retryTimers.forEach((timer: number): void => {
      clearTimeout(timer)
    })
    this.retryTimers = []
  }
}
