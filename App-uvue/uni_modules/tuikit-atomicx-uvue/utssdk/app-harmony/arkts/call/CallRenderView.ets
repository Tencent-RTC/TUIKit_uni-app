import { normalizeImageSource, parseStringMap, readScreenSizeVp, ScreenSizeVp } from './CallViewSupport'
import {
  CALL_BLUR_MASK_COLOR,
  CALL_BLUR_RADIUS,
  CallCellModel,
  CallParticipantCell,
  CallParticipantController,
  VOLUME_HIGH,
  VOLUME_LOW,
  VOLUME_MEDIUM,
  VOLUME_MUTE,
  VOLUME_PEAK
} from './callview/CallParticipantView'
import { calculateCallGridGeometry, CallGridCorners, CallGridGeometry, GRID_DEFAULT_INDEX } from './callview/CallGridGeometry'
import {
  CallDeviceState,
  CallMediaKind,
  CallMember,
  CallMemberStatus,
  CallNetQuality,
  CallSession,
  CallStateStore
} from './callview/CallStateStore'

const TAG = '[UTS-Harmony-CallRender]'
const LAYOUT_NONE: string = ''
const LAYOUT_FLOAT: string = 'Float'
const LAYOUT_GRID: string = 'Grid'
const GRID_GRADIENT_TOP: string = '#FF1D222A'
const GRID_GRADIENT_BOTTOM: string = '#FF0E0F13'
const GRID_TRANSITION_MS: number = 250
const ZOOM_POP_MS: number = 180
const ZOOM_POP_SCALE: number = 0.88
const ZOOM_POP_ALPHA: number = 0.6
const CELL_ENTER_SCALE: number = 0.5
const FRAME_DELAY_MS: number = 16
const CAPTION_TOP_TOLERANCE: number = 0.5
const FLOAT_SMALL_WIDTH: number = 120
const FLOAT_SMALL_HEIGHT: number = 180
const FLOAT_SMALL_MARGIN_TOP: number = 100
const FLOAT_SMALL_MARGIN_END: number = 20
const FLOAT_SMALL_RADIUS: number = 12
const FLOAT_AVATAR_SIZE: number = 100
const FLOAT_AVATAR_ROUND: number = 12
const FLOAT_AVATAR_GUIDE_RATIO: number = 0.3
const FLOAT_NAME_FONT_SIZE: number = 18
const FLOAT_NAME_HEIGHT: number = 24
const FLOAT_NAME_GAP: number = 8
const FLOAT_LARGE_AVATAR_RATIO: number = 0.3
const FLOAT_SMALL_AVATAR_RATIO: number = 0.64
const Z_BIG: number = 0
const Z_BACKGROUND: number = 1
const Z_INFO: number = 2
const Z_GRID_CELL: number = 2
const Z_SMALL: number = 3
const UNKNOWN_ONE_TO_ONE: number = -1

let floatViewReversed: boolean = false

@Observed
export class CallRenderHolder {
  cells: CallCellModel[] = []
  showGradient: boolean = false
  showBackground: boolean = false
  backgroundSource: string = ''
  showFloatInfo: boolean = false
  floatAvatarSource: string = ''
  floatName: string = ''
  floatInfoTop: number = 0
  onAppear: (context: UIContext) => void = (context: UIContext): void => {}
  onDisappear: () => void = (): void => {}
  onAreaChanged: (width: number, height: number, globalX: number, globalY: number) => void =
    (width: number, height: number, globalX: number, globalY: number): void => {}
  onTap: (x: number, y: number) => void = (x: number, y: number): void => {}
}

@Component
struct CallViewRenderer {
  @ObjectLink holder: CallRenderHolder

  aboutToAppear(): void {
    this.holder.onAppear(this.getUIContext())
  }

