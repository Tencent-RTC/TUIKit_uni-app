<template>
    <view class="defaultStyles"> </view>
</template>
<script lang="uts">
    import AtomicLiveView from 'uts.sdk.modules.atomicx.kotlin.AtomicLiveView';
    import Log from "android.util.Log"

    const STREAM_TAG = "AtomicLiveView"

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
                    this.$el?.updatePlayEnabled(newValue)
                },
                immediate: true
            },
            "liveID": {
                handler(newValue : String, oldValue : String) {
                    console.log(`>>> ${STREAM_TAG} liveID newValue, ${newValue}`);
                    Log.e(STREAM_TAG, ">>> liveID newValue, " + newValue)
                    this.$el?.updateRenderView(newValue)
                },
                immediate: true // 创建时是否通过此方法更新属性，默认值为false
            },
            "viewType": {
                handler(newValue : String, oldValue : String) {
                    console.log(`${STREAM_TAG} viewType newValue, ${newValue}`);
                    this.$el?.updateViewType(newValue)
                },
                immediate: true
            },
        },
        created() {
            console.log(`${STREAM_TAG} created`);
            Log.e(STREAM_TAG, "created ")
        },
        NVLoad() : AtomicLiveView {
            // 直接读组件实例的 props：模块级变量被所有实例共享，且 NVLoad 时 watch 可能尚未赋值
            let streamView = new AtomicLiveView($androidContext!)
            streamView.updateViewType(this.viewType)
            streamView.updatePlayEnabled(this.playEnabled)
            streamView.updateRenderView(this.liveID)
            console.log(`>>> ${STREAM_TAG} NVLoad, liveID=${this.liveID}, viewType=${this.viewType}, ${streamView}`);
            Log.e(STREAM_TAG, ">>> NVLoad liveID=" + this.liveID + ", viewType=" + this.viewType)
            return streamView;
        },
        NVLoaded() {
            console.log(`${STREAM_TAG} NVLoaded`);
            Log.e(STREAM_TAG, "NVLoaded ")
        },
        NVLayouted() {
        },
        NVBeforeUnload() {
        },
        NVUnloaded() {
            console.log(`${STREAM_TAG} NVUnloaded`);
            Log.e(STREAM_TAG, "NVUnloaded ")
        },
        unmounted() {
            console.log(`${STREAM_TAG} unmounted`);
            Log.e(STREAM_TAG, "unmounted ")
        }
    }
</script>

<style>
    /* 定义默认样式值, 组件使用者没有配置时使用 */
    .defaultStyles {
        background-color: white;
    }
</style>
