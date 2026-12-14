import window from '@ohos.window'
import common from '@ohos.app.ability.common'
import { ComponentContent, UIContext } from '@kit.ArkUI'
import { normalizeImageSource, rpxToVp, readTopInsetVp } from './CallViewSupport'

const TAG = '[UTS-Harmony-CallBanner]'
const ACTION_PRIMARY: string = 'primary'
const ACTION_SECONDARY: string = 'secondary'
const DEFAULT_PRIMARY_COLOR: string = '#51C271'
const DEFAULT_SECONDARY_COLOR: string = '#ED4651'
const DEFAULT_ICON_SCALE: number = 1
const BANNER_HEIGHT_VP: number = rpxToVp(168)
const BANNER_TOP_MARGIN_VP: number = rpxToVp(16)
const BANNER_SIDE_MARGIN_VP: number = rpxToVp(24)
const BANNER_RADIUS_VP: number = rpxToVp(36)
const BANNER_OFFSET_VP: number = rpxToVp(240)
const BANNER_INNER_PADDING_VP: number = rpxToVp(32)
const AVATAR_SIZE_VP: number = rpxToVp(88)
const AVATAR_RADIUS_VP: number = rpxToVp(24)
const TEXT_LEADING_GAP_VP: number = rpxToVp(24)
const TEXT_TRAILING_GAP_VP: number = rpxToVp(16)
const TEXT_LINE_GAP_VP: number = 4
const BUTTON_SIZE_VP: number = rpxToVp(88)
const BUTTON_GAP_VP: number = rpxToVp(24)
const ENTER_DURATION_MS: number = 300

interface FloatBannerOptions {
  avatar?: string
  title?: string
  subtitle?: string
  primaryIcon?: string
  primaryIconScale?: number
  primaryColor?: string
  secondaryIcon?: string
  secondaryIconScale?: number
  secondaryColor?: string
}

export class FloatBannerParams {
  avatar: string = ''
  title: string = ''
  subtitle: string = ''
  primaryIcon: string = ''
  primaryIconScale: number = DEFAULT_ICON_SCALE
  primaryColor: string = DEFAULT_PRIMARY_COLOR
  secondaryIcon: string = ''
  secondaryIconScale: number = DEFAULT_ICON_SCALE
  secondaryColor: string = DEFAULT_SECONDARY_COLOR
  topInsetVp: number = 0
  onClick: () => void = () => {}
  onAction: (action: string) => void = () => {}
}

export class FloatBannerBuildParams {
  readonly params: FloatBannerParams

  constructor(params: FloatBannerParams) {
    this.params = params
  }
}

@Component
struct FloatBannerCard {
  @State shown: boolean = false
  params: FloatBannerParams = new FloatBannerParams()

  aboutToAppear(): void {
    this.shown = true
  }

  @Builder
  circleButton(icon: string, scale: number, color: string, onTap: () => void) {
    Stack() {
      if (icon.length > 0) {
        Image(normalizeImageSource(icon))
          .width(BUTTON_SIZE_VP * scale)
          .height(BUTTON_SIZE_VP * scale)
          .objectFit(ImageFit.Contain)
      }
    }
    .width(BUTTON_SIZE_VP)
    .height(BUTTON_SIZE_VP)
    .borderRadius(BUTTON_SIZE_VP / 2)
    .backgroundColor(color)
    .onClick((): void => {
      onTap()
    })
  }

