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
  import { CallCoreView } from '@/uni_modules/tuikit-atomicx-uvue'

  type CallCoreViewData = {
    nativeView: CallCoreView | null,
    disposed: boolean,
  }
  // #endif

  export default {
    name: "call-core-view",
    emits: ['viewtap', 'captiontopchange'],
    expose: ['dispatchViewTap'],
    props: {
      "layoutTemplate": {
        type: String,
        default: "Grid"
      },
      "waitingAnimation": {
        type: String,
        default: ""
      },
      "volumeLevelIcons": {
        type: String,
        default: "{}"
      },
      "networkQualityIcons": {
        type: String,
        default: "{}"
      },
      "participantAvatars": {
        type: String,
        default: "{}"
      }
    },
    // #ifdef APP-HARMONY
    data(): CallCoreViewData {
      return {
        nativeView: null as CallCoreView | null,
        disposed: false,
      }
    },
    watch: {
      "layoutTemplate": {
        handler(newValue: string) {
          if (this.disposed) return
          this.nativeView?.setLayoutTemplate(newValue)
        }
      },
      "waitingAnimation": {
        handler(newValue: string) {
          if (this.disposed) return
          this.nativeView?.setWaitingAnimation(newValue)
        }
      },
      "volumeLevelIcons": {
        handler(newValue: string) {
          if (this.disposed) return
          this.nativeView?.setVolumeLevelIcons(newValue)
        }
      },
      "networkQualityIcons": {
        handler(newValue: string) {
          if (this.disposed) return
          this.nativeView?.setNetworkQualityIcons(newValue)
        }
      },
      "participantAvatars": {
        handler(newValue: string) {
          if (this.disposed) return
          this.nativeView?.setParticipantAvatars(newValue)
        }
      }
    },
    methods: {
      onviewinit(e: UniNativeViewInitEvent) {
        if (this.disposed) return
        const view = new CallCoreView(e.detail.element)
        view.setCallbacks(
          (): void => {
            this.$emit('viewtap')
          },
          (top: number): void => {
            this.$emit('captiontopchange', top)
          }
        )
        view.setLayoutTemplate(this.layoutTemplate)
        if (this.waitingAnimation.length > 0) {
          view.setWaitingAnimation(this.waitingAnimation)
        }
        view.setVolumeLevelIcons(this.volumeLevelIcons)
        view.setNetworkQualityIcons(this.networkQualityIcons)
        view.setParticipantAvatars(this.participantAvatars)
        view.mount()
        this.nativeView = view
      },
      dispatchViewTap(x: number, y: number) {
        if (this.disposed) return
        this.nativeView?.dispatchTapAt(x, y)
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
