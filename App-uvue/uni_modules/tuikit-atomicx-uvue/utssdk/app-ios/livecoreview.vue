<template>
    <view class="defaultStyles"> </view>
</template>
<script lang="uts">
    import { UIView } from 'UIKit';

    const STREAM_TAG : String = "AtomicLiveView"

    export default {
        name: "live-core-view",
        props: {
            "liveID": {
                type: String,
                default: ""
            },
            "viewType": {
                type: String,
                default: "PLAY_VIEW"
            },
            "playEnabled": {
                type: Boolean,
                default: true
            },
        },
        watch: {
            "playEnabled": {
                handler(newValue : Boolean, oldValue : Boolean) {
                    this.$el.updatePlayEnabled(newValue as Any)
                },
                immediate: true
            },
            "liveID": {
                handler(newValue : String, oldValue : String) {
                    console.log(`${STREAM_TAG} liveID newValue, ${newValue}`);
                    this.$el.updateRenderView(newValue as Any)
                },
                immediate: true
            },
            "viewType": {
                handler(newValue : String, oldValue : String) {
                    console.log(`${STREAM_TAG} viewType newValue, ${newValue}`);
                    this.$el.updateViewType(newValue as Any)
                },
                immediate: true
            },
        },
        created() {
            console.log(`${STREAM_TAG} created`);
        },
        NVBeforeLoad() {
        },
        NVLoad() : AtomicLiveRenderView {
            let streamView = new AtomicLiveRenderView();
            console.log(`${STREAM_TAG} NVLoad, ${streamView}, ${this.liveID}`);
            return streamView;
        },
        NVLoaded() {
            console.log(`${STREAM_TAG} NVLoaded, ${this.liveID}`);
            // 先设置 viewType，再设置 liveID：liveID 一旦设置就会订阅事件并绑定渲染 view，
            // 此时必须已经知道是 AtomicPusher 还是 AtomicPlayer。
            this.$el.updateViewType(this.viewType as Any)
            this.$el.updatePlayEnabled(this.playEnabled as Any)
            if (this.liveID.length > 0) {
                this.$el.updateRenderView(this.liveID as Any);
            }
        },
        NVLayouted() {
        },
        NVUnloaded() {
            console.log(`${STREAM_TAG} NVUnloaded`);
        },
        unmounted() {
            console.log(`${STREAM_TAG} unmounted`);
        }
    }
</script>

<style>
    /* 定义默认样式值, 组件使用者没有配置时使用 */
    .defaultStyles {
        background-color: white;
    }
</style>
