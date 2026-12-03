<template>
    <view class="defaultStyles"> </view>
</template>
<script lang="uts">
    import EduParticipantRenderView from 'uts.sdk.modules.atomicx.kotlin.EduParticipantRenderView';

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
            "userName": {
                handler(newValue : String, oldValue : String) {
                    this.$el?.setUserName(newValue)
                },
                immediate: true
            },
            "avatarURL": {
                handler(newValue : String, oldValue : String) {
                    this.$el?.setAvatarURL(newValue)
                },
                immediate: true
            },
            "nameCard": {
                handler(newValue : String, oldValue : String) {
                    this.$el?.setNameCard(newValue)
                },
                immediate: true
            },
            "hasStream": {
                handler(newValue : Boolean, oldValue : Boolean) {
                    this.$el?.setHasStream(newValue)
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
        NVLoad() : EduParticipantRenderView {
            let view = new EduParticipantRenderView($androidContext!)
            view.setStreamType(this.streamType)
            view.setFillMode(this.fillMode)
            view.setCornerRadius(this.cornerRadius)
            view.setUserID(this.userID)
            view.setUserName(this.userName)
            view.setAvatarURL(this.avatarURL)
            view.setNameCard(this.nameCard)
            view.setHasStream(this.hasStream)
            view.setRoomID(this.roomID)
            view.setActive(this.active)
            return view;
        },
        methods: {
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
