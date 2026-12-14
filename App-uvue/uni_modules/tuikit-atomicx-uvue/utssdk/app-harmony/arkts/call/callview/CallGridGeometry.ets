const SIDE_MARGIN: number = 24
const DESIGN_HEIGHT: number = 852
const TOP_ANCHOR: number = 114
const SINGLE_ROW_BOTTOM: number = 456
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

function matrixColumns(count: number): number {
  if (count === 1) {
    return 1
  }
  if (count === 2) {
    return 2
  }
  if (count === 3) {
    return 3
  }
  if (count === 4) {
    return 2
  }
  return 3
}

function focusColumns(count: number): number {
  return count <= 5 ? 4 : count - 1
}

function frameFromEdges(left: number, top: number, right: number, bottom: number): CallGridFrame {
  const frame = new CallGridFrame()
  const l = Math.round(left)
  const t = Math.round(top)
  frame.x = l
  frame.y = t
  frame.width = Math.round(right) - l
  frame.height = Math.round(bottom) - t
  return frame
}

function matrixFrames(count: number, gridWidth: number, xOffset: number, topAnchor: number,
  singleRowBottom: number, containerHeight: number): CallGridFrame[] {
  const columns = matrixColumns(count)
  const rows = Math.ceil(count / columns)
  const cellSide = gridWidth / columns
  let yStart = topAnchor
  if (rows === 1) {
    const centered = (topAnchor + singleRowBottom - cellSide) / 2
    yStart = Math.max(topAnchor, Math.min(centered, containerHeight - cellSide))
  }
  const frames: CallGridFrame[] = []
  for (let index = 0; index < count; index++) {
    const row = Math.floor(index / columns)
    const column = index % columns
    frames.push(frameFromEdges(
      xOffset + column * cellSide,
      yStart + row * cellSide,
      xOffset + (column + 1) * cellSide,
      yStart + (row + 1) * cellSide))
  }
  return frames
}

function focusFrames(count: number, focusedIndex: number, gridWidth: number, xOffset: number,
  topAnchor: number): CallGridFrame[] {
  const smallSide = gridWidth / focusColumns(count)
  let smallPosition = 0
  const frames: CallGridFrame[] = []
  for (let index = 0; index < count; index++) {
    if (index === focusedIndex) {
      frames.push(frameFromEdges(xOffset, topAnchor, xOffset + gridWidth, topAnchor + gridWidth))
      continue
    }
    const position = smallPosition
    smallPosition = smallPosition + 1
    frames.push(frameFromEdges(
      xOffset + position * smallSide,
      topAnchor + gridWidth,
      xOffset + (position + 1) * smallSide,
      topAnchor + gridWidth + smallSide))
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
  const minimumCaptionTop = MIN_CAPTION_TOP * safeHeight / DESIGN_HEIGHT
  if (participantCount <= 0 || containerWidth <= 0 || safeHeight <= 0) {
    geometry.captionTop = minimumCaptionTop
    return geometry
  }
  const topAnchor = TOP_ANCHOR * safeHeight / DESIGN_HEIGHT
  const singleRowBottom = SINGLE_ROW_BOTTOM * safeHeight / DESIGN_HEIGHT
  const focusMode = focusedIndex >= 0 && focusedIndex < participantCount
  const columns = focusMode ? focusColumns(participantCount) : matrixColumns(participantCount)
  const rows = focusMode ? 2 : Math.ceil(participantCount / columns)
  const baseGridWidth = Math.min(screenWidth, screenHeight) - SIDE_MARGIN * 2
  const availableHeight = Math.max(0, safeHeight - topAnchor)
  const heightLimitedWidth = focusMode ? availableHeight / (1 + 1 / columns) : availableHeight * columns / rows
  const gridWidth = Math.max(0, Math.min(baseGridWidth, heightLimitedWidth))
  const xOffset = (containerWidth - gridWidth) / 2
  const frames = focusMode
    ? focusFrames(participantCount, focusedIndex, gridWidth, xOffset, topAnchor)
    : matrixFrames(participantCount, gridWidth, xOffset, topAnchor, singleRowBottom, safeHeight)
  let left = Number.MAX_VALUE
  let top = Number.MAX_VALUE
  let right = -Number.MAX_VALUE
  let bottom = -Number.MAX_VALUE
  frames.forEach((frame: CallGridFrame): void => {
    left = Math.min(left, frame.x)
    top = Math.min(top, frame.y)
    right = Math.max(right, frame.x + frame.width)
    bottom = Math.max(bottom, frame.y + frame.height)
  })
  geometry.frames = frames
  geometry.columns = columns
  geometry.rows = rows
  geometry.isFocusMode = focusMode
  geometry.contentLeft = left
  geometry.contentTop = top
  geometry.contentRight = right
  geometry.contentBottom = bottom
  geometry.captionTop = Math.max(minimumCaptionTop, bottom + CAPTION_GAP)
  geometry.corners = frames.map((frame: CallGridFrame): CallGridCorners => cornersFor(frame, geometry))
  return geometry
}
