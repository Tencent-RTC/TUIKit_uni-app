import { normalizeImageSource, readScreenSizeVp } from './CallViewSupport'

const TAG = '[UTS-Harmony-CallControl]'
const MODE_EXPANDED: string = 'expanded'
const MODE_HIDDEN: string = 'hidden'
const ROW_PRIMARY: string = 'primary'
const ROW_SECONDARY: string = 'secondary'
const ROW_MINI: string = 'mini'
const STATE_OFF: string = 'off'
const STATE_ON: string = 'on'
const STATE_HANGUP: string = 'hangup'
const STATE_SPACER: string = 'spacer'
const COLOR_ON: string = '#FFFFFFFF'
const COLOR_HANGUP: string = '#FFED4651'
const COLOR_OFF: string = '#33FFFFFF'
const COLOR_LABEL: string = '#E6FFFFFF'
const COLOR_ARROW: string = '#E6FFFFFF'
const COLOR_PANEL: string = '#14FFFFFF'
const RPX_BASE: number = 750
const LAYOUT_DURATION_MS: number = 260
const PRESS_SCALE: number = 0.92
const PRESS_ALPHA: number = 0.6
const FRAME_DELAY_MS: number = 16
const INSET_TOLERANCE: number = 0.5
const PAD_TOP_RPX: number = 28
const PAD_BOTTOM_RPX: number = 48
const ROW_GAP_RPX: number = 52
const HIDDEN_OFFSET_RPX: number = 60
const PANEL_RADIUS_RPX: number = 44
const PRIMARY_RPX: number = 116
const SECONDARY_RPX: number = 104
const MINI_RPX: number = 92
const LABEL_GAP_RPX: number = 20
const LABEL_HEIGHT_RPX: number = 34
const LABEL_FONT_RPX: number = 26
const MIN_CELL_WIDTH_RPX: number = 144
const MINI_SIDE_PAD_RPX: number = 20
const MINI_ARROW_SLOT_RPX: number = 56
const ARROW_HALF_WIDTH_RPX: number = 11.5
const ARROW_HALF_HEIGHT_RPX: number = 4.5
const ARROW_LINE_RPX: number = 6
const ICON_LARGE_RPX: number = 52
const ICON_SMALL_RPX: number = 44
const HANGUP_LARGE_RPX: number = 100
const HANGUP_SMALL_RPX: number = 92

interface PanelItemRaw {
  key?: string
  icon?: string
  label?: string
  state?: string
  showLabel?: boolean
  arrow?: boolean
}

interface PanelRowRaw {
  kind?: string
  items?: PanelItemRaw[]
}

interface PanelDataRaw {
  mode?: string
  background?: boolean
  rows?: PanelRowRaw[]
}

class PanelItem {
  key: string = ''
  icon: string = ''
  label: string = ''
  state: string = STATE_OFF
  showLabel: boolean = false
  arrow: boolean = false
}

class PanelRow {
  kind: string
  items: PanelItem[]

  constructor(kind: string, items: PanelItem[]) {
    this.kind = kind
    this.items = items
  }
}

class PanelData {
  mode: string = MODE_EXPANDED
  background: boolean = false
  rows: PanelRow[] = []
}

@Observed
export class ControlCellModel {
  key: string = ''
  icon: string = ''
  label: string = ''
  state: string = STATE_OFF
  isOn: boolean = false
  isHangup: boolean = false
  showLabel: boolean = false
  arrow: boolean = false
  x: number = 0
  y: number = 0
  width: number = 0
  height: number = 0
  diameter: number = 0
  iconSize: number = 0
  labelTop: number = 0
  labelHeight: number = 0
  fontSize: number = 0
  arrowHalfWidth: number = 0
  arrowHalfHeight: number = 0
  arrowLineWidth: number = 0
  opacity: number = 0
  pressScale: number = 1
  pressOpacity: number = 1
  touchable: boolean = true
  removing: boolean = false
}

