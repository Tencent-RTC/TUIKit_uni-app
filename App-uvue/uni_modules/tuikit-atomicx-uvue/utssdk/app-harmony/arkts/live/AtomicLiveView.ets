/**
 * AtomicLiveView —— 鸿蒙端直播渲染容器的业务实现
 *
 * 对应：
 *   Android: kotlin/live/AtomicLiveView.kt
 *   iOS:    swift/live/AtomicLiveView.swift
 *
 * 承载内容（和 Android/iOS 一一对应）：
 *   - AtomicPusher / AtomicPlayer 生命周期管理
 *   - PlayerListener / PusherListener 注册与回收
 *   - AtomicLiveView 创建（SDK 侧 ArkUI view）、holder 维护
 *   - ArkUI @Builder / @Component（鸿蒙独有：UI 必须 ArkTS 描述）
 *   - MinimalLiveViewAdapter（鸿蒙独有：对接 SDK 的 ViewChangeAdapter）
 *
 * 不在本文件：
 *   UTS 桥壳 `LiveCoreView` 留在 ../index.uts（鸿蒙 uni-app x 平台路径硬约束：
 *   UTS 必须持有 UniNativeViewElement 并通过 bindHarmonyWrappedBuilder 把
 *   ArkUI Builder 挂到原生视图层级；Android/iOS 的 NVLoad 模式鸿蒙不支持）。
 */

import {
  AtomicLiveController,
  AtomicLiveView as SdkAtomicLiveView,
  AtomicLiveViewChangeAdapter,
  AtomicLiveViewImpl,
  AtomicLiveViewType,
  UnitInfo,
  AtomicPlayer,
  AtomicPusher,
  PlayerListener,
  PlayerCode,
  PusherListener,
  PusherCode,
  EndedReason,
  KickedOutReason,
  PusherSummary,
} from '@tencentcloud/atomicxcore'
import { AtomicLiveControllerImpl } from '@tencentcloud/atomicxcore/src/main/ets/impl/view/live_view/AtomicLiveControllerImpl'
import { avSession } from '@kit.AVSessionKit'
import { common } from '@kit.AbilityKit'
import { BusinessError } from '@kit.BasicServicesKit'

const TAG = '[UTS-Harmony-Bridge]'
export const VIEW_TYPE_PLAY = 'PLAY_VIEW'
export const VIEW_TYPE_PUSH = 'PUSH_VIEW'

// ================= ArkUI Builder / Component =================

class MinimalLiveViewAdapter extends AtomicLiveViewChangeAdapter {
  onCreateUnitView(unitInfo: UnitInfo): WrappedBuilder<[UnitInfo]> | undefined {
    return undefined
  }
  onUpdateUnitView(unitInfo: UnitInfo): void {}
  onVideoViewFrameChanged(left: number, top: number, right: number, bottom: number): void {}
  onVolumeChanged(unitInfo: UnitInfo, volume: number): void {}
}

/**
 * @Observed 容器：ArkUI @ObjectLink 要求源头是 @Observed class。
 * 作为 UTS 侧桥壳 ↔ ArkUI Renderer 之间传递 SdkAtomicLiveView 的持有者。
 */
@Observed
export class AtomicLiveViewHolder {
  view: SdkAtomicLiveView | null = null
}

@Component
struct AtomicLiveViewRenderer {
  @ObjectLink holder: AtomicLiveViewHolder

  aboutToAppear(): void {
    console.log(`${TAG} AtomicLiveViewRenderer aboutToAppear view=${this.holder.view != null}`)
  }

  aboutToDisappear(): void {
    console.log(`${TAG} AtomicLiveViewRenderer aboutToDisappear`)
  }

  build() {
    Stack() {
      if (this.holder.view != null) {
        AtomicLiveViewImpl({ view: this.holder.view })
          .backgroundColor(Color.Transparent)
      }
    }
    .width('100%')
    .height('100%')
  }
}