  aboutToDisappear(): void {
    this.holder.onDisappear()
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      if (this.holder.showGradient) {
        Column()
          .width('100%')
          .height('100%')
          .linearGradient({ angle: 180, colors: [[GRID_GRADIENT_TOP, 0.0], [GRID_GRADIENT_BOTTOM, 1.0]] })
          .hitTestBehavior(HitTestMode.None)
      }
      if (this.holder.showBackground) {
        Stack() {
          if (this.holder.backgroundSource.length > 0) {
            Image(normalizeImageSource(this.holder.backgroundSource))
              .width('100%')
              .height('100%')
              .objectFit(ImageFit.Cover)
              .blur(CALL_BLUR_RADIUS)
          }
          Column()
            .width('100%')
            .height('100%')
            .backgroundColor(CALL_BLUR_MASK_COLOR)
        }
        .width('100%')
        .height('100%')
        .clip(true)
        .zIndex(Z_BACKGROUND)
        .hitTestBehavior(HitTestMode.None)
      }
      ForEach(this.holder.cells, (cell: CallCellModel): void => {
        CallParticipantCell({ cell: cell })
      }, (cell: CallCellModel): string => cell.viewId)
      if (this.holder.showFloatInfo) {
        Column() {
          if (this.holder.floatAvatarSource.length > 0) {
            Image(normalizeImageSource(this.holder.floatAvatarSource))
              .width(FLOAT_AVATAR_SIZE)
              .height(FLOAT_AVATAR_SIZE)
              .objectFit(ImageFit.Cover)
              .borderRadius(FLOAT_AVATAR_ROUND)
              .clip(true)
          } else {
            Column()
              .width(FLOAT_AVATAR_SIZE)
              .height(FLOAT_AVATAR_SIZE)
          }
          Text(this.holder.floatName)
            .width('100%')
            .height(FLOAT_NAME_HEIGHT)
            .margin({ top: FLOAT_NAME_GAP })
            .fontSize(FLOAT_NAME_FONT_SIZE)
            .fontColor(Color.White)
            .textAlign(TextAlign.Center)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .width('100%')
        .alignItems(HorizontalAlign.Center)
        .position({ x: 0, y: this.holder.floatInfoTop })
        .zIndex(Z_INFO)
        .hitTestBehavior(HitTestMode.None)
      }
    }
    .width('100%')
    .height('100%')
    .clip(true)
    .onAreaChange((_oldArea: Area, area: Area): void => {
      this.holder.onAreaChanged(
        area.width as number,
        area.height as number,
        (area.globalPosition.x ?? 0) as number,
        (area.globalPosition.y ?? 0) as number)
    })
    .onClick((event: ClickEvent): void => {
      this.holder.onTap(event.x, event.y)
    })
  }
}

@Builder
export function buildCallRender(params: ESObject) {
  CallViewRenderer({ holder: params.holder as CallRenderHolder })
}

class CallLayoutContext {
  holder: CallRenderHolder
  animate: (duration: number, curve: Curve, change: () => void) => void
  onViewTap: () => void
  onCaptionTop: (top: number) => void

  constructor(holder: CallRenderHolder, animate: (duration: number, curve: Curve, change: () => void) => void,
    onViewTap: () => void, onCaptionTop: (top: number) => void) {
    this.holder = holder
    this.animate = animate
    this.onViewTap = onViewTap
    this.onCaptionTop = onCaptionTop
  }
}

class CallViewConfig {
  avatars: Map<string, string> = new Map<string, string>()
  waitingAnimation: string = ''
  volumeIcons: Map<string, string> = new Map<string, string>()
  networkIcons: Map<number, string> = new Map<number, string>()
}

class IdStatusPair {
  id: string
  status: CallMemberStatus

  constructor(id: string, status: CallMemberStatus) {
    this.id = id
    this.status = status
  }
}

function sameIds(a: string[], b: string[]): boolean {
  if (a.length !== b.length) {
    return false
  }
  for (let i = 0; i < a.length; i++) {
    if (a[i] !== b[i]) {
      return false
    }
  }
  return true
}

class CallGridController {
  private ctx: CallLayoutContext
  private config: CallViewConfig
  private store: CallStateStore = CallStateStore.shared()
  private screen: ScreenSizeVp = readScreenSizeVp()
  private participants: CallParticipantController[] = []
  private leaving: CallParticipantController[] = []
  private freshIds: Set<string> = new Set<string>()
  private firstSlotUserId: string = ''
  private focusedUserId: string = ''
  private showLargeViewIndex: number = GRID_DEFAULT_INDEX
  private geometry: CallGridGeometry = new CallGridGeometry()
  private lastCaptionTop: number = -1
  private width: number = 0
  private height: number = 0
  private participantsToken: number = -1
  private stopped: boolean = false

  constructor(ctx: CallLayoutContext, config: CallViewConfig) {
    this.ctx = ctx
    this.config = config
  }

  start(width: number, height: number): void {
    this.width = width
    this.height = height
    this.ctx.holder.showGradient = true
    this.ctx.holder.showFloatInfo = false
    this.setBackgroundBlur()
    this.participantsToken = this.store.allParticipants.observe((members: CallMember[]): void => {
      const pairs: IdStatusPair[] = members.length > 0
        ? members.map((member: CallMember): IdStatusPair => new IdStatusPair(member.id, member.status))
        : this.seedPairs()
      this.applyParticipantOrder(this.buildOrderedIds(pairs))
    })
  }

  stop(): void {
    this.stopped = true
    if (this.participantsToken >= 0) {
      this.store.allParticipants.remove(this.participantsToken)
      this.participantsToken = -1
    }
    this.allControllers().forEach((controller: CallParticipantController): void => {
      controller.dispose()
    })
  }

  allControllers(): CallParticipantController[] {
    return this.participants.concat(this.leaving)
  }

  getPipController(): XComponentController | null {
    for (let i = 0; i < this.participants.length; i++) {
      if (!this.participants[i].isSelf()) {
        return this.participants[i].getPipController()
      }
    }
    return this.participants.length > 0 ? this.participants[0].getPipController() : null
  }

  resize(width: number, height: number): void {
    this.width = width
    this.height = height
    this.relayout(false)
  }

