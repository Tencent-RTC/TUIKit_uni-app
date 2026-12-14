<template>
    <view class="defaultStyles"> </view>
</template>
<script lang="uts">
    import CallControlView from 'uts.sdk.modules.atomicx.kotlin.CallControlView';
    import CallControlTapListener from 'uts.sdk.modules.atomicx.kotlin.CallControlTapListener';
    import Log from "android.util.Log"

    const CONTROL_TAG = "CallControlView"

    export default {
        name: "call-control-view",
        // buttontap：按钮点击，detail 为按钮 key；surfacetap：空隙点击（上抛宿主切沉浸态）；
        // insetchange：系统底部导航栏高度（逻辑 px）变化，宿主据此给面板容器预留等量高度
        emits: ['buttontap', 'surfacetap', 'insetchange'],
        props: {
            "panelData": {
                type: String,
                default: ""
            }
        },
        watch: {
            "panelData": {
                handler(newValue : String, oldValue : String) {
                    this.$el?.setPanelData(newValue)
                },
                immediate: true
            }
        },
        created() {
            Log.i(CONTROL_TAG, "created")
        },
        NVLoad() : CallControlView {
            Log.i(CONTROL_TAG, "NVLoad")
            let controlView = new CallControlView($androidContext!)
            controlView.setTapListener(new InnerCallControlTapListener(this))
            controlView.setPanelData(this.panelData)
            return controlView;
        },
        NVLoaded() {
            Log.i(CONTROL_TAG, "NVLoaded")
            this.$el?.setPanelData(this.panelData)
        },
        unmounted() {
            Log.i(CONTROL_TAG, "unmounted")
        }
    }

    class InnerCallControlTapListener extends CallControlTapListener {
        private comp : UTSComponent<CallControlView>;

        constructor(comp : UTSComponent<CallControlView>) {
            super();
            this.comp = comp;
        }

        override onButtonTap(key : string) {
            this.comp.$emit("buttontap", key)
        }

        override onSurfaceTap() {
            this.comp.$emit("surfacetap")
        }

        override onBottomInsetChanged(bottomLogicalPx : Float) {
            this.comp.$emit("insetchange", bottomLogicalPx)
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
