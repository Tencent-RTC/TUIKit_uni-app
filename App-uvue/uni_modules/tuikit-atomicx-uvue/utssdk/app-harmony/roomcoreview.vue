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
  import { RoomCoreView } from '@/uni_modules/tuikit-atomicx-uvue'

  type RoomCoreViewData = {
    nativeView: RoomCoreView | null,
    disposed: boolean,
  }
  // #endif

  /**
   * room-core-view：单路参会者视频渲染（对应 atomicx-core 的 RoomParticipantView）。
   * 与 app-android/roomcoreview.vue、app-ios/roomcoreview.vue 的 props / 事件完全一致。
   * 网格 / 分页 / 悬浮窗 / 头像 / 昵称等全部由 roomkit-uvue 的 RoomView 管理，原生侧只负责渲染这一路视频。
   */
  export default {
    name: "room-core-view",
    props: {
      "roomID": {
        type: String,
        default: ""
      },
      "userID": {
        type: String,
        default: ""
      },
      // 0 = 摄像头，1 = 屏幕共享
      "streamType": {
        type: Number,
        default: 0
      },
      // 0 = 铺满裁切，1 = 完整显示
      "fillMode": {
        type: Number,
        default: 0
      },
      // false 时停止渲染，分页时屏幕外的 item 传 false
      "active": {
        type: Boolean,
        default: false
      },
      // 圆角（dp）。组件样式不会裁剪原生 view，只能在原生侧裁
      "cornerRadius": {
        type: Number,
        default: 0
      }
    },
    /**
     * 组件涉及的事件声明，只有声明过的事件，才能被正常发送
     * onTap：屏幕共享画面被单击（摄像头流不拦截触摸，点击由上层处理）
     */
    emits: ['onTap'],
    // #ifdef APP-HARMONY
    data(): RoomCoreViewData {
      return {
        nativeView: null as RoomCoreView | null,
        disposed: false,
      }
    },
    watch: {
      "roomID": {
        handler(newValue: string) {
          this.sync()
        }
      },
      "userID": {
        handler(newValue: string) {
          this.sync()
        }
      },
      "streamType": {
        handler(newValue: number) {
          this.sync()
        }
      },
      "fillMode": {
        handler(newValue: number) {
          this.sync()
        }
      },
      "active": {
        handler(newValue: boolean) {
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
        const view = new RoomCoreView(e.detail.element)
        view.setOnTap((): void => {
          this.$emit('onTap')
        })
        this.nativeView = view
        this.sync()
        view.mount()
      },
      sync() {
        if (this.disposed) return
        this.nativeView?.update(
          this.roomID,
          this.userID,
          this.streamType,
          this.fillMode,
          this.active,
          this.cornerRadius
        )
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