@Observed
export class CallControlHolder {
  cells: ControlCellModel[] = []
  contentOpacity: number = 1
  contentTranslateY: number = 0
  backgroundVisible: boolean = false
  backgroundTop: number = 0
  backgroundHeight: number = 0
  backgroundRadius: number = 0
  onAppear: (context: UIContext) => void = (context: UIContext): void => {}
  onAreaChanged: (width: number, height: number) => void = (width: number, height: number): void => {}
  onCellTap: (cell: ControlCellModel) => void = (cell: ControlCellModel): void => {}
  onSurfaceTap: () => void = (): void => {}
}

@Component
struct ControlCellView {
  @ObjectLink cell: ControlCellModel
  onCellTap: (cell: ControlCellModel) => void = (cell: ControlCellModel): void => {}

  arrowPoints(): Array<[number, number]> {
    const centerX = this.cell.width / 2
    const centerY = this.cell.height / 2
    return [
      [centerX - this.cell.arrowHalfWidth, centerY + this.cell.arrowHalfHeight],
      [centerX, centerY - this.cell.arrowHalfHeight],
      [centerX + this.cell.arrowHalfWidth, centerY + this.cell.arrowHalfHeight]
    ]
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      Stack({ alignContent: Alignment.TopStart }) {
        if (this.cell.arrow) {
          Polyline()
            .points(this.arrowPoints())
            .width(this.cell.width)
            .height(this.cell.height)
            .fillOpacity(0)
            .stroke(COLOR_ARROW)
            .strokeWidth(this.cell.arrowLineWidth)
            .strokeLineCap(LineCapStyle.Round)
            .strokeLineJoin(LineJoinStyle.Round)
        } else if (this.cell.state !== STATE_SPACER) {
          if (this.cell.isOn) {
            Stack({ alignContent: Alignment.Center }) {
              if (this.cell.icon.length > 0) {
                Image(normalizeImageSource(this.cell.icon))
                  .width(this.cell.iconSize)
                  .height(this.cell.iconSize)
                  .objectFit(ImageFit.Contain)
              }
            }
            .backgroundColor(COLOR_ON)
            .width(this.cell.diameter)
            .height(this.cell.diameter)
            .borderRadius(this.cell.diameter / 2)
            .clip(true)
            .position({ x: (this.cell.width - this.cell.diameter) / 2, y: 0 })
          } else if (this.cell.isHangup) {
            Stack({ alignContent: Alignment.Center }) {
              if (this.cell.icon.length > 0) {
                Image(normalizeImageSource(this.cell.icon))
                  .width(this.cell.iconSize)
                  .height(this.cell.iconSize)
                  .objectFit(ImageFit.Contain)
              }
            }
            .backgroundColor(COLOR_HANGUP)
            .width(this.cell.diameter)
            .height(this.cell.diameter)
            .borderRadius(this.cell.diameter / 2)
            .clip(true)
            .position({ x: (this.cell.width - this.cell.diameter) / 2, y: 0 })
          } else {
            Stack({ alignContent: Alignment.Center }) {
              if (this.cell.icon.length > 0) {
                Image(normalizeImageSource(this.cell.icon))
                  .width(this.cell.iconSize)
                  .height(this.cell.iconSize)
                  .objectFit(ImageFit.Contain)
              }
            }
            .backgroundColor(COLOR_OFF)
            .width(this.cell.diameter)
            .height(this.cell.diameter)
            .borderRadius(this.cell.diameter / 2)
            .clip(true)
            .position({ x: (this.cell.width - this.cell.diameter) / 2, y: 0 })
          }
          if (this.cell.showLabel) {
            Text(this.cell.label)
              .width(this.cell.width)
              .height(this.cell.labelHeight)
              .fontSize(`${this.cell.fontSize}vp`)
              .fontColor(COLOR_LABEL)
              .textAlign(TextAlign.Center)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .position({ x: 0, y: this.cell.labelTop })
          }
        }
      }
      .width(this.cell.width)
      .height(this.cell.height)
      .opacity(this.cell.pressOpacity)
      .scale({ x: this.cell.pressScale, y: this.cell.pressScale })
    }
    .position({ x: this.cell.x, y: this.cell.y })
    .width(this.cell.width)
    .height(this.cell.height)
    .opacity(this.cell.opacity)
    .hitTestBehavior(this.cell.touchable ? HitTestMode.Block : HitTestMode.None)
    .onClick((): void => {
      this.onCellTap(this.cell)
    })
  }
}

