<template>
  <view class="defaultStyles"></view>
</template>
<script lang="uts">
  export default {
    name: "tc-live-gift-player",
    emits: ['started', 'finished', 'failed'],
    expose: ['startPlay', 'stopPlay', 'updateBottomInset'],
    methods: {
      startPlay(url: string) {
        console.log(`TCLiveGiftPlayer harmony stub startPlay, url: ${url}`)
        this.$emit('failed', { message: 'not_supported_on_harmony' })
      },
      stopPlay() {
        // no-op
      },
      updateBottomInset(insetPx: number) {
        // no-op
      }
    }
  }
</script>
<style>
  .defaultStyles {
    background-color: transparent;
  }
</style>
