<template>
    <view class="defaultStyles"> </view>
</template>
<script lang="uts">
    import { UIView } from 'UIKit';

    export default {
        name: "call-core-view",
        emits: ['viewtap', 'captiontopchange'],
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
        watch: {
            "layoutTemplate": {
                handler(newValue : String, oldValue : String) {
                    this.$el.setLayoutTemplate(newValue)
                },
                immediate: true
            },
            "waitingAnimation": {
                handler(newValue : String, oldValue : String) {
                    this.$el.setWaitingAnimation(newValue as Any)
                },
                immediate: true
            },
            "volumeLevelIcons": {
                handler(newValue : String, oldValue : String) {
                    this.$el.setVolumeLevelIcons(newValue as Any)
                },
                immediate: true
            },
            "networkQualityIcons": {
                handler(newValue : String, oldValue : String) {
                    this.$el.setNetworkQualityIcons(newValue as Any)
                },
                immediate: true
            },
            "participantAvatars": {
                handler(newValue : String, oldValue : String) {
                    this.$el.setParticipantAvatars(newValue as Any)
                },
                immediate: true
            }
        },
        NVLoad() : CallRenderView {
            
            let callView = new CallRenderView();
            
            const that = this;
            callView.setViewTapListener((): void => {
                that.$emit("viewtap")
            })
            callView.setCaptionTopListener((top : number): void => {
                const data: Map<string, any> = new Map<string, any>()
                data.set('top', top)
                that.$emit("captiontopchange", data)
            })
            
            return callView;
        },
        NVLoaded() {
            
            this.$el.setLayoutTemplate(this.layoutTemplate as Any)
            
            if (this.waitingAnimation.length > 0) {
                this.$el.setWaitingAnimation(this.waitingAnimation as Any)
            }
            
            this.$el.setVolumeLevelIcons(this.volumeLevelIcons as Any)
            this.$el.setNetworkQualityIcons(this.networkQualityIcons as Any)
            this.$el.setParticipantAvatars(this.participantAvatars as Any)
        },
        methods: {
            // 宿主（控制面板空隙点击）把坐标转发进来，交由原生 CallRenderView 按坐标 hitTest 当前渲染子
            // view，等价于直接点在被面板遮挡的原生画面上（格子聚焦 / 大小窗切换）。
            dispatchViewTap(x : number, y : number) {
                this.$el.dispatchTapAt(x, y)
            }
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
