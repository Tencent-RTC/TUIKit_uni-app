<template>
    <view class="defaultStyles"> </view>
</template>
<script lang="uts">
    /**
     * room-core-view：单路参会者视频渲染（对应 atomicx-core 的 RoomParticipantView）。
     * 网格 / 分页 / 悬浮窗 / 头像 / 昵称等全部由 tuikit-room 的 RoomView（nvue）管理，原生侧只负责渲染这一路视频。
     * 与 app-android/roomcoreview.vue 的 props / 事件完全一致。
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
            // 圆角（dp）。nvue 的 CSS 不会裁剪原生 view，只能在原生侧裁
            "cornerRadius": {
                type: Number,
                default: 0
            }
        },
        /**
         * onTap：屏幕共享画面被单击（摄像头流不拦截触摸，点击由上层处理）
         */
        emits: ['onTap'],
        watch: {
            "roomID": {
                handler(newValue : String, oldValue : String) {
                    this.$el.setRoomID(newValue as Any)
                },
                immediate: true
            },
            "userID": {
                handler(newValue : String, oldValue : String) {
                    this.$el.setUserID(newValue as Any)
                },
                immediate: true
            },
            "streamType": {
                handler(newValue : Number, oldValue : Number) {
                    this.$el.setStreamType(newValue as Any)
                },
                immediate: true
            },
            "fillMode": {
                handler(newValue : Number, oldValue : Number) {
                    this.$el.setFillMode(newValue as Any)
                },
                immediate: true
            },
            "active": {
                // 不能写成 Boolean：UTS 会生成 `__newValue as! Bool`，nvue 更新属性时拿到的不是 Bool 就直接崩溃
                // （远端开屏幕共享、新建/切换格子时复现）。这里按 Any 透传，由 Swift 的 setActive 容错解析。
                handler(newValue : Any, oldValue : Any) {
                    this.$el.setActive(newValue)
                },
                immediate: true
            },
            "cornerRadius": {
                handler(newValue : Number, oldValue : Number) {
                    this.$el.setCornerRadius(newValue as Any)
                },
                immediate: true
            }
        },
        NVLoad() : RoomParticipantView {
            let view = new RoomParticipantView()
            view.setOnTapListener(new InnerTapListener(this))
            return view
        },
        NVLoaded() {
            this.$el.setRoomID(this.roomID as Any)
            this.$el.setStreamType(this.streamType as Any)
            this.$el.setFillMode(this.fillMode as Any)
            this.$el.setCornerRadius(this.cornerRadius as Any)
            this.$el.setUserID(this.userID as Any)
            this.$el.setActive(this.active as Any)
        },
        methods: {
        }
    }

    class InnerTapListener implements RoomParticipantTapListener {
        private comp : UTSComponent<RoomParticipantView>

        constructor(comp : UTSComponent<RoomParticipantView>) {
            this.comp = comp
            super.init()
        }

        onTap() {
            this.comp.$emit("onTap")
        }
    }
</script>

<style>
    .defaultStyles {
        width: 100%;
        height: 100%;
        background-color: transparent;
    }
</style>