  handleTap(x: number, y: number): void {
    for (let i = 0; i < this.participants.length && i < this.geometry.frames.length; i++) {
      if (this.geometry.frames[i].contains(x, y)) {
        this.handleTapOnParticipant(this.participants[i].getParticipantId())
        return
      }
    }
    this.ctx.onViewTap()
  }

  updateConfig(): void {
    this.participants.forEach((controller: CallParticipantController): void => {
      this.applyConfig(controller)
    })
    this.setBackgroundBlur()
  }

  private seedPairs(): IdStatusPair[] {
    const call = this.store.activeCall.value
    const ids: string[] = [call.inviterId].concat(call.inviteeIds)
    return ids.filter((id: string): boolean => id.length > 0)
      .map((id: string): IdStatusPair => new IdStatusPair(id, CallMemberStatus.Waiting))
  }

  private buildOrderedIds(pairs: IdStatusPair[]): string[] {
    const selfId = this.store.selfInfo.value.id
    const active: string[] = pairs.filter((pair: IdStatusPair): boolean => pair.status !== CallMemberStatus.None)
      .map((pair: IdStatusPair): string => pair.id)
    if (active.length === 0) {
      this.firstSlotUserId = ''
      this.focusedUserId = ''
      return []
    }
    if (this.firstSlotUserId.length > 0 && !active.includes(this.firstSlotUserId)) {
      this.firstSlotUserId = ''
    }
    if (this.focusedUserId.length > 0 && !active.includes(this.focusedUserId)) {
      this.focusedUserId = ''
    }
    if (this.firstSlotUserId.length > 0) {
      const first = this.firstSlotUserId
      return [first].concat(active.filter((id: string): boolean => id !== first))
    }
    let ordered: string[] = active
    if (selfId.length > 0 && active.includes(selfId)) {
      ordered = [selfId].concat(active.filter((id: string): boolean => id !== selfId))
    }
    this.firstSlotUserId = ordered.length > 0 ? ordered[0] : ''
    return ordered
  }

  private applyParticipantOrder(orderedIds: string[]): void {
    const currentIds = this.participants.map((controller: CallParticipantController): string =>
      controller.getParticipantId())
    if (sameIds(currentIds, orderedIds)) {
      return
    }
    const departing = this.participants.filter((controller: CallParticipantController): boolean =>
      !orderedIds.includes(controller.getParticipantId()))
    const reordered: CallParticipantController[] = []
    const created: CallParticipantController[] = []
    orderedIds.forEach((id: string): void => {
      const existing = this.participants.find((controller: CallParticipantController): boolean =>
        controller.getParticipantId() === id)
      if (existing !== undefined) {
        reordered.push(existing)
        return
      }
      const controller = this.createParticipant(id)
      reordered.push(controller)
      created.push(controller)
    })
    this.participants = reordered
    departing.forEach((controller: CallParticipantController): void => {
      this.animateOutAndRemove(controller)
    })
    this.syncHolderCells()
    this.syncFocusIndex(false, this.focusedUserId)
    this.relayout(true)
    created.forEach((controller: CallParticipantController): void => {
      this.animateIn(controller)
    })
  }

  private createParticipant(id: string): CallParticipantController {
    console.log(`${TAG} grid add participant=${id}`)
    const controller = new CallParticipantController(id)
    controller.setGridCell(true)
    controller.setAvatarLayout(true, -1, -1, 0)
    this.applyConfig(controller)
    controller.model.zIndex = Z_GRID_CELL
    controller.model.opacity = 0
    controller.model.scale = CELL_ENTER_SCALE
    controller.start()
    this.freshIds.add(controller.model.viewId)
    return controller
  }

  private applyConfig(controller: CallParticipantController): void {
    controller.setParticipantsAvatar(this.config.avatars)
    controller.setVolumeLevelIcons(this.config.volumeIcons)
    controller.setNetworkQualityIcons(this.config.networkIcons)
    controller.setWaitingAnimation(this.config.waitingAnimation)
  }

  private syncHolderCells(): void {
    this.ctx.holder.cells = this.allControllers().map((controller: CallParticipantController): CallCellModel =>
      controller.model)
  }

  private handleTapOnParticipant(id: string): void {
    const index = this.participants.findIndex((controller: CallParticipantController): boolean =>
      controller.getParticipantId() === id)
    if (index < 0) {
      return
    }
    const count = this.participants.length
    const previousFocused = this.focusedUserId
    if (count >= 2 && count <= 4) {
      if (index === 0) {
        this.focusedUserId = previousFocused === id ? '' : id
      } else {
        this.firstSlotUserId = id
        this.focusedUserId = id
        const mover = this.participants.splice(index, 1)[0]
        this.participants.unshift(mover)
        this.syncHolderCells()
      }
    } else {
      this.focusedUserId = previousFocused === id ? '' : id
    }
    this.syncFocusIndex(true, previousFocused)
  }

