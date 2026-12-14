/**
 * TUIVideoView —— 鸿蒙端最小的视频渲染目标
 *
 * 对应：
 *   Android: kotlin/TUIVideoView.kt（TXCloudVideoView 子类）
 *   iOS:     swift/TUIVideoView.swift（透明、裁剪子内容的 UIView）
 *
 * 鸿蒙引擎以 XComponent 的 id 字符串绑定渲染（view_converter.cc：OHOS 的 view 是 id 字符串，
 * 同一个 id 始终映射为同一个视图），所以这里是一个 SURFACE 类型、绑定 liteavsdk 的 XComponent，
 * id 由使用方传入，加载完成后通知使用方，销毁时通知释放。
 * 与 atomicxcore 内部 CallParticipantView 的 XComponent 写法一致。
 */

@Component
export struct TUIVideoView {
  viewId: string = ''
  controller: XComponentController = new XComponentController()
  onViewReady: (viewId: string) => void = (viewId: string) => {}
  onViewReleased: (viewId: string) => void = (viewId: string) => {}

  build() {
    XComponent({
      id: this.viewId,
      type: XComponentType.SURFACE,
      libraryname: 'liteavsdk',
      controller: this.controller
    })
      .onLoad(() => {
        this.onViewReady(this.viewId)
      })
      .onDestroy(() => {
        this.onViewReleased(this.viewId)
      })
      .width('100%')
      .height('100%')
  }
}
