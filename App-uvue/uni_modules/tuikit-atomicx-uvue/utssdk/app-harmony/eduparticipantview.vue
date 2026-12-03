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
  import { EduParticipantView } from '@/uni_modules/tuikit-atomicx-uvue'

  type EduParticipantViewData = {
    nativeView: EduParticipantView | null,
    disposed: boolean,
  }
  // #endif

  export default {
    name: "edu-participant-view",
    props: {
      "roomID": {
        type: String,
        default: ""
      },
      "userID": {
        type: String,
        default: ""
      },
      "userName": {
        type: String,
        default: ""
      },
      "avatarURL": {
        type: String,
        default: ""
      },
      "nameCard": {
        type: String,
        default: ""
      },
      "hasStream": {
        type: Boolean,
        default: false
      },
      "streamType": {
        type: Number,
        default: 0
      },
      "fillMode": {
        type: Number,
        default: 0
      },
      "active": {
        type: Boolean,
        default: false
      },
      "cornerRadius": {
        type: Number,
        default: 0
      }
    },
    // #ifdef APP-HARMONY
    data(): EduParticipantViewData {
      return {
        nativeView: null as EduParticipantView | null,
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
      "userName": {
        handler(newValue: string) {
          this.sync()
        }
      },
      "avatarURL": {
        handler(newValue: string) {
          this.sync()
        }
      },
      "nameCard": {
        handler(newValue: string) {
          this.sync()
        }
      },
      "hasStream": {
        handler(newValue: boolean) {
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
        this.nativeView = new EduParticipantView(e.detail.element)
        this.sync()
        this.nativeView?.mount()
      },
      sync() {
        if (this.disposed) return
        this.nativeView?.update(
          this.roomID,
          this.userID,
          this.userName,
          this.avatarURL,
          this.nameCard,
          this.hasStream,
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
