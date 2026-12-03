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
  import { LiveCoreView } from '@/uni_modules/tuikit-atomicx-uvue'

  type LiveCoreViewData = {
    coreView: LiveCoreView | null,
    disposed: boolean,
  }
  // #endif

  export default {
    name: "live-core-view",
    props: {
      liveID: {
        type: String,
        default: ""
      },
      viewType: {
        type: String,
        default: "PLAY_VIEW"
      },
    },
    // #ifdef APP-HARMONY
    data(): LiveCoreViewData {
      return {
        coreView: null as LiveCoreView | null,
        disposed: false,
      }
    },
    watch: {
      liveID: {
        handler(newValue: string) {
          if (this.disposed) return
          this.coreView?.update(newValue, this.viewType)
        }
      },
      viewType: {
        handler(newValue: string) {
          if (this.disposed) return
          this.coreView?.update(this.liveID, newValue)
        }
      },
    },
    methods: {
      onviewinit(e: UniNativeViewInitEvent) {
        if (this.disposed) return
        this.coreView = new LiveCoreView(e.detail.element)
        this.coreView?.update(this.liveID, this.viewType)
      }
    },
    unmounted() {
      this.disposed = true
      const v = this.coreView
      this.coreView = null
      v?.destroy()
    }
    // #endif
  }
</script>
<style>
  .defaultStyles {
    background-color: black;
  }
</style>
