import { EngineBridge } from '@tencentcloud/atomicxcore'
import { TUIVideoView } from '../../common/TUIVideoView'
import { normalizeImageSource, readScreenSizeVp } from '../CallViewSupport'
import {
  CallDeviceState,
  CallMediaKind,
  CallMember,
  CallMemberStatus,
  CallNetQuality,
  CallObservable,
  CallSession,
  CallStateStore
} from './CallStateStore'

const TAG = '[UTS-Harmony-CallParticipant]'
const API_OPEN_LOCAL_CAMERA: string = 'DeviceModule.openLocalCamera'
const API_START_REMOTE_VIEW: string = 'CallModule.startRemoteView'
const API_STOP_REMOTE_VIEW: string = 'CallModule.stopRemoteView'
const VIEW_ID_PREFIX: string = 'call_view_'
const MIN_VOLUME: number = 10
const NAME_FONT_SIZE: number = 11
const NAME_MAX_HEIGHT: number = 20
const NAME_SHADOW_COLOR: string = '#A6000000'
const BOTTOM_MARGIN: number = 8
const MIC_SIZE: number = 13
const ICON_GAP: number = 5
const NETWORK_GAP: number = 4
const NETWORK_SIZE: number = 24
const LOADING_CONTENT_WIDTH: number = 50
const LOADING_WIDTH: number = LOADING_CONTENT_WIDTH * 200 / 152
const LOADING_HEIGHT: number = LOADING_WIDTH * 80 / 200
const NAME_LARGE_RATIO: number = 200 / 375
const GRID_CELL_COLOR: string = '#0FFFFFFF'

export const CALL_BLUR_RADIUS: number = 40
export const CALL_BLUR_MASK_COLOR: string = '#8022262E'
export const VOLUME_MUTE: string = 'mute'
export const VOLUME_LOW: string = 'low'
export const VOLUME_MEDIUM: string = 'medium'
export const VOLUME_HIGH: string = 'high'
export const VOLUME_PEAK: string = 'peak'

interface OpenCameraParams {
  isFront: boolean
  view: string
}

interface RemoteViewParams {
  userId: string
  view: string
  streamType: number
}

let viewSeq: number = 0
const remoteBindings: Map<string, Set<string>> = new Map<string, Set<string>>()
const pipControllers: Map<string, XComponentController> = new Map<string, XComponentController>()

// XComponentController 不能放进 @Observed 模型（会被观察代理包装），按 viewId 单独持有，
// 画中画需要拿到当前主画面的 controller。
export function pipControllerFor(viewId: string): XComponentController {
  const existing = pipControllers.get(viewId)
  if (existing !== undefined) {
    return existing
  }
  const created = new XComponentController()
  pipControllers.set(viewId, created)
  return created
}

function callEngine(api: string, params: string): void {
  EngineBridge.call(api, params, '')
    .catch((err: object | null): void => {
      console.error(`${TAG} ${api} rejected`, JSON.stringify(err))
    })
}

function openLocalCamera(viewId: string, isFront: boolean): void {
  const params: OpenCameraParams = { isFront: isFront, view: viewId }
  callEngine(API_OPEN_LOCAL_CAMERA, JSON.stringify(params))
}

function bindRemoteView(userId: string, viewId: string): void {
  const views = remoteBindings.get(userId) ?? new Set<string>()
  views.add(viewId)
  remoteBindings.set(userId, views)
  const params: RemoteViewParams = { userId: userId, view: viewId, streamType: 0 }
  console.log(`${TAG} startRemoteView user=${userId} view=${viewId}`)
  callEngine(API_START_REMOTE_VIEW, JSON.stringify(params))
}

function releaseRemoteView(userId: string, viewId: string): void {
  const views = remoteBindings.get(userId)
  if (views !== undefined) {
    views.delete(viewId)
    if (views.size > 0) {
      return
    }
    remoteBindings.delete(userId)
  }
  const params: RemoteViewParams = { userId: userId, view: viewId, streamType: 0 }
  console.log(`${TAG} stopRemoteView user=${userId} view=${viewId}`)
  callEngine(API_STOP_REMOTE_VIEW, JSON.stringify(params))
}

