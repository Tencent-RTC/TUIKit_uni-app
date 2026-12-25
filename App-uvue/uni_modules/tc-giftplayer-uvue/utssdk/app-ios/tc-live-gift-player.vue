<template>
  <view class="defaultStyles"></view>
</template>
<script lang="uts">
  import { UIView } from 'UIKit'

  const TAG = "TCLiveGiftPlayer"

  export default {
    name: "tc-live-gift-player",
    emits: ['started', 'finished', 'failed'],
    expose: ['startPlay', 'stopPlay', 'updateBottomInset'],
    methods: {
      startPlay(url : string) {
        console.log(`${TAG} startPlay, url: ${url}`)
        this.$el.startPlay(url)
      },
      stopPlay() {
        console.log(`${TAG} stopPlay`)
        this.$el.stopPlay()
      },
      updateBottomInset(insetPx : number) {
        this.$el.updateBottomInset(CGFloat(insetPx))
      }
    },
    NVLoad() : TCLiveGiftPlayerView {
      const view = new TCLiveGiftPlayerView()
      view.delegate = new InnerDelegate(this)
      return view
    },
    NVUnloaded() {
      this.$el.stopPlay()
    },
    unmounted() {
      console.log(`${TAG} unmounted`)
    }
  }

  class InnerDelegate implements TCLiveGiftPlayerViewDelegate {
    private comp : UTSComponent<TCLiveGiftPlayerView>

    constructor(comp : UTSComponent<TCLiveGiftPlayerView>) {
      this.comp = comp
      super.init()
    }

    tcLiveGiftPlayerDidStart() {
      this.comp.$emit("started")
    }
    tcLiveGiftPlayerDidFinish() {
      this.comp.$emit("finished")
    }
    tcLiveGiftPlayerDidFail(message : string) {
      this.comp.$emit("failed", tcLiveGiftFailedDetail(message))
    }
  }
</script>

<style>
  .defaultStyles {
    background-color: transparent;
  }
</style>
