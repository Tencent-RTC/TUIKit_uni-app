<template>
    <view class="defaultStyles"> </view>
</template>
<script lang="uts">
    import CallRenderView from 'uts.sdk.modules.atomicx.kotlin.CallRenderView';
    import CallViewTapListener from 'uts.sdk.modules.atomicx.kotlin.CallViewTapListener';
    import CallCaptionTopListener from 'uts.sdk.modules.atomicx.kotlin.CallCaptionTopListener';
    import Log from "android.util.Log"

    const CALL_TAG = "CallRenderView"

    export default {
        name: "call-core-view",
        // 渲染区点击事件（方案 C）：原生 Grid 空隙 / Float 大窗点击时上抛，宿主据此切换控制栏显隐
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
                    console.log(`${CALL_TAG} layoutTemplate changed:`, newValue);
                    Log.i(CALL_TAG, "layoutTemplate changed: " + newValue)
                    this.$el?.setLayoutTemplate(newValue)
                },
                immediate: true
            },
            "waitingAnimation": {
                handler(newValue : String, oldValue : String) {
                    console.log(`${CALL_TAG} waitingAnimation changed:`, newValue);
                    Log.i(CALL_TAG, "waitingAnimation changed: " + newValue)
                    this.$el?.setWaitingAnimation(newValue)
                },
                immediate: true
            },
            "volumeLevelIcons": {
                handler(newValue: String, oldValue: String) {
                    console.log(`${CALL_TAG} volumeLevelIcons changed:`, newValue);
                    Log.i(CALL_TAG, "volumeLevelIcons changed: " + newValue)
                    this.$el?.setVolumeLevelIcons(newValue)
                },
                immediate: true
            },
            "networkQualityIcons": {
                handler(newValue: String, oldValue: String) {
                    console.log(`${CALL_TAG} networkQualityIcons changed:`, newValue);
                    Log.i(CALL_TAG, "networkQualityIcons changed: " + newValue)
                    this.$el?.setNetworkQualityIcons(newValue)
                },
                immediate: true
            },
            "participantAvatars": {
                handler(newValue: String, oldValue: String) {
                    console.log(`${CALL_TAG} participantAvatars changed:`, newValue);
                    Log.i(CALL_TAG, "participantAvatars changed: " + newValue)
                    this.$el?.setParticipantAvatars(newValue)
                },
                immediate: true
            }
        },
        created() {
            console.log(`${CALL_TAG} created`);
            Log.i(CALL_TAG, "created")
        },
        NVLoad() : CallRenderView {
            console.log(`${CALL_TAG} NVLoad`);
            Log.i(CALL_TAG, "NVLoad")

            let callView = new CallRenderView($androidContext!)

            callView.setLayoutTemplate(this.layoutTemplate)

            callView.setViewTapListener(new InnerCallViewTapListener(this))

            callView.setCaptionTopListener(new InnerCallCaptionTopListener(this))

            if (this.waitingAnimation != "") {
                callView.setWaitingAnimation(this.waitingAnimation)
            }

            callView.setVolumeLevelIcons(this.volumeLevelIcons)
            callView.setNetworkQualityIcons(this.networkQualityIcons)
            callView.setParticipantAvatars(this.participantAvatars)

            return callView;
        },
        NVLoaded() {
            console.log(`${CALL_TAG} NVLoaded`);
            Log.i(CALL_TAG, "NVLoaded")
        },
        NVLayouted() {
            console.log(`${CALL_TAG} NVLayouted`);
            Log.i(CALL_TAG, "NVLayouted")
        },
        NVBeforeUnload() {
            console.log(`${CALL_TAG} NVBeforeUnload`);
            Log.i(CALL_TAG, "NVBeforeUnload")
        },
        NVUnloaded() {
            console.log(`${CALL_TAG} NVUnloaded`);
            Log.i(CALL_TAG, "NVUnloaded")
        },
        unmounted() {
            console.log(`${CALL_TAG} unmounted`);
            Log.i(CALL_TAG, "unmounted")
        },
        methods: {
            // 宿主（控制面板空隙点击）把坐标转发进来，交由原生 CallRenderView 合成触摸事件做 hitTest，
            // 等价于直接点在被面板遮挡的原生画面上（格子聚焦 / 大小窗切换）。
            dispatchViewTap(x : number, y : number) {
                this.$el?.dispatchTapAt(x, y)
            }
        }
    }

    class InnerCallViewTapListener extends CallViewTapListener {
        private comp : UTSComponent<CallRenderView>;

        constructor(comp : UTSComponent<CallRenderView>) {
            super();
            this.comp = comp;
        }

        override onViewTap() {
            this.comp.$emit("viewtap")
        }
    }

    class InnerCallCaptionTopListener extends CallCaptionTopListener {
        private comp : UTSComponent<CallRenderView>;

        constructor(comp : UTSComponent<CallRenderView>) {
            super();
            this.comp = comp;
        }

        override onCaptionTopChanged(topLogicalPx : Float) {
            this.comp.$emit("captiontopchange", topLogicalPx)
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