@Observed
export class CallCellModel {
  userId: string = ''
  viewId: string = ''
  x: number = 0
  y: number = 0
  width: number = 0
  height: number = 0
  radiusTopLeft: number = 0
  radiusTopRight: number = 0
  radiusBottomLeft: number = 0
  radiusBottomRight: number = 0
  zIndex: number = 0
  scale: number = 1
  opacity: number = 1
  visible: boolean = true
  gridCell: boolean = false
  videoVisible: boolean = false
  showAvatar: boolean = false
  avatarSource: string = ''
  avatarWidth: number = -1
  avatarHeight: number = -1
  avatarRound: number = 0
  showBackground: boolean = false
  backgroundSource: string = ''
  showLoading: boolean = false
  loadingSource: string = ''
  name: string = ''
  showName: boolean = false
  micIcon: string = ''
  networkIcon: string = ''
  onViewReady: (viewId: string) => void = (viewId: string): void => {}
  onViewReleased: (viewId: string) => void = (viewId: string): void => {}
}

export class CallParticipantController {
  readonly model: CallCellModel = new CallCellModel()
  private participant: CallMember = new CallMember()
  private store: CallStateStore = CallStateStore.shared()
  private screenWidth: number = readScreenSizeVp().width
  private isShowAvatar: boolean = true
  private isGridCell: boolean = false
  private avatarWidth: number = -1
  private avatarHeight: number = -1
  private avatarRound: number = 0
  private waitingAnimationPath: string = ''
  private volumeIcons: Map<string, string> = new Map<string, string>()
  private networkIcons: Map<number, string> = new Map<number, string>()
  private injectedAvatarPath: string = ''
  private currentVolume: number = 0
  private currentNetworkQuality: number = CallNetQuality.Unknown
  private cancellers: (() => void)[] = []
  private observing: boolean = false
  private viewReady: boolean = false
  private boundViewId: string = ''
  private localViewId: string = ''

  constructor(participantId: string) {
    viewSeq = viewSeq + 1
    this.participant.id = participantId
    this.model.userId = participantId
    this.model.viewId = `${VIEW_ID_PREFIX}${participantId}_${viewSeq}`
    this.model.onViewReady = (viewId: string): void => {
      this.handleViewReady(viewId)
    }
    this.model.onViewReleased = (viewId: string): void => {
      this.handleViewReleased(viewId)
    }
  }

  getParticipantId(): string {
    return this.participant.id
  }

  isSelf(): boolean {
    return this.isLoginUser()
  }

  getPipController(): XComponentController {
    return pipControllerFor(this.model.viewId)
  }

  start(): void {
    if (this.observing) {
      return
    }
    this.observing = true
    if (this.isLoginUser()) {
      this.participant.isCameraOpened = this.store.cameraStatus.value === CallDeviceState.On
      this.participant.isMicrophoneOpened = this.store.microphoneStatus.value === CallDeviceState.On
    }
    this.refreshNameText()
    this.registerObserver()
    this.updateVideoView()
    this.updateAudioInputIcon(this.currentVolume)
    this.updateNetworkQualityIcon(this.currentNetworkQuality)
  }

  dispose(): void {
    this.observing = false
    this.cancellers.forEach((cancel: () => void): void => {
      cancel()
    })
    this.cancellers = []
    pipControllers.delete(this.model.viewId)
  }

  releaseVideo(): void {
    if (this.boundViewId.length > 0) {
      this.handleViewReleased(this.boundViewId)
    }
  }

  setFrame(x: number, y: number, width: number, height: number): void {
    const widthChanged = width !== this.model.width
    this.model.x = x
    this.model.y = y
    this.model.width = width
    this.model.height = height
    if (widthChanged) {
      this.updateNameVisibility()
    }
  }

  setCorners(topLeft: number, topRight: number, bottomLeft: number, bottomRight: number): void {
    this.model.radiusTopLeft = topLeft
    this.model.radiusTopRight = topRight
    this.model.radiusBottomLeft = bottomLeft
    this.model.radiusBottomRight = bottomRight
  }

  setGridCell(gridCell: boolean): void {
    this.isGridCell = gridCell
    this.model.gridCell = gridCell
    this.updateVideoView()
    this.updateAudioInputIcon(this.currentVolume)
    this.updateNetworkQualityIcon(this.currentNetworkQuality)
  }