/**
 * 导出的 @Builder：UTS 侧通过 `wrapBuilder(buildAtomicLiveView)` 挂到 ArkUI 节点。
 */
@Builder
export function buildAtomicLiveView(params: ESObject) {
  AtomicLiveViewRenderer({ holder: params.holder as AtomicLiveViewHolder })
}

function createSdkLiveView(isPush: boolean): SdkAtomicLiveView {
  const type: AtomicLiveViewType = isPush ? AtomicLiveViewType.pushView : AtomicLiveViewType.playView
  const controller = AtomicLiveController.create(type)
  controller.setViewChangeAdapter(new MinimalLiveViewAdapter())
  return new SdkAtomicLiveView(controller)
}

const AV_SESSION_TAG = 'tuilivekit'

let liveAVSession: avSession.AVSession | undefined = undefined
let avSessionRefCount: number = 0
let avSessionPending: boolean = false

function acquireLiveAVSession(context: common.Context | undefined): boolean {
  if (context == undefined) {
    console.error(`${TAG} avSession skipped: context unavailable`)
    return false
  }
  avSessionRefCount++
  if (liveAVSession !== undefined || avSessionPending) return true
  avSessionPending = true
  avSession.createAVSession(context, AV_SESSION_TAG, 'video')
    .then((session: avSession.AVSession): Promise<void> => {
      avSessionPending = false
      if (avSessionRefCount <= 0) {
        return session.destroy()
      }
      liveAVSession = session
      return session.activate().then((): void => {
        console.info(`${TAG} avSession activated`)
      })
    })
    .catch((e: BusinessError): void => {
      avSessionPending = false
      console.error(`${TAG} avSession activate failed: code=${e.code}, message=${e.message}`)
    })
  return true
}

function releaseLiveAVSession(): void {
  if (avSessionRefCount > 0) avSessionRefCount--
  if (avSessionRefCount > 0) return
  const session = liveAVSession
  liveAVSession = undefined
  if (session === undefined) return
  session.deactivate()
    .then((): Promise<void> => session.destroy())
    .catch((e: BusinessError): void => {
      console.error(`${TAG} avSession release failed: code=${e.code}, message=${e.message}`)
    })
}

// ================= 业务类（对标 Android kotlin/live/AtomicLiveView.kt） =================

/**
 * 直播渲染容器的 ArkTS 侧业务：Pusher/Player 生命周期、Listener、view holder。
 * 不含 UTS 侧 UniNativeViewElement 相关逻辑——那部分在 ../index.uts::LiveCoreView 桥壳中。
 */
export class AtomicLiveView {
  private holder: AtomicLiveViewHolder = new AtomicLiveViewHolder()
  private liveView: SdkAtomicLiveView | null = null
  private player: AtomicPlayer | null = null
  private playerListener: PlayerListener | null = null
  private pusherListener: PusherListener | null = null
  private boundViewType: string = ''
  private playingLiveID: string = ''
  private disposed: boolean = false
  private avSessionHeld: boolean = false
  private contextProvider: () => common.Context | undefined

  constructor(contextProvider: () => common.Context | undefined) {
    this.contextProvider = contextProvider
  }

  getHolder(): AtomicLiveViewHolder {
    return this.holder
  }

  isDisposed(): boolean {
    return this.disposed
  }

  /**
   * 切换视图类型（PLAY/PUSH）。
   * @returns true 表示本次调用从"无 view"切到"有 view"，桥壳需要首次 bind BuilderNode
   */
  prepareView(viewType: string): boolean {
    if (this.disposed) return false
    if (viewType == this.boundViewType) return false
    this.stopCurrent()
    const isPush: boolean = viewType == VIEW_TYPE_PUSH
    this.liveView = createSdkLiveView(isPush)
    this.holder.view = this.liveView
    const wasEmpty: boolean = this.boundViewType.length == 0
    this.boundViewType = viewType
    console.log(`${TAG} AtomicLiveView.prepareView viewType=${viewType} wasEmpty=${wasEmpty}`)
    return wasEmpty
  }

