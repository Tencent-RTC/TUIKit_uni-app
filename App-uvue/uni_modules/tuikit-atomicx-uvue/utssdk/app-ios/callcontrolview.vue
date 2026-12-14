<template>
    <view class="defaultStyles"> </view>
</template>
<script lang="uts">
    import { UIView } from 'UIKit';

    export default {
        name: "call-control-view",
        // buttontap：按钮点击，detail 为 { key }；surfacetap：空隙点击（上抛宿主切沉浸态）
        // insetchange：detail 为 { bottom }，原生实际使用的底部安全区（逻辑 pt）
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
                    this.$el.setPanelData(newValue as Any)
                },
                immediate: true
            }
        },
        NVLoad() : CallControlView {
            let controlView = new CallControlView();
            const that = this;
            controlView.setButtonTapListener((key: string): void => {
                const data: Map<string, any> = new Map<string, any>()
                data.set('key', key)
                that.$emit("buttontap", data)
            })
            controlView.setSurfaceTapListener((): void => {
                that.$emit("surfacetap")
            })
            controlView.setInsetChangeListener((bottom: Double): void => {
                const data: Map<string, any> = new Map<string, any>()
                data.set('bottom', bottom)
                that.$emit("insetchange", data)
            })
            return controlView;
        },
        NVLoaded() {
            this.$el.setPanelData(this.panelData as Any)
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