  private syncFocusIndex(animated: boolean, previousFocused: string): void {
    const focused = this.focusedUserId
    const targetIndex = this.participants.findIndex((controller: CallParticipantController): boolean =>
      controller.getParticipantId() === focused)
    const newIndex = targetIndex >= 0 ? targetIndex : GRID_DEFAULT_INDEX
    this.showLargeViewIndex = newIndex
    if (animated) {
      this.relayout(true)
    }
    if (targetIndex >= 0 && previousFocused !== focused) {
      this.playZoomPop(this.participants[targetIndex])
    }
  }

  private relayout(animated: boolean): void {
    if (this.stopped) {
      return
    }
    const geometry = calculateCallGridGeometry(this.width, this.height, this.screen.width, this.screen.height,
      this.participants.length, this.showLargeViewIndex)
    this.geometry = geometry
    const applyFrames = (onlyFresh: boolean): void => {
      this.participants.forEach((controller: CallParticipantController, index: number): void => {
        if (index >= geometry.frames.length) {
          return
        }
        const fresh = this.freshIds.has(controller.model.viewId)
        if (onlyFresh !== fresh) {
          return
        }
        const frame = geometry.frames[index]
        const corners: CallGridCorners = geometry.corners[index]
        controller.setFrame(frame.x, frame.y, frame.width, frame.height)
        controller.setCorners(corners.topLeft, corners.topRight, corners.bottomLeft, corners.bottomRight)
      })
    }
    applyFrames(true)
    if (geometry.frames.length > 0) {
      this.freshIds.clear()
    }
    if (animated) {
      this.ctx.animate(GRID_TRANSITION_MS, Curve.EaseInOut, (): void => {
        applyFrames(false)
      })
    } else {
      applyFrames(false)
    }
    if (this.width <= 0) {
      return
    }
    const top = geometry.captionTop
    if (Math.abs(top - this.lastCaptionTop) < CAPTION_TOP_TOLERANCE) {
      return
    }
    this.lastCaptionTop = top
    this.ctx.onCaptionTop(top)
  }

  private playZoomPop(controller: CallParticipantController): void {
    setTimeout((): void => {
      if (this.stopped || !this.participants.includes(controller)) {
        return
      }
      controller.model.scale = ZOOM_POP_SCALE
      controller.model.opacity = ZOOM_POP_ALPHA
      setTimeout((): void => {
        this.ctx.animate(ZOOM_POP_MS, Curve.EaseOut, (): void => {
          controller.model.scale = 1
          controller.model.opacity = 1
        })
      }, FRAME_DELAY_MS)
    }, 0)
  }

  private animateIn(controller: CallParticipantController): void {
    setTimeout((): void => {
      if (this.stopped) {
        return
      }
      this.ctx.animate(GRID_TRANSITION_MS, Curve.EaseInOut, (): void => {
        controller.model.opacity = 1
        controller.model.scale = 1
      })
    }, FRAME_DELAY_MS)
  }

  private animateOutAndRemove(controller: CallParticipantController): void {
    console.log(`${TAG} grid remove participant=${controller.getParticipantId()}`)
    this.leaving.push(controller)
    this.ctx.animate(GRID_TRANSITION_MS, Curve.EaseInOut, (): void => {
      controller.model.opacity = 0
      controller.model.scale = CELL_ENTER_SCALE
    })
    setTimeout((): void => {
      const index = this.leaving.indexOf(controller)
      if (index < 0) {
        return
      }
      this.leaving.splice(index, 1)
      controller.dispose()
      if (!this.stopped) {
        this.syncHolderCells()
      }
    }, GRID_TRANSITION_MS)
  }

  private setBackgroundBlur(): void {
    const selfInfo = this.store.selfInfo.value
    const injected = this.config.avatars.get(selfInfo.id) ?? ''
    this.ctx.holder.backgroundSource = injected.length > 0 ? injected : selfInfo.avatarURL
    this.ctx.holder.showBackground = true
  }
}

class CallFloatController {
  private ctx: CallLayoutContext
  private config: CallViewConfig
  private store: CallStateStore = CallStateStore.shared()
  private screen: ScreenSizeVp = readScreenSizeVp()
  private localView: CallParticipantController | null = null
  private remoteView: CallParticipantController | null = null
  private bigView: CallParticipantController | null = null
  private smallView: CallParticipantController | null = null
  private bigVisible: boolean = false
  private smallVisible: boolean = false
  private width: number = 0
  private height: number = 0
  private lastAvatarLayoutWidth: number = 0
  private cancellers: (() => void)[] = []

  constructor(ctx: CallLayoutContext, config: CallViewConfig) {
    this.ctx = ctx
    this.config = config
  }

  start(width: number, height: number): void {
    this.width = width
    this.height = height
    this.ctx.holder.showGradient = false
    this.ctx.holder.floatInfoTop = height * FLOAT_AVATAR_GUIDE_RATIO
    this.setParticipantViews()
    this.setParticipantViewContainerByMediaType()
    this.setBackground()
    this.registerObserver()
  }

  stop(): void {
    this.cancellers.forEach((cancel: () => void): void => {
      cancel()
    })
    this.cancellers = []
    this.allControllers().forEach((controller: CallParticipantController): void => {
      controller.dispose()
    })
  }