  setAvatarLayout(isShow: boolean, width: number, height: number, round: number): void {
    this.isShowAvatar = isShow
    this.avatarWidth = width
    this.avatarHeight = height
    this.avatarRound = round
    this.updateUserAvatarView()
  }

  setParticipantsAvatar(avatars: Map<string, string>): void {
    this.injectedAvatarPath = avatars.get(this.participant.id) ?? ''
    this.updateUserAvatarView()
    this.updateBackground()
  }

  setWaitingAnimation(path: string): void {
    this.waitingAnimationPath = path
    this.updateLoadingView()
  }

  setVolumeLevelIcons(icons: Map<string, string>): void {
    this.volumeIcons = icons
    this.updateAudioInputIcon(this.currentVolume)
  }

  setNetworkQualityIcons(icons: Map<number, string>): void {
    this.networkIcons = icons
    this.updateNetworkQualityIcon(this.currentNetworkQuality)
  }

  private observe<T>(observable: CallObservable<T>, handler: (value: T) => void): void {
    const token = observable.observe(handler)
    this.cancellers.push((): void => {
      observable.remove(token)
    })
  }

  private registerObserver(): void {
    if (this.isLoginUser()) {
      this.observe<CallMember>(this.store.selfInfo, (selfInfo: CallMember): void => {
        this.participant.status = selfInfo.status
        this.participant.name = selfInfo.name
        this.participant.avatarURL = selfInfo.avatarURL
        this.refreshNameText()
        this.updateVideoView()
      })
      this.observe<CallDeviceState>(this.store.cameraStatus, (status: CallDeviceState): void => {
        this.participant.isCameraOpened = status === CallDeviceState.On
        this.updateVideoView()
        if (status === CallDeviceState.On && this.localViewId.length > 0) {
          openLocalCamera(this.localViewId, this.store.isFrontCamera.value)
        }
      })
      this.observe<CallDeviceState>(this.store.microphoneStatus, (status: CallDeviceState): void => {
        this.participant.isMicrophoneOpened = status === CallDeviceState.On
        this.updateAudioInputIcon(this.currentVolume)
      })
    } else {
      this.observe<CallMember[]>(this.store.allParticipants, (participants: CallMember[]): void => {
        participants.forEach((target: CallMember): void => {
          if (target.id !== this.participant.id) {
            return
          }
          this.updateParticipantInfo(target)
          this.refreshNameText()
          this.updateVideoView()
          this.updateAudioInputIcon(this.currentVolume)
        })
      })
    }
    this.observe<CallMember>(this.store.selfInfo, (): void => {
      this.updateNameVisibility()
      this.tryBindVideo()
    })
    this.observe<CallSession>(this.store.activeCall, (): void => {
      this.updateNameVisibility()
    })
    this.observe<Map<string, number>>(this.store.speakerVolumes, (volumes: Map<string, number>): void => {
      this.currentVolume = volumes.get(this.participant.id) ?? 0
      this.updateAudioInputIcon(this.currentVolume)
    })
    this.observe<Map<string, number>>(this.store.networkQualities, (qualities: Map<string, number>): void => {
      this.currentNetworkQuality = qualities.get(this.participant.id) ?? CallNetQuality.Unknown
      this.updateNetworkQualityIcon(this.currentNetworkQuality)
    })
  }

  private updateParticipantInfo(info: CallMember): void {
    this.participant.status = info.status
    this.participant.name = info.name
    this.participant.avatarURL = info.avatarURL
    this.participant.isCameraOpened = info.isCameraOpened
    this.participant.isMicrophoneOpened = info.isMicrophoneOpened
  }

  private handleViewReady(viewId: string): void {
    if (viewId !== this.model.viewId) {
      return
    }
    this.viewReady = true
    this.tryBindVideo()
  }

  private handleViewReleased(viewId: string): void {
    if (viewId === this.model.viewId) {
      this.viewReady = false
    }
    if (this.boundViewId !== viewId || viewId.length === 0) {
      return
    }
    this.boundViewId = ''
    if (this.localViewId === viewId) {
      this.localViewId = ''
      return
    }
    releaseRemoteView(this.participant.id, viewId)
  }

