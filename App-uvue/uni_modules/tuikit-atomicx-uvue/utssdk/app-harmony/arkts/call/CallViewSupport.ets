import display from '@ohos.display'
import window from '@ohos.window'

const FILE_URI_PREFIX: string = 'file://'
const HTTP_PREFIX: string = 'http://'
const HTTPS_PREFIX: string = 'https://'
const RPX_PER_SCREEN: number = 750
const VP_PER_SCREEN: number = 375
const JSON_UNWRAP_LIMIT: number = 3

export class ScreenSizeVp {
  width: number = VP_PER_SCREEN
  height: number = 812
}

export function normalizeImageSource(path: string): string {
  if (path.length === 0) {
    return ''
  }
  if (path.startsWith(FILE_URI_PREFIX) || path.startsWith(HTTP_PREFIX) || path.startsWith(HTTPS_PREFIX)) {
    return path
  }
  if (path.startsWith('/')) {
    return `${FILE_URI_PREFIX}${path}`
  }
  return path
}

export function rpxToVp(value: number): number {
  return value * VP_PER_SCREEN / RPX_PER_SCREEN
}

export function readScreenSizeVp(): ScreenSizeVp {
  const size = new ScreenSizeVp()
  try {
    const screen = display.getDefaultDisplaySync()
    const density = screen.densityPixels > 0 ? screen.densityPixels : 1
    if (screen.width > 0 && screen.height > 0) {
      size.width = screen.width / density
      size.height = screen.height / density
    }
  } catch (e) {
    console.error('[UTS-Harmony-CallView] read display failed', e)
  }
  return size
}

export function readTopInsetVp(win: window.Window): number {
  try {
    const area = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM)
    const screen = display.getDefaultDisplaySync()
    const density = screen.densityPixels > 0 ? screen.densityPixels : 1
    const logical = area.topRect.height / density
    return logical > 0 ? logical : 0
  } catch (e) {
    console.error('[UTS-Harmony-CallView] read top avoid area failed', e)
    return 0
  }
}

export function parseStringMap(text: string): Map<string, string> {
  const result = new Map<string, string>()
  let current: Object | null = text
  for (let i = 0; i < JSON_UNWRAP_LIMIT && typeof current === 'string'; i++) {
    const raw = current as string
    if (raw.length === 0) {
      return result
    }
    try {
      current = JSON.parse(raw) as Object
    } catch (e) {
      return result
    }
  }
  if (current === null || typeof current !== 'object' || Array.isArray(current)) {
    return result
  }
  const record = current as Record<string, Object>
  Object.keys(record).forEach((key: string): void => {
    const value = record[key]
    if (typeof value === 'string') {
      result.set(key, value as string)
    }
  })
  return result
}