  build() {
    Row() {
      Image(normalizeImageSource(this.params.avatar))
        .width(AVATAR_SIZE_VP)
        .height(AVATAR_SIZE_VP)
        .objectFit(ImageFit.Cover)
        .borderRadius(AVATAR_RADIUS_VP)
        .backgroundColor('#2EFFFFFF')
      Column() {
        Text(this.params.title)
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(Color.White)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(this.params.subtitle)
          .fontSize(11)
          .fontColor('#D1FFFFFF')
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .margin({ top: TEXT_LINE_GAP_VP })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      .margin({ left: TEXT_LEADING_GAP_VP, right: TEXT_TRAILING_GAP_VP })
      Row() {
        Column() {
          this.circleButton(this.params.secondaryIcon, this.params.secondaryIconScale,
            this.params.secondaryColor, (): void => {
              this.params.onAction(ACTION_SECONDARY)
            })
        }
        .margin({ right: BUTTON_GAP_VP })
        this.circleButton(this.params.primaryIcon, this.params.primaryIconScale,
          this.params.primaryColor, (): void => {
            this.params.onAction(ACTION_PRIMARY)
          })
      }
    }
    .width('100%')
    .height(BANNER_HEIGHT_VP)
    .padding({
      left: BANNER_INNER_PADDING_VP,
      right: BANNER_INNER_PADDING_VP
    })
    .backgroundColor('#FA1E212A')
    .borderRadius(BANNER_RADIUS_VP)
    .shadow({ radius: 15, color: '#61000000', offsetX: 0, offsetY: 6 })
    .translate({ y: this.shown ? 0 : -BANNER_OFFSET_VP })
    .animation({ duration: ENTER_DURATION_MS, curve: Curve.EaseOut })
    .onClick((): void => {
      this.params.onClick()
    })
  }
}

@Builder
export function buildFloatBanner(args: ESObject) {
  Column() {
    FloatBannerCard({ params: args.params as FloatBannerParams })
  }
  .width('100%')
  .height('100%')
  .padding({
    left: BANNER_SIDE_MARGIN_VP,
    right: BANNER_SIDE_MARGIN_VP,
    top: BANNER_TOP_MARGIN_VP + (args.params as FloatBannerParams).topInsetVp
  })
  .justifyContent(FlexAlign.Start)
  .hitTestBehavior(HitTestMode.None)
}

export class FloatBannerManager {
  private static instance: FloatBannerManager = new FloatBannerManager()
  private content: ComponentContent<FloatBannerBuildParams> | null = null
  private uiContext: UIContext | null = null
  private clickListener: (() => void) | null = null
  private actionListener: ((action: string) => void) | null = null

  static shared(): FloatBannerManager {
    return FloatBannerManager.instance
  }

  setClickListener(click: () => void): void {
    this.clickListener = click
  }

  setActionListener(action: (action: string) => void): void {
    this.actionListener = action
  }

  clearListeners(): void {
    this.clickListener = null
    this.actionListener = null
  }

  show(options: string, context: common.Context | undefined): void {
    const ctx = context
    if (ctx == null) {
      console.error(`${TAG} UIAbilityContext unavailable`)
      return
    }
    this.hide()
    const params = this.buildParams(options)
    window.getLastWindow(ctx).then((win: window.Window): void => {
      try {
        const uiContext: UIContext = win.getUIContext()
        params.topInsetVp = readTopInsetVp(win)
        const builder = wrapBuilder<[FloatBannerBuildParams]>(buildFloatBanner)
        const content = new ComponentContent<FloatBannerBuildParams>(
          uiContext, builder, new FloatBannerBuildParams(params)
        )
        uiContext.getOverlayManager().addComponentContent(content)
        this.uiContext = uiContext
        this.content = content
        console.log(`${TAG} banner attached`)
      } catch (e) {
        console.error(`${TAG} attach banner failed`, e)
      }
    }).catch((err: object | null): void => {
      console.error(`${TAG} getLastWindow rejected`, JSON.stringify(err))
    })
  }

  hide(): void {
    const content = this.content
    const uiContext = this.uiContext
    this.content = null
    this.uiContext = null
    if (content == null) {
      return
    }
    try {
      if (uiContext != null) {
        uiContext.getOverlayManager().removeComponentContent(content)
      }
      content.dispose()
    } catch (e) {
      console.error(`${TAG} detach banner failed`, e)
    }
  }

  private buildParams(options: string): FloatBannerParams {
    const params = new FloatBannerParams()
    if (options.length > 0) {
      try {
        const raw = JSON.parse(options) as FloatBannerOptions
        params.avatar = raw.avatar ?? ''
        params.title = raw.title ?? ''
        params.subtitle = raw.subtitle ?? ''
        params.primaryIcon = raw.primaryIcon ?? ''
        params.primaryIconScale = raw.primaryIconScale ?? DEFAULT_ICON_SCALE
        params.primaryColor = raw.primaryColor ?? DEFAULT_PRIMARY_COLOR
        params.secondaryIcon = raw.secondaryIcon ?? ''
        params.secondaryIconScale = raw.secondaryIconScale ?? DEFAULT_ICON_SCALE
        params.secondaryColor = raw.secondaryColor ?? DEFAULT_SECONDARY_COLOR
      } catch (e) {
        console.error(`${TAG} parse options failed`, e)
      }
    }
    if (params.primaryColor.length === 0) {
      params.primaryColor = DEFAULT_PRIMARY_COLOR
    }
    if (params.secondaryColor.length === 0) {
      params.secondaryColor = DEFAULT_SECONDARY_COLOR
    }
    params.onClick = (): void => {
      const listener = this.clickListener
      if (listener != null) {
        listener()
      }
    }
    params.onAction = (action: string): void => {
      const listener = this.actionListener
      if (listener != null) {
        listener(action)
      }
    }
    return params
  }
}