  private tryBindVideo(): void {
    if (!this.viewReady || this.boundViewId.length > 0) {
      return
    }
    const selfId = this.store.selfInfo.value.id
    if (selfId.length === 0) {
      return
    }
    const viewId = this.model.viewId
    this.boundViewId = viewId
    if (selfId === this.participant.id) {
      this.localViewId = viewId
      this.participant.isCameraOpened = this.store.cameraStatus.value === CallDeviceState.On
      this.participant.isMicrophoneOpened = this.store.microphoneStatus.value === CallDeviceState.On
      if (this.participant.isCameraOpened) {
        openLocalCamera(viewId, this.store.isFrontCamera.value)
      }
      this.updateVideoView()
      return
    }
    bindRemoteView(this.participant.id, viewId)
  }

  private isLoginUser(): boolean {
    return this.store.selfInfo.value.id === this.participant.id
  }

  private isVideoVisible(): boolean {
    const isSelf = this.isLoginUser()
    const cameraOn = isSelf ? this.store.cameraStatus.value === CallDeviceState.On : this.participant.isCameraOpened
    return cameraOn && (isSelf || this.participant.status === CallMemberStatus.Accept)
  }

  private updateVideoView(): void {
    this.model.videoVisible = this.isVideoVisible()
    this.updateUserAvatarView()
    this.updateBackground()
    this.updateLoadingView()
    this.updateNameVisibility()
  }

  private avatarSource(): string {
    return this.injectedAvatarPath.length > 0 ? this.injectedAvatarPath : this.participant.avatarURL
  }

  private updateUserAvatarView(): void {
    this.model.avatarWidth = this.avatarWidth
    this.model.avatarHeight = this.avatarHeight
    this.model.avatarRound = this.avatarRound
    if (this.isVideoVisible() || !this.isShowAvatar) {
      this.model.showAvatar = false
      return
    }
    this.model.avatarSource = this.avatarSource()
    this.model.showAvatar = true
  }

  private updateBackground(): void {
    if (this.isVideoVisible()) {
      this.model.showBackground = false
      return
    }
    this.model.backgroundSource = this.avatarSource()
    this.model.showBackground = true
  }

  private updateLoadingView(): void {
    const shouldShow = this.isGridCell && !this.isLoginUser()
      && this.participant.status === CallMemberStatus.Waiting && this.waitingAnimationPath.length > 0
    this.model.loadingSource = shouldShow ? this.waitingAnimationPath : ''
    this.model.showLoading = shouldShow
  }

  private updateAudioInputIcon(volume: number): void {
    let icon = ''
    if (!this.isLoginUser() && this.participant.status !== CallMemberStatus.Accept) {
      icon = ''
    } else if (!this.participant.isMicrophoneOpened) {
      icon = this.volumeIcons.get(VOLUME_MUTE) ?? ''
    } else if (volume > MIN_VOLUME) {
      icon = this.volumeIcons.get(this.volumeLevel(volume)) ?? ''
    }
    this.model.micIcon = this.isGridCell ? icon : ''
  }

  private updateNetworkQualityIcon(quality: number): void {
    if (this.isGridCell) {
      this.model.networkIcon = ''
      return
    }
    this.model.networkIcon = this.networkIcons.get(quality) ?? ''
  }

  private updateNameVisibility(): void {
    if (!this.isGridCell) {
      this.model.showName = false
      return
    }
    const isVideoCall = this.store.activeCall.value.mediaType === CallMediaKind.Video
    const callActive = this.store.selfInfo.value.status === CallMemberStatus.Accept
    const largeThreshold = this.screenWidth * NAME_LARGE_RATIO
    const hideForVideo = isVideoCall && callActive && this.isVideoVisible() && this.model.width < largeThreshold
    this.model.showName = !(hideForVideo || this.isPendingInvitee())
  }

  private isPendingInvitee(): boolean {
    if (this.isLoginUser() || this.participant.status !== CallMemberStatus.Waiting) {
      return false
    }
    const call = this.store.activeCall.value
    if (call.inviteeIds.length === 0) {
      return true
    }
    return this.participant.id !== call.inviterId && !call.inviteeIds.includes(this.participant.id)
  }

  private refreshNameText(): void {
    this.model.name = this.participant.name.length > 0 ? this.participant.name : this.participant.id
  }

  private volumeLevel(volume: number): string {
    if (volume > 75) {
      return VOLUME_PEAK
    }
    if (volume > 50) {
      return VOLUME_HIGH
    }
    if (volume > 25) {
      return VOLUME_MEDIUM
    }
    return VOLUME_LOW
  }
}