  allControllers(): CallParticipantController[] {
    const result: CallParticipantController[] = []
    if (this.localView !== null) {
      result.push(this.localView)
    }
    if (this.remoteView !== null) {
      result.push(this.remoteView)
    }
    return result
  }

  getPipController(): XComponentController | null {
    const target = this.remoteView !== null ? this.remoteView : this.bigView
    return target !== null ? target.getPipController() : null
  }

  resize(width: number, height: number): void {
    this.width = width
    this.height = height
    this.ctx.holder.floatInfoTop = height * FLOAT_AVATAR_GUIDE_RATIO
    this.applyLayout()
    if (width > 0 && Math.abs(width - this.lastAvatarLayoutWidth) > 0.5) {
      this.lastAvatarLayoutWidth = width
      this.updateParticipantAvatarLayout()
    }
  }

  handleTap(x: number, y: number): void {
    const smallX = this.width - FLOAT_SMALL_WIDTH - FLOAT_SMALL_MARGIN_END
    const inSmall = x >= smallX && x < smallX + FLOAT_SMALL_WIDTH
      && y >= FLOAT_SMALL_MARGIN_TOP && y < FLOAT_SMALL_MARGIN_TOP + FLOAT_SMALL_HEIGHT
    if (this.smallVisible && this.smallView !== null && inSmall) {
      this.switchVideoContainer()
      return
    }
    this.ctx.onViewTap()
  }

  updateConfig(): void {
    this.allControllers().forEach((controller: CallParticipantController): void => {
      controller.setParticipantsAvatar(this.config.avatars)
    })
    this.setBackground()
    const selfStatus = this.store.selfInfo.value.status
    const mediaType = this.store.activeCall.value.mediaType
    if (selfStatus === CallMemberStatus.Waiting) {
      this.updateUserInfoView(true)
      return
    }
    if (selfStatus === CallMemberStatus.Accept && mediaType === CallMediaKind.Audio) {
      this.updateUserInfoView(true)
    }
  }

  private registerObserver(): void {
    const selfToken = this.store.selfInfo.observe((selfInfo: CallMember): void => {
      if (this.store.activeCall.value.mediaType === CallMediaKind.Audio) {
        return
      }
      if (selfInfo.status === CallMemberStatus.Accept && !this.smallVisible) {
        this.updateUserInfoView(false)
        this.setupSmallVideoView(this.localView)
        this.setupBigVideoView(this.remoteView)
        this.ctx.holder.showBackground = false
      }
    })
    const cameraToken = this.store.cameraStatus.observe((status: CallDeviceState): void => {
      if (this.store.selfInfo.value.status === CallMemberStatus.Accept) {
        return
      }
      this.ctx.holder.showBackground = status === CallDeviceState.Off
    })
    const participantsToken = this.store.allParticipants.observe((members: CallMember[]): void => {
      const remoteId = this.remoteView?.getParticipantId() ?? ''
      members.forEach((member: CallMember): void => {
        if (member.id === remoteId) {
          this.ctx.holder.floatName = member.name
        }
      })
    })
    this.cancellers.push((): void => {
      this.store.selfInfo.remove(selfToken)
      this.store.cameraStatus.remove(cameraToken)
      this.store.allParticipants.remove(participantsToken)
    })
  }

  private setParticipantViews(): void {
    const selfId = this.store.selfInfo.value.id
    const activeCall = this.store.activeCall.value
    const inviteeId = activeCall.inviteeIds.length > 0 ? activeCall.inviteeIds[0] : ''
    const remoteMember = this.store.allParticipants.value.find((member: CallMember): boolean => member.id !== selfId)
    let remoteId = remoteMember !== undefined ? remoteMember.id : ''
    if (remoteId.length === 0) {
      remoteId = selfId === inviteeId ? activeCall.inviterId : (inviteeId.length > 0 ? inviteeId : activeCall.inviterId)
    }
    const local = new CallParticipantController(selfId)
    local.setParticipantsAvatar(this.config.avatars)
    local.start()
    this.localView = local
    const remote = new CallParticipantController(remoteId)
    remote.setParticipantsAvatar(this.config.avatars)
    remote.start()
    this.remoteView = remote
  }

  private setParticipantViewContainerByMediaType(): void {
    const mediaType = this.store.activeCall.value.mediaType
    const selfStatus = this.store.selfInfo.value.status
    if (mediaType === CallMediaKind.Audio) {
      this.updateUserInfoView(true)
      this.bigVisible = false
      this.smallVisible = false
      this.applyLayout()
      return
    }
    this.bigVisible = true
    if (selfStatus === CallMemberStatus.Waiting) {
      this.updateUserInfoView(true)
      this.smallVisible = false
      this.setupBigVideoView(this.localView)
    } else if (selfStatus === CallMemberStatus.Accept) {
      this.updateUserInfoView(false)
      this.smallVisible = true
      this.setupBigVideoView(this.remoteView)
      this.setupSmallVideoView(this.localView)
    }
    this.applyLayout()
  }

