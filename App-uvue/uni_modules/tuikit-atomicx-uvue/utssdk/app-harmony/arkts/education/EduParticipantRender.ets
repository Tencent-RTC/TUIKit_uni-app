/**
 * EduParticipantRender —— 鸿蒙端教育成员流渲染的业务实现
 *
 * 对应：
 *   Android: kotlin/education/EduParticipantRenderView.kt
 *   iOS:     swift/education/EduParticipantRenderView.swift
 *
 * 行为与两端一致：
 *   - UI 层把成员字段（userID / userName / avatarURL / nameCard / hasStream）和渲染参数
 *     （streamType / fillMode / active / cornerRadius）下传，这里不再订阅引擎查成员列表
 *   - 没有 userID 或没有流时不创建渲染器
 *
 * 鸿蒙特有约束（对应 SDK 里 api/view/room/RoomParticipantView.ets）：
 *   RoomParticipantView 用 RoomStore.shared().state.currentRoom 取房间号，读不到就不绑定。
 *   RoomStoreImpl 是懒加载单例且只订阅推送、不查询初始状态，登录后首次进入房间时它可能是在
 *   joinRoom 之后才创建的，错过了引擎推送的 currentRoom。所以创建控制器前先校验，缺失就用
 *   已知的 roomID 补一个最小的 RoomInfo，之后引擎推送的完整信息会覆盖它。
 *
 *   RoomParticipantView 只在三种时机调用 RoomModule.bindView：XComponent 加载完成、
 *   RoomStore.currentRoom 变化、以及 controller 的 onUpdate。而 onUpdate 要到它自己
 *   aboutToAppear 才注册。因此如果控制器的 setActive/updateParticipant 发生在视图组合之前，
 *   那次状态变化会被丢掉，剩下的唯一机会就是 XComponent 加载完成的瞬间。
 *   为了不依赖这个时序，控制器就绪后再重试若干次 updateParticipant —— 它每次都无条件触发
 *   onUpdate，等于让视图重新算一次绑定条件。
 */

import {
  DeviceStatus,
  FillMode,
  RoomInfo,
  RoomParticipant,
  RoomParticipantController,
  RoomParticipantView,
  RoomState,
  RoomStore,
  VideoStreamType,
} from '@tencentcloud/atomicxcore'

const TAG = '[UTS-Harmony-Edu]'
const STREAM_TYPE_SCREEN = 1
const FILL_MODE_FIT = 1
const REBIND_DELAYS: number[] = [100, 300, 600, 1200, 2000, 3000, 5000]

// ================= ArkUI Builder / Component =================

/**
 * @Observed 容器：controller 变化由 @ObjectLink 驱动 UI 重新组合（ArkUI 文档行为）。
 */
@Observed
export class EduParticipantHolder {
  controller: RoomParticipantController | null = null
  cornerRadius: number = 0
  ready: boolean = false
}

@Component
struct EduParticipantRenderer {
  @ObjectLink holder: EduParticipantHolder

  aboutToAppear(): void {
    this.holder.ready = true
    console.log(`${TAG} renderer appear controller=${this.holder.controller != null}`)
  }

  aboutToDisappear(): void {
    this.holder.ready = false
    console.log(`${TAG} renderer disappear`)
  }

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
 * 导出的 @Builder：UTS 侧通过 `wrapBuilder(buildEduParticipant)` 挂到 ArkUI 节点。
 */
@Builder
export function buildEduParticipant(params: ESObject) {
  EduParticipantRenderer({ holder: params.holder as EduParticipantHolder })
}

// ================= 业务类（对标 Android kotlin/education/EduParticipantRenderView.kt） =================

export class EduParticipantRender {
  private holder: EduParticipantHolder = new EduParticipantHolder()
  private controller: RoomParticipantController | null = null
  private retryTimers: number[] = []
  private profileKey: string = ''
  private roomID: string = ''
  private userID: string = ''
  private userName: string = ''
  private avatarURL: string = ''
  private nameCard: string = ''
  private hasStream: boolean = false
  private streamType: VideoStreamType = VideoStreamType.camera
  private fillMode: FillMode = FillMode.fill
  private active: boolean = false
  private rendered: boolean = false
  private disposed: boolean = false

  getHolder(): EduParticipantHolder {
    return this.holder
  }

  isDisposed(): boolean {
    return this.disposed
  }

  update(
    roomID: string,
    userID: string,
    userName: string,
    avatarURL: string,
    nameCard: string,
    hasStream: boolean,
    streamType: number,
    fillMode: number,
    active: boolean,
    cornerRadius: number
  ): void {
    if (this.disposed) return
    const nextStreamType: VideoStreamType =
      streamType == STREAM_TYPE_SCREEN ? VideoStreamType.screen : VideoStreamType.camera
    const nextFillMode: FillMode = fillMode == FILL_MODE_FIT ? FillMode.fit : FillMode.fill

    this.roomID = roomID
    this.userID = userID
    this.userName = userName
    this.avatarURL = avatarURL
    this.nameCard = nameCard
    this.hasStream = hasStream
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
      const profile: string = `${this.userName}|${this.avatarURL}|${this.nameCard}|${this.hasStream}|${this.streamType}`
      if (profile != this.profileKey) {
        this.profileKey = profile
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
    const current: RoomParticipantController | null = this.controller
    if (current != null) {
      try {
        current.setActive(false)
      } catch (e) {}
      this.controller = null
    }
    this.holder.controller = null
    console.log(`${TAG} EduParticipantRender destroyed`)
  }

  private shouldRender(): boolean {
    return this.active && this.userID.length > 0 && this.hasStream
  }

  /**
   * RoomParticipantController 的 create / updateParticipant 只接受完整的 RoomParticipant，
   * 这里用 UI 层下传的字段拼出渲染所需的最小对象。
   */
  private buildParticipant(): RoomParticipant {
    const participant: RoomParticipant = new RoomParticipant()
    participant.userID = this.userID
    participant.userName = this.userName
    participant.avatarURL = this.avatarURL
    participant.nameCard = this.nameCard
    const status: DeviceStatus = this.hasStream ? DeviceStatus.on : DeviceStatus.off
    if (this.streamType == VideoStreamType.screen) {
      participant.screenShareStatus = status
    } else {
      participant.cameraStatus = status
    }
    return participant
  }

  /**
   * 只在还没有控制器、且确实有流可渲染时创建。控制器写入 holder 后由 @ObjectLink 驱动视图组合。
   */
  private ensureController(): void {
    if (this.controller != null) return
    if (this.userID.length == 0 || !this.hasStream) return
    this.seedCurrentRoom()
    try {
      const created: RoomParticipantController =
        RoomParticipantController.create(this.streamType, this.buildParticipant())
      created.setFillMode(this.fillMode)
      created.setActive(this.shouldRender())
      this.profileKey = `${this.userName}|${this.avatarURL}|${this.nameCard}|${this.hasStream}|${this.streamType}`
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
   * 有流之后按固定间隔重试若干次。每次 updateParticipant 都会触发 RoomParticipantView.onUpdate ->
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
