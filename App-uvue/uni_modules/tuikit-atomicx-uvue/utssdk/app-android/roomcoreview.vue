<template>
    <view class="defaultStyles"> </view>
</template>
<script lang="uts">
    import RoomParticipantView from 'uts.sdk.modules.atomicx.kotlin.RoomParticipantView';
    import RoomParticipantTapListener from 'uts.sdk.modules.atomicx.kotlin.RoomParticipantTapListener';

    /**
     * room-core-view：单路参会者视频渲染（对应 atomicx-core 的 RoomParticipantView）。
     * 网格 / 分页 / 悬浮窗 / 头像 / 昵称等全部由 tuikit-room 的 RoomView（nvue）管理，原生侧只负责渲染这一路视频。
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
         * 组件涉及的事件声明，只有声明过的事件，才能被正常发送
         * onTap：屏幕共享画面被单击（摄像头流不拦截触摸，点击由上层处理）
         */
        emits: ['onTap'],
        watch: {
            "roomID": {
                handler(newValue : String, oldValue : String) {
                    this.$el?.setRoomID(newValue)
                },
                immediate: true
            },
            "userID": {
                handler(newValue : String, oldValue : String) {
                    this.$el?.setUserID(newValue)
                },
                immediate: true
            },
            "streamType": {
                handler(newValue : Number, oldValue : Number) {
                    this.$el?.setStreamType(newValue)
                },
                immediate: true
            },
            "fillMode": {
                handler(newValue : Number, oldValue : Number) {
                    this.$el?.setFillMode(newValue)
                },
                immediate: true
            },
            "active": {
                handler(newValue : Boolean, oldValue : Boolean) {
                    this.$el?.setActive(newValue)
                },
                immediate: true
            },
            "cornerRadius": {
                handler(newValue : Number, oldValue : Number) {
                    this.$el?.setCornerRadius(newValue)
                },
                immediate: true
            }
        },
        NVLoad() : RoomParticipantView {
            let view = new RoomParticipantView($androidContext!)
            view.setRoomID(this.roomID)
            view.setStreamType(this.streamType)
            view.setFillMode(this.fillMode)
            view.setCornerRadius(this.cornerRadius)
            view.setUserID(this.userID)
            view.setActive(this.active)
            view.setOnTapListener(new InnerTapListener(this))
            return view;
        },
        methods: {
        }
    }

    class InnerTapListener extends RoomParticipantTapListener {
        private comp : UTSComponent<RoomParticipantView>;

        constructor(comp : UTSComponent<RoomParticipantView>) {
            super();
            this.comp = comp;
        }

        override onTap() {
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
