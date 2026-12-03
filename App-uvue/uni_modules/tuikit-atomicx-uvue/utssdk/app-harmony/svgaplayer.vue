<template>
  <view class="defaultStyles"> </view>
</template>
<script lang="uts">
  /**
   * 鸿蒙版 svga-player：路线 🅐 最小通编译空壳。
   *
   * 和 Android/iOS 侧对齐使用 .vue 后缀，HBuilderX 据此把它登记为 UTS 原生
   * 组件并生成 `SvgaPlayerElement` 类型，供上层 livekit-uvue 的
   * `import { SvgaPlayerElement } from 'uts.sdk.modules.tuikitAtomicxUvue'` 消费。
   *
   * 当前行为：startPlay 立即派发 onFinished（避免上层队列卡住），
   * 真实渲染待 ohpm `@tencentcloud/tcgiftplayerkit` 就绪后再接入。
   */
  const SVGA_TAG = 'SvgaPlayer[harmony-stub]'

  export default {
    name: 'svga-player',
    emits: ['onFinished'],
    expose: ['startPlay', 'stopPlay'],
    methods: {
      startPlay(url: string) {
        console.warn(`${SVGA_TAG} startPlay stub, url: ${url}`)
        this.$emit('onFinished')
      },
      stopPlay() {
        console.warn(`${SVGA_TAG} stopPlay stub`)
      },
    },
    created() {
      console.warn(`${SVGA_TAG} created`)
    },
    unmounted() {
      console.warn(`${SVGA_TAG} unmounted`)
    },
  }
</script>

<style>
  /* 定义默认样式值, 组件使用者没有配置时使用 */
  .defaultStyles {
    background-color: white;
  }
</style>
