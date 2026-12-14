<template>
  <!-- #ifdef APP-HARMONY -->
  <native-view @init="onviewinit"></native-view>
  <!-- #endif -->
  <!-- #ifndef APP-HARMONY -->
  <view class="defaultStyles"></view>
  <!-- #endif -->
</template>
<script lang="uts">
  // #ifdef APP-HARMONY
  import { SvgaCoreView } from '@/uni_modules/tuikit-atomicx-uvue'

  type SvgaPlayerData = {
    nativeView: SvgaCoreView | null,
    disposed: boolean,
  }
  // #endif

  export default {
    name: "svga-player",
    /**
     * 对齐 Android svgaplayer.vue 的事件与方法声明。
     * 上层 GiftPlayer 通过 ref 调 startPlay/stopPlay，通过 @onFinished 监听结束。
     */
    emits: ['onFinished'],
    expose: ['startPlay', 'stopPlay'],
    // #ifdef APP-HARMONY
    data(): SvgaPlayerData {
      return {
        nativeView: null as SvgaCoreView | null,
        disposed: false,
      }
    },
    methods: {
      onviewinit(e: UniNativeViewInitEvent) {
        if (this.disposed) return
        const view = new SvgaCoreView(e.detail.element)
        view.setOnFinished((): void => {
          this.$emit('onFinished')
        })
        view.mount()
        this.nativeView = view
      },
      startPlay(url: string) {
        if (this.disposed) return
        this.nativeView?.startAnimation(url)
      },
      stopPlay() {
        if (this.disposed) return
        this.nativeView?.stopAnimation()
      }
    },
    unmounted() {
      this.disposed = true
      const v = this.nativeView
      this.nativeView = null
      v?.destroy()
    }
    // #endif
  }
</script>
<style>
  .defaultStyles {
    width: 100%;
    height: 100%;
    background-color: transparent;
  }
</style>
