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
  import { EduLoadingView } from '@/uni_modules/tuikit-atomicx-uvue'

  type EduLoadingViewData = {
    nativeView: EduLoadingView | null,
    disposed: boolean,
  }
  // #endif

  export default {
    name: "edu-loading-view",
    props: {
      "visible": {
        type: Boolean,
        default: false
      },
      "text": {
        type: String,
        default: ""
      },
      "dark": {
        type: Boolean,
        default: false
      }
    },
    // #ifdef APP-HARMONY
    data(): EduLoadingViewData {
      return {
        nativeView: null as EduLoadingView | null,
        disposed: false,
      }
    },
    watch: {
      "visible": {
        handler(newValue: boolean) {
          this.sync()
        }
      },
      "text": {
        handler(newValue: string) {
          this.sync()
        }
      },
      "dark": {
        handler(newValue: boolean) {
          this.sync()
        }
      }
    },
    methods: {
      onviewinit(e: UniNativeViewInitEvent) {
        if (this.disposed) return
        this.nativeView = new EduLoadingView(e.detail.element)
        this.sync()
        this.nativeView?.mount()
      },
      sync() {
        if (this.disposed) return
        this.nativeView?.update(this.visible, this.text, this.dark)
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
