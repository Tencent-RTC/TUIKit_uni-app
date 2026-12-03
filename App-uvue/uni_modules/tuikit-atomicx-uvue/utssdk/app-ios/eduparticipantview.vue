<template>
    <view class="defaultStyles"> </view>
</template>
<script lang="uts">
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
            "userName": {
                handler(newValue : String, oldValue : String) {
                    this.$el.setUserName(newValue as Any)
                },
                immediate: true
            },
            "avatarURL": {
                handler(newValue : String, oldValue : String) {
                    this.$el.setAvatarURL(newValue as Any)
                },
                immediate: true
            },
            "nameCard": {
                handler(newValue : String, oldValue : String) {
                    this.$el.setNameCard(newValue as Any)
                },
                immediate: true
            },
            "hasStream": {
                handler(newValue : Boolean, oldValue : Boolean) {
                    this.$el.setHasStream(newValue as Any)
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
                handler(newValue : Boolean, oldValue : Boolean) {
                    this.$el.setActive(newValue as Any)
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
        NVLoad() : EduParticipantRenderView {
            return new EduParticipantRenderView()
        },
        NVLoaded() {
            this.$el.setStreamType(this.streamType as Any)
            this.$el.setFillMode(this.fillMode as Any)
            this.$el.setCornerRadius(this.cornerRadius as Any)
            this.$el.setUserID(this.userID as Any)
            this.$el.setUserName(this.userName as Any)
            this.$el.setAvatarURL(this.avatarURL as Any)
            this.$el.setNameCard(this.nameCard as Any)
            this.$el.setHasStream(this.hasStream as Any)
            this.$el.setRoomID(this.roomID as Any)
            this.$el.setActive(this.active as Any)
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
