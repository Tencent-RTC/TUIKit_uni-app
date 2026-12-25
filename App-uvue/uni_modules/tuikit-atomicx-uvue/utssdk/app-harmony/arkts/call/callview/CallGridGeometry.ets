const SIDE_MARGIN: number = 24
const DESIGN_HEIGHT: number = 852
const TOP_ANCHOR: number = 114
const MIN_CAPTION_TOP: number = 468
const CAPTION_GAP: number = 12
const CORNER_RADIUS: number = 12
const EDGE_TOLERANCE: number = 1

export const GRID_DEFAULT_INDEX: number = -99

export class CallGridFrame {
  x: number = 0
  y: number = 0
  width: number = 0
  height: number = 0

  contains(px: number, py: number): boolean {
    return px >= this.x && px < this.x + this.width && py >= this.y && py < this.y + this.height
  }
}

export class CallGridCorners {
  topLeft: number = 0
  topRight: number = 0
  bottomLeft: number = 0
  bottomRight: number = 0
}

export class CallGridGeometry {
  frames: CallGridFrame[] = []
  corners: CallGridCorners[] = []
  columns: number = 0
  rows: number = 0
  isFocusMode: boolean = false
  contentLeft: number = 0
  contentTop: number = 0
  contentRight: number = 0
  contentBottom: number = 0
  captionTop: number = 0
}

function frameFromEdges(left: number, top: number, right: number, bottom: number): CallGridFrame {
  const frame = new CallGridFrame()
  frame.x = Math.round(left + 0.000001)
  frame.y = Math.round(top + 0.000001)
  frame.width = Math.round(right + 0.000001) - frame.x
  frame.height = Math.round(bottom + 0.000001) - frame.y
  return frame
}

function square(x: number, y: number, side: number): CallGridFrame {
  const frame = new CallGridFrame()
  frame.x = x
  frame.y = y
  frame.width = side
  frame.height = side
  return frame
}

function mosaicFrames(count: number, focusedIndex: number): CallGridFrame[] {
  if (count === 1) {
    return [square(0, 0, 1)]
  }

  const third = 1 / 3
  const frames: CallGridFrame[] = []
  if (count <= 4) {
    const firstY = count === 2 ? 1 / 5 : 0
    for (let index = 0; index < count; index++) {
      if (focusedIndex >= 0) {
        const smallSlot = index < focusedIndex ? index : index - 1
        frames.push(index === focusedIndex ? square(0, 0, 1) : square(smallSlot * third, 1, third))
      } else {
        const x = count === 3 && index === 2 ? 0.25 : (index % 2) * 0.5
        frames.push(square(x, firstY + Math.floor(index / 2) * 0.5, 0.5))
      }
    }
    return frames
  }

  let y = 0
  for (let start = 0; start < count; start += 3) {
    const focusSlot = focusedIndex - start
    const focusedRow = focusSlot >= 0 && focusSlot < 3
    for (let slot = 0; slot < Math.min(3, count - start); slot++) {
      if (!focusedRow) {
        frames.push(square(slot * third, y, third))
      } else if (slot === focusSlot) {
        frames.push(square(focusSlot === 0 ? 0 : third, y, 2 * third))
      } else {
        const smallSlot = slot < focusSlot ? slot : slot - 1
        frames.push(square(focusSlot === 0 ? 2 * third : 0, y + smallSlot * third, third))
      }
    }
    y += focusedRow ? 2 * third : third
  }
  return frames
}

function near(a: number, b: number): boolean {
  return Math.abs(a - b) < EDGE_TOLERANCE
}

function cornersFor(frame: CallGridFrame, geometry: CallGridGeometry): CallGridCorners {
  const corners = new CallGridCorners()
  const right = frame.x + frame.width
  const bottom = frame.y + frame.height
  const atLeft = near(frame.x, geometry.contentLeft)
  const atTop = near(frame.y, geometry.contentTop)
  const atRight = near(right, geometry.contentRight)
  const atBottom = near(bottom, geometry.contentBottom)
  corners.topLeft = atLeft && atTop ? CORNER_RADIUS : 0
  corners.topRight = atRight && atTop ? CORNER_RADIUS : 0
  corners.bottomLeft = atLeft && atBottom ? CORNER_RADIUS : 0
  corners.bottomRight = atRight && atBottom ? CORNER_RADIUS : 0
  return corners
}

export function calculateCallGridGeometry(containerWidth: number, containerHeight: number, screenWidth: number,
  screenHeight: number, participantCount: number, focusedIndex: number): CallGridGeometry {
  const geometry = new CallGridGeometry()
  const safeHeight = containerHeight > 0 ? containerHeight : screenHeight
  geometry.captionTop = MIN_CAPTION_TOP * safeHeight / DESIGN_HEIGHT
  if (participantCount <= 0 || containerWidth <= 0 || safeHeight <= 0) {
    return geometry
  }

  const focusMode = focusedIndex >= 0 && focusedIndex < participantCount
  const mosaic = mosaicFrames(participantCount, focusMode ? focusedIndex : -1)
  let mosaicHeight = 0
  mosaic.forEach((frame: CallGridFrame): void => {
    mosaicHeight = Math.max(mosaicHeight, frame.y + frame.height)
  })
  const topAnchor = TOP_ANCHOR * safeHeight / DESIGN_HEIGHT
  const baseGridWidth = Math.min(screenWidth, screenHeight) - SIDE_MARGIN * 2
  const gridWidth = Math.max(0, Math.min(containerWidth, baseGridWidth, (safeHeight - topAnchor) / mosaicHeight))
  const xOffset = (containerWidth - gridWidth) / 2
  const frames = mosaic.map((frame: CallGridFrame): CallGridFrame => frameFromEdges(
    xOffset + frame.x * gridWidth,
    topAnchor + frame.y * gridWidth,
    xOffset + (frame.x + frame.width) * gridWidth,
    topAnchor + (frame.y + frame.height) * gridWidth))

  geometry.frames = frames
  geometry.columns = participantCount === 1 ? 1 : (participantCount > 4 || focusMode ? 3 : 2)
  geometry.rows = participantCount > 4
    ? Math.ceil(participantCount / 3) + (focusMode ? 1 : 0)
    : (participantCount > 2 || (participantCount === 2 && focusMode) ? 2 : 1)
  geometry.isFocusMode = focusMode
  geometry.contentLeft = frames[0].x
  geometry.contentTop = frames[0].y
  frames.forEach((frame: CallGridFrame): void => {
    geometry.contentLeft = Math.min(geometry.contentLeft, frame.x)
    geometry.contentTop = Math.min(geometry.contentTop, frame.y)
    geometry.contentRight = Math.max(geometry.contentRight, frame.x + frame.width)
    geometry.contentBottom = Math.max(geometry.contentBottom, frame.y + frame.height)
  })
  geometry.captionTop = Math.max(geometry.captionTop, geometry.contentBottom + CAPTION_GAP)
  geometry.corners = frames.map((frame: CallGridFrame): CallGridCorners => cornersFor(frame, geometry))
  return geometry
}