@Component
export struct CallParticipantCell {
  @ObjectLink cell: CallCellModel

  @Builder
  bottomRow() {
    Row() {
      if (this.cell.showName) {
        Text(this.cell.name)
          .fontSize(NAME_FONT_SIZE)
          .fontColor(Color.White)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .textShadow({ radius: 3, color: NAME_SHADOW_COLOR, offsetX: 0, offsetY: 1 })
          .constraintSize({ maxHeight: NAME_MAX_HEIGHT })
          .flexShrink(1)
      }
      if (this.cell.micIcon.length > 0) {
        Image(normalizeImageSource(this.cell.micIcon))
          .width(MIC_SIZE)
          .height(MIC_SIZE)
          .objectFit(ImageFit.Contain)
          .margin({ left: this.cell.showName ? ICON_GAP : 0 })
          .flexShrink(0)
      }
      if (this.cell.networkIcon.length > 0) {
        Image(normalizeImageSource(this.cell.networkIcon))
          .width(NETWORK_SIZE)
          .height(NETWORK_SIZE)
          .objectFit(ImageFit.Contain)
          .margin({ left: this.cell.micIcon.length > 0 ? NETWORK_GAP : (this.cell.showName ? ICON_GAP : 0) })
          .flexShrink(0)
      }
    }
    .alignItems(VerticalAlign.Bottom)
    .margin({ left: BOTTOM_MARGIN, bottom: BOTTOM_MARGIN })
    .constraintSize({ maxWidth: Math.max(0, this.cell.width - BOTTOM_MARGIN * 2) })
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      if (this.cell.showBackground) {
        Stack() {
          if (this.cell.backgroundSource.length > 0) {
            Image(normalizeImageSource(this.cell.backgroundSource))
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
      }
      Stack() {
        TUIVideoView({
          viewId: this.cell.viewId,
          controller: pipControllerFor(this.cell.viewId),
          onViewReady: (viewId: string): void => {
            this.cell.onViewReady(viewId)
          },
          onViewReleased: (viewId: string): void => {
            this.cell.onViewReleased(viewId)
          }
        })
      }
      .width('100%')
      .height('100%')
      .visibility(this.cell.videoVisible ? Visibility.Visible : Visibility.Hidden)
      if (this.cell.showAvatar && this.cell.avatarSource.length > 0) {
        Stack({ alignContent: Alignment.Center }) {
          Image(normalizeImageSource(this.cell.avatarSource))
            .width(this.cell.avatarWidth > 0 ? this.cell.avatarWidth : '100%')
            .height(this.cell.avatarHeight > 0 ? this.cell.avatarHeight : '100%')
            .objectFit(ImageFit.Cover)
            .borderRadius(this.cell.avatarRound)
            .clip(true)
        }
        .width('100%')
        .height('100%')
      }
      if (this.cell.showLoading && this.cell.loadingSource.length > 0) {
        Stack({ alignContent: Alignment.Center }) {
          Image(normalizeImageSource(this.cell.loadingSource))
            .width(LOADING_WIDTH)
            .height(LOADING_HEIGHT)
            .objectFit(ImageFit.Contain)
        }
        .width('100%')
        .height('100%')
      }
      if (this.cell.showName || this.cell.micIcon.length > 0 || this.cell.networkIcon.length > 0) {
        Stack({ alignContent: Alignment.BottomStart }) {
          this.bottomRow()
        }
        .width('100%')
        .height('100%')
      }
    }
    .position({ x: this.cell.x, y: this.cell.y })
    .width(this.cell.width)
    .height(this.cell.height)
    .backgroundColor(this.cell.gridCell ? GRID_CELL_COLOR : Color.Transparent)
    .borderRadius({
      topLeft: this.cell.radiusTopLeft,
      topRight: this.cell.radiusTopRight,
      bottomLeft: this.cell.radiusBottomLeft,
      bottomRight: this.cell.radiusBottomRight
    })
    .clip(true)
    .scale({ x: this.cell.scale, y: this.cell.scale })
    .opacity(this.cell.opacity)
    .zIndex(this.cell.zIndex)
    .visibility(this.cell.visible ? Visibility.Visible : Visibility.Hidden)
    .hitTestBehavior(HitTestMode.None)
  }
}