@Component
struct CallControlRenderer {
  @ObjectLink holder: CallControlHolder

  aboutToAppear(): void {
    this.holder.onAppear(this.getUIContext())
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      if (this.holder.backgroundVisible) {
        Column()
          .position({ x: 0, y: this.holder.backgroundTop })
          .width('100%')
          .height(this.holder.backgroundHeight)
          .backgroundColor(COLOR_PANEL)
          .borderRadius({ topLeft: this.holder.backgroundRadius, topRight: this.holder.backgroundRadius })
          .hitTestBehavior(HitTestMode.None)
      }
      Stack({ alignContent: Alignment.TopStart }) {
        ForEach(this.holder.cells, (cell: ControlCellModel): void => {
          ControlCellView({
            cell: cell,
            onCellTap: (target: ControlCellModel): void => {
              this.holder.onCellTap(target)
            }
          })
        }, (cell: ControlCellModel): string => cell.key)
      }
      .width('100%')
      .height('100%')
      .opacity(this.holder.contentOpacity)
      .translate({ y: this.holder.contentTranslateY })
      .hitTestBehavior(HitTestMode.Transparent)
    }
    .width('100%')
    .height('100%')
    .onAreaChange((_oldArea: Area, area: Area): void => {
      this.holder.onAreaChanged(area.width as number, area.height as number)
    })
    .onClick((): void => {
      this.holder.onSurfaceTap()
    })
  }
}

@Builder
export function buildCallControl(params: ESObject) {
  CallControlRenderer({ holder: params.holder as CallControlHolder })
}

function parsePanelData(text: string): PanelData | null {
  if (text.length === 0) {
    return null
  }
  try {
    const root = JSON.parse(text) as PanelDataRaw | null
    if (root === null || root === undefined) {
      return null
    }
    const data = new PanelData()
    data.mode = root.mode ?? MODE_EXPANDED
    data.background = root.background ?? false
    const rawRows: PanelRowRaw[] = root.rows ?? []
    data.rows = rawRows.map((rawRow: PanelRowRaw): PanelRow => {
      const rawItems: PanelItemRaw[] = rawRow.items ?? []
      const items: PanelItem[] = []
      rawItems.forEach((rawItem: PanelItemRaw): void => {
        const key = rawItem.key ?? ''
        if (key.length === 0) {
          return
        }
        const item = new PanelItem()
        item.key = key
        item.icon = rawItem.icon ?? ''
        item.label = rawItem.label ?? ''
        item.state = rawItem.state ?? STATE_OFF
        item.showLabel = rawItem.showLabel ?? false
        item.arrow = rawItem.arrow ?? false
        items.push(item)
      })
      return new PanelRow(rawRow.kind ?? ROW_PRIMARY, items)
    })
    return data
  } catch (e) {
    console.error(`${TAG} parse panelData failed`, e)
    return null
  }
}

export class CallControlImpl {
  private holder: CallControlHolder = new CallControlHolder()
  private uiContext: UIContext | null = null
  private disposed: boolean = false
  private lastPanelData: string = ''
  private mode: string = MODE_EXPANDED
  private showBackground: boolean = false
  private rows: PanelRow[] = []
  private width: number = 0
  private height: number = 0
  private screenWidth: number = readScreenSizeVp().width
  private bottomInset: number = 0
  private lastReportedInset: number = -1
  private insetReader: ((callback: (inset: number) => void) => void) | null = null
  private onButtonTap: (key: string) => void = (key: string): void => {}
  private onSurfaceTap: () => void = (): void => {}
  private onInsetChange: (bottom: number) => void = (bottom: number): void => {}

