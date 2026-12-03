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
  import { CameraTestView } from '@/uni_modules/tuikit-atomicx-uvue'

  type CameraTestViewData = {
    nativeView: CameraTestView | null,
    disposed: boolean,
  }
  // #endif

  export default {
    name: "camera-test-view",
    props: {
      "viewID": {
        type: String,
        default: ""
      },
      "cornerRadius": {
        type: Number,
        default: 0
      }
    },
    // #ifdef APP-HARMONY
    data(): CameraTestViewData {
      return {
        nativeView: null as CameraTestView | null,
        disposed: false,
      }
    },
    watch: {
      "viewID": {
        handler(newValue: string) {
          this.sync()
        }
      },
      "cornerRadius": {
        handler(newValue: number) {
          this.sync()
        }
      }
    },
    methods: {
      onviewinit(e: UniNativeViewInitEvent) {
        if (this.disposed) return
        this.nativeView = new CameraTestView(e.detail.element)
        this.sync()
        this.nativeView?.mount()
      },
      sync() {
        if (this.disposed) return
        this.nativeView?.update(this.viewID, this.cornerRadius)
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
