/**
 * SvgaAnimationRender —— 鸿蒙端 SVGA 礼物动画的 ArkUI 侧实现
 *
 * 对应：
 *   Android: kotlin/live/SVGAAnimationView.kt
 *   iOS:    swift/live/SVGAAnimationView.swift
 *
 * 播放内核为 @tencentcloud/tcgiftplayerkit（TCGiftPlayer + TCGiftPlayerView）：
 * 纯 ArkTS 解析（taskpool）+ Canvas 渲染，不使用 @tb-open/svga。
 * 弃用 @tb-open/svga 的原因：其 native 解析/解码层在真机上 pixmap pointer is nullptr
 * 不出图，且无更新版本（详见 harmony/live/CODE_MAP.md）。
 *
 * 承载内容（和 Android/iOS 等价）：
 *   - 持有 TCGiftPlayer（一个播放器对应一个渲染表面与一次播放请求）
 *   - startAnimation(url) / stopAnimation() / setOnFinished(cb) 转发
 *   - finished 与 failed 都上报 onFinished，由上层 GiftPlayer 推进礼物队列
 *     （kit 保证每次请求至多一个 finished/failed，stop() 抑制过期事件）
 *
 * 鸿蒙 uni-app x 原生视图集成硬约束：
 *   - ArkUI 的 UI 必须在 ArkTS 侧用 @Builder / @Component 描述
 *   - UTS 不能 extends @Component，必须通过 UniNativeViewElement.bindHarmonyWrappedBuilder
 *     把 ArkUI Builder 挂到原生视图层级
 *   - 因此 Android / iOS 的 NVLoad 模式鸿蒙不可用
 *
 * 不在本文件：
 *   UTS 桥壳 SvgaCoreView 留在 ../../index.uts
 */

import {
  TCGiftPlayer,
  TCGiftPlayerView,
  TCGiftPlaybackEvent,
  TCGiftPlaybackEventType,
} from '@tencentcloud/tcgiftplayerkit'

const TAG = '[UTS-Harmony-Svga]'

/** 传给 ArkUI Builder 的参数：渲染组件需要的 TCGiftPlayer 实例 */
export class SvgaViewParams {
  readonly player: TCGiftPlayer

  constructor(player: TCGiftPlayer) {
    this.player = player
  }
}

@Component
struct SvgaAnimationRenderer {
  // 与 TCGiftPlayerKit 的 TCGiftPlayerView 用法一致：普通成员，由 Builder 构造时传入。
  // 画布尺寸跟随原生视图（播放时 750rpx，隐藏时 0）；Canvas onAreaChange 驱动
  // 内部 SVGAPlayer 在尺寸就绪后自动开播，无需上层等待。
  player?: TCGiftPlayer

  build() {
    TCGiftPlayerView({ player: this.player })
      .width('100%')
      .height('100%')
  }
}

@Builder
export function buildSvgaAnimation(params: ESObject) {
  SvgaAnimationRenderer({ player: params.player as TCGiftPlayer })
}

/**
 * 业务类（对标 Android kotlin/live/SVGAAnimationView.kt）
 *
 * 职责：
 *   - 承接桥壳 startAnimation(url) / stopAnimation() / setOnFinished(cb)
 *   - url 为沙箱绝对路径（giftService 已下载），或远程 https URL（下载失败兜底，
 *     此时由 kit 内置下载器处理）
 *
 * 不含：UTS 侧 UniNativeViewElement 相关逻辑，那部分在 ../../index.uts::SvgaCoreView 桥壳
 */
export class SvgaAnimationRender {
  private player: TCGiftPlayer = new TCGiftPlayer()
  private onFinished: (() => void) | null = null
  private disposed: boolean = false

  getPlayer(): TCGiftPlayer {
    return this.player
  }

  isDisposed(): boolean {
    return this.disposed
  }

  setOnFinished(cb: () => void): void {
    if (this.disposed) return
    this.onFinished = cb
  }

  startAnimation(url: string): void {
    if (this.disposed) return
    // url 已声明为非空 string，无需 ?? '' / toString 兜底
    const trimmed: string = url
    if (trimmed.length === 0) {
      console.warn(`${TAG} startAnimation url empty, trigger onFinished immediately`)
      const cb = this.onFinished
      if (cb !== null) cb()
      return
    }
    console.log(`${TAG} startAnimation url=${trimmed}`)
    this.player.playURL(trimmed, (event: TCGiftPlaybackEvent): void => {
      if (event.type === TCGiftPlaybackEventType.started) {
        return
      }
      // finished / failed 统一上报完成，失败也由上层推进队列，避免卡死后续礼物
      if (event.type === TCGiftPlaybackEventType.failed) {
        console.error(`${TAG} playback failed: ${event.error?.message ?? ''}`)
      } else {
        console.log(`${TAG} playback finished`)
      }
      const cb = this.onFinished
      if (cb !== null) cb()
    })
  }

  stopAnimation(): void {
    if (this.disposed) return
    this.player.stop()
  }

  destroy(): void {
    if (this.disposed) return
    this.disposed = true
    this.player.stop()
    this.onFinished = null
  }
}