  constructor() {
    this.holder.onAppear = (context: UIContext): void => {
      this.uiContext = context
      this.refreshBottomInset()
    }
    this.holder.onAreaChanged = (width: number, height: number): void => {
      this.handleAreaChanged(width, height)
    }
    this.holder.onCellTap = (cell: ControlCellModel): void => {
      this.handleCellTap(cell)
    }
    this.holder.onSurfaceTap = (): void => {
      if (!this.disposed) {
        this.onSurfaceTap()
      }
    }
  }

  getHolder(): CallControlHolder {
    return this.holder
  }

  isDisposed(): boolean {
    return this.disposed
  }

  setCallbacks(onButtonTap: (key: string) => void, onSurfaceTap: () => void,
    onInsetChange: (bottom: number) => void): void {
    this.onButtonTap = onButtonTap
    this.onSurfaceTap = onSurfaceTap
    this.onInsetChange = onInsetChange
    this.lastReportedInset = -1
    this.reportBottomInset()
  }

  setInsetReader(reader: (callback: (inset: number) => void) => void): void {
    this.insetReader = reader
    this.refreshBottomInset()
  }

  update(panelData: string): void {
    if (this.disposed || panelData === this.lastPanelData) {
      return
    }
    const data = parsePanelData(panelData)
    if (data === null) {
      return
    }
    this.lastPanelData = panelData
    this.mode = data.mode
    this.showBackground = data.background
    this.rows = data.rows
    this.reconcile()
  }

  destroy(): void {
    if (this.disposed) {
      return
    }
    this.disposed = true
    this.insetReader = null
    this.holder.cells = []
  }

  private rpx(value: number): number {
    const base = this.width > 0 ? this.width : this.screenWidth
    return base / RPX_BASE * value
  }

  private findCell(key: string): ControlCellModel | undefined {
    return this.holder.cells.find((cell: ControlCellModel): boolean => cell.key === key)
  }

  private reconcile(): void {
    const building = this.mode !== MODE_HIDDEN
    const desired = new Set<string>()
    const created: ControlCellModel[] = []
    if (building) {
      this.rows.forEach((row: PanelRow): void => {
        row.items.forEach((item: PanelItem): void => {
          desired.add(item.key)
          let cell = this.findCell(item.key)
          if (cell === undefined) {
            cell = new ControlCellModel()
            cell.key = item.key
            cell.opacity = 1
            created.push(cell)
          }
          if (cell.state !== item.state) {
            console.log(`${TAG} cell ${item.key} state ${cell.state} -> ${item.state}`)
          }
          cell.isOn = item.state === STATE_ON
          cell.isHangup = item.state === STATE_HANGUP
          cell.removing = false
          this.configureCell(cell, item)
        })
      })
    } else {
      this.holder.cells.forEach((cell: ControlCellModel): void => {
        if (!cell.removing) {
          desired.add(cell.key)
        }
      })
    }
    const removed = this.holder.cells.filter((cell: ControlCellModel): boolean => !desired.has(cell.key))
    removed.forEach((cell: ControlCellModel): void => {
      cell.removing = true
      cell.opacity = 0
    })
    this.holder.cells.concat(created).forEach((cell: ControlCellModel): void => {
      cell.touchable = building && !cell.removing && cell.state !== STATE_SPACER
    })
    if (created.length > 0) {
      this.holder.cells = this.holder.cells.concat(created)
      this.layoutRows((cell: ControlCellModel): boolean => created.includes(cell))
    }
    this.holder.backgroundVisible = this.showBackground && building
    this.layoutRows((cell: ControlCellModel): boolean => !created.includes(cell))
    this.layoutChrome()
    this.holder.cells.forEach((cell: ControlCellModel): void => {
      cell.opacity = cell.removing ? 0 : 1
      cell.pressOpacity = 1
      cell.pressScale = 1
    })
    if (removed.length > 0) {
      setTimeout((): void => {
        if (this.disposed) {
          return
        }
        const next = this.holder.cells.filter((cell: ControlCellModel): boolean =>
          !(cell.removing && removed.includes(cell)))
        if (next.length !== this.holder.cells.length) {
          this.holder.cells = next
        }
      }, LAYOUT_DURATION_MS)
    }
  }