  private setupBigVideoView(view: CallParticipantController | null): void {
    if (view === null) {
      return
    }
    if (this.smallView === view) {
      this.smallView = null
    }
    this.bigView = view
    this.applyLayout()
    this.updateParticipantAvatarLayout()
  }

  private setupSmallVideoView(view: CallParticipantController | null): void {
    if (view === null) {
      return
    }
    if (this.bigView === view) {
      this.bigView = null
    }
    this.smallView = view
    this.smallVisible = true
    this.applyLayout()
    this.updateParticipantAvatarLayout()
  }

  private applyLayout(): void {
    const big = this.bigView
    if (big !== null) {
      big.setFrame(0, 0, this.width, this.height)
      big.setCorners(0, 0, 0, 0)
      big.model.zIndex = Z_BIG
      big.model.visible = this.bigVisible
    }
    const small = this.smallView
    if (small !== null) {
      small.setFrame(this.width - FLOAT_SMALL_WIDTH - FLOAT_SMALL_MARGIN_END, FLOAT_SMALL_MARGIN_TOP,
        FLOAT_SMALL_WIDTH, FLOAT_SMALL_HEIGHT)
      small.setCorners(FLOAT_SMALL_RADIUS, FLOAT_SMALL_RADIUS, FLOAT_SMALL_RADIUS, FLOAT_SMALL_RADIUS)
      small.model.zIndex = Z_SMALL
      small.model.visible = this.smallVisible
    }
    const cells: CallCellModel[] = this.allControllers()
      .filter((controller: CallParticipantController): boolean => controller === big || controller === small)
      .map((controller: CallParticipantController): CallCellModel => controller.model)
    const current = this.ctx.holder.cells.map((cell: CallCellModel): string => cell.viewId)
    const next = cells.map((cell: CallCellModel): string => cell.viewId)
    if (!sameIds(current, next)) {
      this.ctx.holder.cells = cells
    }
  }

  private updateParticipantAvatarLayout(): void {
    const selfStatus = this.store.selfInfo.value.status
    if (this.store.activeCall.value.mediaType !== CallMediaKind.Video || selfStatus === CallMemberStatus.None) {
      return
    }
    const selfIsLarge = selfStatus === CallMemberStatus.Waiting || floatViewReversed
    const availableWidth = this.width > 0 ? this.width : this.screen.width
    const largeSize = Math.round(availableWidth * FLOAT_LARGE_AVATAR_RATIO)
    const smallSize = Math.round(FLOAT_SMALL_WIDTH * FLOAT_SMALL_AVATAR_RATIO)
    const localSize = selfIsLarge ? largeSize : smallSize
    const remoteSize = selfIsLarge ? smallSize : largeSize
    this.localView?.setAvatarLayout(true, localSize, localSize, localSize / 2)
    this.remoteView?.setAvatarLayout(true, remoteSize, remoteSize, remoteSize / 2)
  }

  private switchVideoContainer(): void {
    if (this.store.selfInfo.value.status !== CallMemberStatus.Accept) {
      return
    }
    floatViewReversed = !floatViewReversed
    if (floatViewReversed) {
      this.setupSmallVideoView(this.remoteView)
      this.setupBigVideoView(this.localView)
    } else {
      this.setupSmallVideoView(this.localView)
      this.setupBigVideoView(this.remoteView)
    }
  }

  private updateUserInfoView(show: boolean): void {
    const isVideoWaiting = show && this.store.activeCall.value.mediaType === CallMediaKind.Video
      && this.store.selfInfo.value.status === CallMemberStatus.Waiting
    this.ctx.holder.showFloatInfo = isVideoWaiting ? false : show
    const remoteId = this.remoteView?.getParticipantId() ?? ''
    if (show && !isVideoWaiting && remoteId.length > 0) {
      const member = this.store.allParticipants.value.find((item: CallMember): boolean => item.id === remoteId)
      const injected = this.config.avatars.get(remoteId) ?? ''
      const url = member !== undefined ? member.avatarURL : ''
      this.ctx.holder.floatAvatarSource = injected.length > 0 ? injected : url
      this.ctx.holder.floatName = member !== undefined && member.name.length > 0 ? member.name : remoteId
    }
  }

  private setBackground(): void {
    const selfStatus = this.store.selfInfo.value.status
    const isCameraClose = this.store.cameraStatus.value === CallDeviceState.Off
    if (this.store.activeCall.value.mediaType === CallMediaKind.Video) {
      this.ctx.holder.showBackground = selfStatus === CallMemberStatus.Waiting && isCameraClose
    } else {
      this.ctx.holder.showBackground = true
    }
    const remoteId = this.remoteView?.getParticipantId() ?? ''
    if (remoteId.length === 0) {
      return
    }
    const member = this.store.allParticipants.value.find((item: CallMember): boolean => item.id === remoteId)
    const injected = this.config.avatars.get(remoteId) ?? ''
    const url = member !== undefined ? member.avatarURL : ''
    this.ctx.holder.backgroundSource = injected.length > 0 ? injected : url
  }
}