  /**
   * 推流：绑定 pusher view + listener
   */
  bindPusher(): void {
    if (this.disposed || this.liveView == null) return
    AtomicPusher.shared().setView(this.liveView!)
    if (this.pusherListener == null) {
      this.pusherListener = new PusherListener(
        (code: PusherCode, message: string) => {
          console.error(`${TAG} pusherError code=${code} message=${message}`)
        },
        (reason: EndedReason, summary: PusherSummary | undefined) => {
          console.warn(`${TAG} pusher liveEnded reason=${reason}`)
        },
        (reason: KickedOutReason, message: string) => {
          console.warn(`${TAG} pusher kickedOut reason=${reason} message=${message}`)
        }
      )
      AtomicPusher.shared().addListener(this.pusherListener!)
    }
    console.log(`${TAG} AtomicLiveView bindPusher done`)
  }

  bindLiveID(liveID: string): void {
    if (this.disposed || this.liveView == null || liveID.length == 0) return
    const controller = this.liveView!.controller as AtomicLiveControllerImpl
    controller.setLiveID(liveID)
    console.log(`${TAG} AtomicLiveView bindLiveID liveID=${liveID} generation=${controller.getLayoutGeneration()}`)
  }

  /**
   * 拉流：切换 liveID
   */
  startPlay(liveID: string): void {
    if (this.disposed || this.liveView == null) return
    if (liveID.length == 0 || liveID == this.playingLiveID) return
    if (!this.avSessionHeld) {
      this.avSessionHeld = acquireLiveAVSession(this.contextProvider())
    }
    if (this.player == null) {
      this.player = new AtomicPlayer()
      this.player!.setView(this.liveView!)
      this.playerListener = new PlayerListener(
        (data: Uint8Array) => {},
        (code: PlayerCode, message: string) => {
          console.error(`${TAG} playerError code=${code} message=${message}`)
        },
        (reason: EndedReason) => {
          console.warn(`${TAG} player liveEnded reason=${reason}`)
        },
        (reason: KickedOutReason, message: string) => {
          console.warn(`${TAG} player kickedOut reason=${reason} message=${message}`)
        }
      )
      this.player!.addListener(this.playerListener!)
    }
    if (this.playingLiveID.length > 0) {
      this.player!.stopPlay()
      try { this.player!.leaveChannel() } catch (e) {}
    }
    const url: string = 'livekit://liveid=' + liveID
    this.player!.startPlay(url)
    this.player!.joinChannel(liveID).then(() => {
      console.log(`${TAG} AtomicLiveView joinChannel success liveID=${liveID}`)
    }).catch((err: ESObject) => {
      console.error(`${TAG} AtomicLiveView joinChannel error liveID=${liveID}:`, JSON.stringify(err))
    })
    this.playingLiveID = liveID
    console.log(`${TAG} AtomicLiveView startPlay url=${url}`)
  }

  private stopCurrent(): void {
    if (this.player != null) {
      try {
        if (this.playerListener != null) {
          this.player!.removeListener(this.playerListener!)
        }
      } catch (e) {}
      try {
        this.player!.stopPlay()
      } catch (e) {}
      this.player = null
      this.playerListener = null
    }
    if (this.pusherListener != null) {
      try {
        AtomicPusher.shared().removeListener(this.pusherListener!)
      } catch (e) {}
      this.pusherListener = null
    }
    this.playingLiveID = ''
    if (this.avSessionHeld) {
      this.avSessionHeld = false
      releaseLiveAVSession()
    }
  }

  destroy(): void {
    if (this.disposed) return
    this.disposed = true
    this.stopCurrent()
    this.holder.view = null
    this.liveView = null
    console.log(`${TAG} AtomicLiveView destroyed`)
  }
}