  private configureCell(cell: ControlCellModel, item: PanelItem): void {
    cell.arrow = item.arrow
    cell.state = item.state
    cell.icon = item.icon
    cell.showLabel = item.showLabel && !item.arrow && item.state !== STATE_SPACER
    cell.label = cell.showLabel ? item.label : ''
  }

  private rowHeight(row: PanelRow): number {
    if (row.kind === ROW_PRIMARY) {
      const hasLabel = row.items.some((item: PanelItem): boolean => item.showLabel)
      return this.rpx(PRIMARY_RPX) + (hasLabel ? this.rpx(LABEL_GAP_RPX) + this.rpx(LABEL_HEIGHT_RPX) : 0)
    }
    if (row.kind === ROW_SECONDARY) {
      return this.rpx(SECONDARY_RPX)
    }
    return this.rpx(MINI_RPX)
  }

  private buttonDiameter(kind: string): number {
    if (kind === ROW_PRIMARY) {
      return this.rpx(PRIMARY_RPX)
    }
    if (kind === ROW_SECONDARY) {
      return this.rpx(SECONDARY_RPX)
    }
    return this.rpx(MINI_RPX)
  }

  private blockLayout(): number[] {
    const heights = this.rows.map((row: PanelRow): number => this.rowHeight(row))
    const gap = this.rpx(ROW_GAP_RPX)
    let blockHeight = 0
    heights.forEach((height: number, index: number): void => {
      blockHeight += height
      if (index < heights.length - 1) {
        blockHeight += gap
      }
    })
    const blockTop = this.height - (this.rpx(PAD_BOTTOM_RPX) + this.bottomInset) - blockHeight
    return [blockTop].concat(heights)
  }

  private layoutRows(apply: (cell: ControlCellModel) => boolean): void {
    if (this.mode === MODE_HIDDEN || this.rows.length === 0) {
      return
    }
    const layout = this.blockLayout()
    const gap = this.rpx(ROW_GAP_RPX)
    let yTop = layout[0]
    this.rows.forEach((row: PanelRow, index: number): void => {
      const rowHeight = layout[index + 1]
      this.layoutRow(row, yTop, rowHeight, apply)
      yTop += rowHeight + gap
    })
  }

  private layoutRow(row: PanelRow, yTop: number, rowHeight: number, apply: (cell: ControlCellModel) => boolean): void {
    const items = row.items
    if (items.length === 0) {
      return
    }
    const diameter = this.buttonDiameter(row.kind)
    if (row.kind === ROW_MINI && items[0].arrow) {
      const sidePad = this.rpx(MINI_SIDE_PAD_RPX)
      const arrowSlot = this.rpx(MINI_ARROW_SLOT_RPX)
      this.placeCell(items[0].key, sidePad, yTop, arrowSlot, rowHeight, apply)
      const rest = items.slice(1)
      const startX = sidePad + arrowSlot
      const usable = this.width - startX - sidePad
      const slot = rest.length === 0 ? usable : usable / rest.length
      rest.forEach((item: PanelItem, index: number): void => {
        const centerX = startX + slot * (index + 0.5)
        this.placeCell(item.key, centerX - diameter / 2, yTop, diameter, rowHeight, apply)
      })
      return
    }
    const slot = this.width / items.length
    const cellWidth = Math.max(diameter, this.rpx(MIN_CELL_WIDTH_RPX))
    items.forEach((item: PanelItem, index: number): void => {
      const centerX = slot * (index + 0.5)
      this.placeCell(item.key, centerX - cellWidth / 2, yTop, cellWidth, rowHeight, apply)
    })
  }

