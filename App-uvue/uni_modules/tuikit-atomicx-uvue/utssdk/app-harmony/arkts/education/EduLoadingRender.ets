const TAG = '[UTS-Harmony-EduLoading]'

const CLEAR_COLOR: string = '#00000000'
const LIGHT_CARD_BG: string = '#FFFFFF'
const DARK_CARD_BG: string = '#1C1C1C'
const LIGHT_TEXT: string = '#1C1B1C'
const DARK_TEXT: string = '#F2F2F2'
const LIGHT_SPINNER: string = '#636263'
const DARK_SPINNER: string = '#9A9A9A'

@Observed
export class EduLoadingHolder {
  visible: boolean = false
  text: string = ''
  dark: boolean = false
}

@Component
struct EduLoadingRenderer {
  @ObjectLink holder: EduLoadingHolder

  build() {
    Stack() {
      if (this.holder.visible) {
        Column() {
          LoadingProgress()
            .width(28)
            .height(28)
            .color(this.holder.dark ? DARK_SPINNER : LIGHT_SPINNER)
          Text(this.holder.text)
            .fontSize(13)
            .fontColor(this.holder.dark ? DARK_TEXT : LIGHT_TEXT)
            .margin({ top: 10 })
        }
        .constraintSize({ minWidth: 140 })
        .padding({ left: 24, right: 24, top: 20, bottom: 20 })
        .backgroundColor(this.holder.dark ? DARK_CARD_BG : LIGHT_CARD_BG)
        .borderRadius(14)
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
      }
    }
    .width('100%')
    .height('100%')
    .alignContent(Alignment.Center)
    .backgroundColor(CLEAR_COLOR)
  }
}

@Builder
export function buildEduLoading(params: ESObject) {
  EduLoadingRenderer({ holder: params.holder as EduLoadingHolder })
}

export class EduLoadingRender {
  private holder: EduLoadingHolder = new EduLoadingHolder()
  private disposed: boolean = false

  getHolder(): EduLoadingHolder {
    return this.holder
  }

  isDisposed(): boolean {
    return this.disposed
  }

  update(visible: boolean, text: string, dark: boolean): void {
    if (this.disposed) return
    if (this.holder.visible != visible) {
      this.holder.visible = visible
    }
    if (this.holder.text != text) {
      this.holder.text = text
    }
    if (this.holder.dark != dark) {
      this.holder.dark = dark
    }
  }

  destroy(): void {
    if (this.disposed) return
    this.disposed = true
    this.holder.visible = false
    this.holder.text = ''
    console.log(`${TAG} renderer disposed`)
  }
}