function parseLayoutTemplate(value: string): string {
  if (value === 'Float' || value === 'float' || value === 'Pip' || value === 'pip') {
    return LAYOUT_FLOAT
  }
  return LAYOUT_GRID
}

function parseVolumeLevelIcons(text: string): Map<string, string> {
  const result = new Map<string, string>()
  parseStringMap(text).forEach((path: string, key: string): void => {
    const level = key.toLowerCase()
    if (level === VOLUME_MUTE || level === VOLUME_LOW || level === VOLUME_MEDIUM || level === VOLUME_HIGH
      || level === VOLUME_PEAK) {
      result.set(level, path)
    }
  })
  return result
}

function parseNetworkQualityIcons(text: string): Map<number, string> {
  const result = new Map<number, string>()
  parseStringMap(text).forEach((path: string, key: string): void => {
    const normalized = key.toLowerCase().replace('_', '')
    if (normalized === 'unknown') {
      result.set(CallNetQuality.Unknown, path)
    } else if (normalized === 'excellent') {
      result.set(CallNetQuality.Excellent, path)
    } else if (normalized === 'good') {
      result.set(CallNetQuality.Good, path)
    } else if (normalized === 'poor') {
      result.set(CallNetQuality.Poor, path)
    } else if (normalized === 'bad') {
      result.set(CallNetQuality.Bad, path)
    } else if (normalized === 'verybad') {
      result.set(CallNetQuality.VeryBad, path)
    } else if (normalized === 'down') {
      result.set(CallNetQuality.Down, path)
    }
  })
  return result
}

export class CallRenderImpl {
  private holder: CallRenderHolder = new CallRenderHolder()
  private store: CallStateStore = CallStateStore.shared()
  private config: CallViewConfig = new CallViewConfig()
  private ctx: CallLayoutContext
  private uiContext: UIContext | null = null
  private disposed: boolean = false
  private initialized: boolean = false
  private currentLayout: string = LAYOUT_NONE
  private requestedTemplate: string = LAYOUT_NONE
  private templateToken: number = -1
  private templateObservedCallId: string = ''
  private templateWasOneToOne: number = UNKNOWN_ONE_TO_ONE
  private grid: CallGridController | null = null
  private float: CallFloatController | null = null
  private width: number = 0
  private height: number = 0
  private globalX: number = 0
  private globalY: number = 0
  private onViewTap: () => void = (): void => {}
  private onCaptionTopChanged: (top: number) => void = (top: number): void => {}

  constructor() {
    this.ctx = new CallLayoutContext(this.holder,
      (duration: number, curve: Curve, change: () => void): void => {
        this.animate(duration, curve, change)
      },
      (): void => {
        if (!this.disposed) {
          this.onViewTap()
        }
      },
      (top: number): void => {
        if (!this.disposed) {
          this.onCaptionTopChanged(top)
        }
      })
    this.holder.onAppear = (context: UIContext): void => {
      this.uiContext = context
      this.attach()
    }
    this.holder.onDisappear = (): void => {
      this.detach()
    }
    this.holder.onAreaChanged = (width: number, height: number, globalX: number, globalY: number): void => {
      this.handleAreaChanged(width, height, globalX, globalY)
    }
    this.holder.onTap = (x: number, y: number): void => {
      this.routeTap(x, y)
    }
  }

  getHolder(): CallRenderHolder {
    return this.holder
  }

  isDisposed(): boolean {
    return this.disposed
  }

  setCallbacks(onViewTap: () => void, onCaptionTopChanged: (top: number) => void): void {
    this.onViewTap = onViewTap
    this.onCaptionTopChanged = onCaptionTopChanged
  }

  getPipController(): XComponentController | null {
    if (this.grid !== null) {
      return this.grid.getPipController()
    }
    if (this.float !== null) {
      return this.float.getPipController()
    }
    return null
  }

  setLayoutTemplate(value: string): void {
    if (this.disposed) {
      return
    }
    const template = parseLayoutTemplate(value)
    console.log(`${TAG} setLayoutTemplate ${value} -> ${template}`)
    this.requestedTemplate = template
    if (this.initialized) {
      this.setLayoutTemplateInternal(template)
    } else {
      this.currentLayout = template
    }
  }

  setWaitingAnimation(path: string): void {
    this.config.waitingAnimation = path
    this.grid?.updateConfig()
  }

  setVolumeLevelIcons(text: string): void {
    this.config.volumeIcons = parseVolumeLevelIcons(text)
    this.grid?.updateConfig()
  }

  setNetworkQualityIcons(text: string): void {
    this.config.networkIcons = parseNetworkQualityIcons(text)
    this.grid?.updateConfig()
  }

  setParticipantAvatars(text: string): void {
    this.config.avatars = parseStringMap(text)
    this.grid?.updateConfig()
    this.float?.updateConfig()
  }

  dispatchTapAt(x: number, y: number): void {
    if (this.disposed) {
      return
    }
    const localX = x - this.globalX
    const localY = y - this.globalY
    if (localX < 0 || localY < 0 || localX > this.width || localY > this.height) {
      console.warn(`${TAG} dispatchTapAt out of bounds x=${localX} y=${localY}`)
      return
    }
    this.routeTap(localX, localY)
  }