  private placeCell(key: string, x: number, y: number, width: number, height: number,
    apply: (cell: ControlCellModel) => boolean): void {
    const cell = this.findCell(key)
    if (cell === undefined || !apply(cell)) {
      return
    }
    cell.x = x
    cell.y = y
    cell.width = width
    cell.height = height
    if (cell.arrow) {
      cell.arrowHalfWidth = this.rpx(ARROW_HALF_WIDTH_RPX)
      cell.arrowHalfHeight = this.rpx(ARROW_HALF_HEIGHT_RPX)
      cell.arrowLineWidth = this.rpx(ARROW_LINE_RPX)
      return
    }
    const large = this.rpx(PRIMARY_RPX)
    const diameter = cell.showLabel ? large
      : (height >= this.rpx(SECONDARY_RPX) - 0.01 ? this.rpx(SECONDARY_RPX) : this.rpx(MINI_RPX))
    const isLarge = diameter >= large - 0.01
    cell.diameter = diameter
    if (cell.state === STATE_HANGUP) {
      cell.iconSize = isLarge ? this.rpx(HANGUP_LARGE_RPX) : this.rpx(HANGUP_SMALL_RPX)
    } else {
      cell.iconSize = isLarge ? this.rpx(ICON_LARGE_RPX) : this.rpx(ICON_SMALL_RPX)
    }
    cell.labelTop = diameter + this.rpx(LABEL_GAP_RPX)
    cell.labelHeight = this.rpx(LABEL_HEIGHT_RPX)
    cell.fontSize = this.rpx(LABEL_FONT_RPX)
  }

  private layoutChrome(): void {
    const hidden = this.mode === MODE_HIDDEN
    this.holder.contentTranslateY = hidden ? this.rpx(HIDDEN_OFFSET_RPX) : 0
    this.holder.contentOpacity = hidden ? 0 : 1
    if (hidden || this.rows.length === 0) {
      this.holder.backgroundTop = 0
      this.holder.backgroundHeight = 0
      return
    }
    const blockTop = this.blockLayout()[0]
    const top = Math.max(0, blockTop - this.rpx(PAD_TOP_RPX))
    this.holder.backgroundTop = top
    this.holder.backgroundHeight = Math.max(0, this.height - top)
    this.holder.backgroundRadius = this.rpx(PANEL_RADIUS_RPX)
  }

  private layoutAll(): void {
    this.layoutRows((cell: ControlCellModel): boolean => true)
    this.layoutChrome()
  }

  private handleAreaChanged(width: number, height: number): void {
    if (this.disposed || (width === this.width && height === this.height)) {
      return
    }
    this.width = width
    this.height = height
    this.layoutAll()
    this.refreshBottomInset()
  }

  private refreshBottomInset(): void {
    const reader = this.insetReader
    if (reader === null || this.disposed) {
      return
    }
    reader((inset: number): void => {
      if (this.disposed) {
        return
      }
      const value = inset > 0 ? inset : 0
      if (Math.abs(value - this.bottomInset) >= INSET_TOLERANCE) {
        this.bottomInset = value
        this.layoutAll()
      }
      this.reportBottomInset()
    })
  }

  private reportBottomInset(): void {
    if (this.disposed || this.width <= 0 || this.insetReader === null) {
      return
    }
    if (Math.abs(this.bottomInset - this.lastReportedInset) < INSET_TOLERANCE) {
      return
    }
    this.lastReportedInset = this.bottomInset
    this.onInsetChange(this.bottomInset)
  }

  private handleCellTap(cell: ControlCellModel): void {
    if (this.disposed || cell.key.length === 0 || !cell.touchable) {
      return
    }
    cell.pressScale = PRESS_SCALE
    cell.pressOpacity = PRESS_ALPHA
    setTimeout((): void => {
      if (this.disposed) {
        return
      }
      cell.pressScale = 1
      cell.pressOpacity = 1
    }, FRAME_DELAY_MS)
    this.onButtonTap(cell.key)
  }
}
