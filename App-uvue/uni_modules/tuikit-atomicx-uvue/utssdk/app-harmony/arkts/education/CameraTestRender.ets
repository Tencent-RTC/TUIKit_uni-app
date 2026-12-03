/**
 * CameraTestRender —— 鸿蒙端课前摄像头预览的业务实现
 *
 * 对应：
 *   Android: kotlin/CameraTestRenderView.kt
 *   iOS:     swift/CameraTestRenderView.swift
 *
 * 行为与两端一致：
 *   - 视图挂载后登记自己的 viewID。`DeviceModule.startCameraTest` 的 `view` 直接传 viewID
 *     （鸿蒙引擎把它当 XComponent id），引擎侧不需要换算；Android/iOS 换的是 native 指针
 *   - XComponent 加载完成前启动预览没有渲染目标，../../index.uts 的 invokeAtomicApi 返回 -1 让调用方重试
 *   - 视图销毁时注销，避免留下失效引用
 *   - 圆角由视图自身裁剪
 */

import { TUIVideoView } from '../common/TUIVideoView'

const TAG = '[UTS-Harmony-CameraTest]'

const readyViewIDs: Set<string> = new Set<string>()

export function isCameraTestViewReady(viewID: string): boolean {
  return viewID.length > 0 && readyViewIDs.has(viewID)
}

@Observed
export class CameraTestHolder {
  viewID: string = ''
  cornerRadius: number = 0
}

@Component
struct CameraTestRenderer {
  @ObjectLink holder: CameraTestHolder

  build() {
    Stack() {
      if (this.holder.viewID.length > 0) {
        TUIVideoView({
          viewId: this.holder.viewID,
          onViewReady: (viewId: string) => {
            readyViewIDs.add(viewId)
            console.log(`${TAG} view ready viewID=${viewId}`)
          },
          onViewReleased: (viewId: string) => {
            readyViewIDs.delete(viewId)
            console.log(`${TAG} view released viewID=${viewId}`)
          }
        })
      }
    }
    .width('100%')
    .height('100%')
    .borderRadius(this.holder.cornerRadius)
    .clip(true)
    .backgroundColor(Color.Transparent)
  }
}

@Builder
export function buildCameraTest(params: ESObject) {
  CameraTestRenderer({ holder: params.holder as CameraTestHolder })
}

export class CameraTestRender {
  private holder: CameraTestHolder = new CameraTestHolder()
  private disposed: boolean = false

  getHolder(): CameraTestHolder {
    return this.holder
  }

  isDisposed(): boolean {
    return this.disposed
  }

  update(viewID: string, cornerRadius: number): void {
    if (this.disposed) return
    if (this.holder.cornerRadius != cornerRadius) {
      this.holder.cornerRadius = cornerRadius
    }
    if (this.holder.viewID != viewID) {
      this.holder.viewID = viewID
    }
  }

  destroy(): void {
    if (this.disposed) return
    this.disposed = true
    this.holder.viewID = ''
  }
}
