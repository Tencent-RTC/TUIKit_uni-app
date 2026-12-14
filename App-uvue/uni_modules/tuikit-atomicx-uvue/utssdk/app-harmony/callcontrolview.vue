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
  import { CallControlNativeView } from '@/uni_modules/tuikit-atomicx-uvue'

  type CallControlViewData = {
    nativeView: CallControlNativeView | null,
    disposed: boolean,
  }
  // #endif

  export default {
    name: "call-control-view",
    emits: ['buttontap', 'surfacetap', 'insetchange'],
    props: {
      "panelData": {
        type: String,
        default: ""
      }
    },
    // #ifdef APP-HARMONY
    data(): CallControlViewData {
      return {
        nativeView: null as CallControlNativeView | null,
        disposed: false,
      }
    },
    watch: {
      "panelData": {
        handler(newValue: string) {
          if (this.disposed) return
          this.nativeView?.update(newValue)
        },
        immediate: true
      }
    },
    methods: {
      onviewinit(e: UniNativeViewInitEvent) {
        if (this.disposed) return
        const view = new CallControlNativeView(e.detail.element)
        view.setCallbacks(
          (key: string): void => {
            const data: UTSJSONObject = {} as UTSJSONObject
            data['key'] = key
            this.$emit('buttontap', data)
          },
          (): void => {
            this.$emit('surfacetap')
          },
          (bottom: number): void => {
            const data: UTSJSONObject = {} as UTSJSONObject
            data['bottom'] = bottom
            this.$emit('insetchange', data)
          }
        )
        view.mount()
        this.nativeView = view
        this.nativeView?.update(this.panelData)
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