  destroy(): void {
    if (this.disposed) {
      return
    }
    this.disposed = true
    this.detach()
    this.removeAllRenderViews(true)
  }

  private animate(duration: number, curve: Curve, change: () => void): void {
    const context = this.uiContext
    if (context === null || duration <= 0) {
      change()
      return
    }
    context.animateTo({ duration: duration, curve: curve }, change)
  }

  private attach(): void {
    if (this.disposed) {
      return
    }
    if (!this.initialized) {
      this.initView()
      this.initialized = true
    }
    this.subscribeTemplateSwitch()
  }

  private detach(): void {
    if (this.templateToken >= 0) {
      this.store.activeCall.remove(this.templateToken)
      this.templateToken = -1
    }
  }

  private handleAreaChanged(width: number, height: number, globalX: number, globalY: number): void {
    this.globalX = globalX
    this.globalY = globalY
    if (width === this.width && height === this.height) {
      return
    }
    this.width = width
    this.height = height
    this.grid?.resize(width, height)
    this.float?.resize(width, height)
  }

  private routeTap(x: number, y: number): void {
    if (this.disposed) {
      return
    }
    if (this.grid !== null) {
      this.grid.handleTap(x, y)
    } else if (this.float !== null) {
      this.float.handleTap(x, y)
    }
  }

  private isMultiCall(call: CallSession): boolean {
    return call.chatGroupId.length > 0 || call.inviteeIds.length > 1
  }

  private initView(): void {
    const call = this.store.activeCall.value
    console.log(`${TAG} initView inviter=${call.inviterId} invitees=${call.inviteeIds.length} media=${call.mediaType}`)
    this.mountLayout(this.isMultiCall(call) ? LAYOUT_GRID : LAYOUT_FLOAT)
  }

  private subscribeTemplateSwitch(): void {
    this.detach()
    this.templateToken = this.store.activeCall.observe((call: CallSession): void => {
      if (call.callId.length === 0) {
        floatViewReversed = false
        this.templateObservedCallId = ''
        this.templateWasOneToOne = UNKNOWN_ONE_TO_ONE
        return
      }
      if (this.templateObservedCallId !== call.callId) {
        this.templateObservedCallId = call.callId
        this.templateWasOneToOne = UNKNOWN_ONE_TO_ONE
      }
      const isOneToOne = !this.isMultiCall(call)
      const previous = this.templateWasOneToOne
      this.templateWasOneToOne = isOneToOne ? 1 : 0
      if (previous === UNKNOWN_ONE_TO_ONE) {
        if (isOneToOne && this.currentLayout === LAYOUT_GRID) {
          this.setLayoutTemplateInternal(LAYOUT_FLOAT)
        } else if (!isOneToOne && this.currentLayout === LAYOUT_FLOAT
          && this.store.selfInfo.value.status === CallMemberStatus.Accept) {
          this.setLayoutTemplateInternal(LAYOUT_GRID)
        }
        return
      }
      if ((previous === 1) !== isOneToOne) {
        if (isOneToOne && this.currentLayout === LAYOUT_GRID) {
          return
        }
        this.setLayoutTemplateInternal(isOneToOne ? LAYOUT_FLOAT : LAYOUT_GRID)
      }
    })
  }

  private setLayoutTemplateInternal(template: string): void {
    const isRinging = this.store.selfInfo.value.status === CallMemberStatus.Waiting
    if (template === LAYOUT_FLOAT && this.isMultiCall(this.store.activeCall.value) && !isRinging) {
      console.error(`${TAG} setLayoutTemplate fail. Float only supports a single invited participant.`)
      return
    }
    if (this.currentLayout === template && (this.grid !== null || this.float !== null)) {
      return
    }
    this.mountLayout(template)
  }

  private mountLayout(template: string): void {
    this.removeAllRenderViews(false)
    console.log(`${TAG} mount layout=${template}`)
    if (template === LAYOUT_GRID) {
      const grid = new CallGridController(this.ctx, this.config)
      this.grid = grid
      this.currentLayout = LAYOUT_GRID
      grid.start(this.width, this.height)
      return
    }
    const float = new CallFloatController(this.ctx, this.config)
    this.float = float
    this.currentLayout = LAYOUT_FLOAT
    float.start(this.width, this.height)
  }

  private removeAllRenderViews(releaseVideo: boolean): void {
    let controllers: CallParticipantController[] = []
    if (this.grid !== null) {
      controllers = controllers.concat(this.grid.allControllers())
      this.grid.stop()
      this.grid = null
    }
    if (this.float !== null) {
      controllers = controllers.concat(this.float.allControllers())
      this.float.stop()
      this.float = null
    }
    if (releaseVideo) {
      controllers.forEach((controller: CallParticipantController): void => {
        controller.releaseVideo()
      })
    }
    this.holder.cells = []
    this.holder.showBackground = false
    this.holder.showGradient = false
    this.holder.showFloatInfo = false
  }
}
