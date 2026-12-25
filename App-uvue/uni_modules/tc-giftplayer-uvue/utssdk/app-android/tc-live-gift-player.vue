<template>
  <view class="defaultStyles"></view>
</template>
<script lang="uts">
  import TCLiveGiftPlayerView from "uts.sdk.modules.tcGiftplayerUvue.kotlin.TCLiveGiftPlayerView";
  import TCLiveGiftPlayerListener from "uts.sdk.modules.tcGiftplayerUvue.kotlin.TCLiveGiftPlayerListener";

  const TAG = "TCLiveGiftPlayer"

  export default {
    name: "tc-live-gift-player",
    emits: ['started', 'finished', 'failed'],
    expose: ['startPlay', 'stopPlay', 'updateBottomInset'],
    methods: {
      startPlay(url : string) {
        console.log(`${TAG} startPlay, url: ${url}`)
        this.$el?.startPlay(url)
      },
      stopPlay() {
        console.log(`${TAG} stopPlay`)
        this.$el?.stopPlay()
      },
      updateBottomInset(insetPx : number) {
        this.$el?.updateBottomInset(insetPx.toInt())
      }
    },
    NVLoad() : TCLiveGiftPlayerView {
      const view = new TCLiveGiftPlayerView($androidContext!)
      view.setListener(new InnerListener(this))
      return view
    },
    NVUnloaded() {
      this.$el?.setListener(null)
      this.$el?.stopPlay()
    },
    unmounted() {
      console.log(`${TAG} unmounted`)
    }
  }

  class InnerListener extends TCLiveGiftPlayerListener {
    private comp : UTSComponent<TCLiveGiftPlayerView>

    constructor(comp : UTSComponent<TCLiveGiftPlayerView>) {
      super()
      this.comp = comp
    }

    override onStarted() {
      this.comp.$emit("started")
    }
    override onFinished() {
      this.comp.$emit("finished")
    }
    override onFailed(message : string) {
      this.comp.$emit("failed", message)
    }
  }
</script>

<style>
  .defaultStyles {
    background-color: transparent;
  }
</style>
