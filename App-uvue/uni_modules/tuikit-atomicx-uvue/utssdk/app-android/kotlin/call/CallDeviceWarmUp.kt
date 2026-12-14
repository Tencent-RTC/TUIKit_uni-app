package uts.sdk.modules.atomicx.kotlin

import io.trtc.tuikit.atomicxcore.api.call.CallStore
import io.trtc.tuikit.atomicxcore.api.device.DeviceStore
import uts.sdk.modules.atomicx.kotlin.callview.CallViewLogger

object CallDeviceWarmUp {

    private val logger = CallViewLogger.getLogger("CallDeviceWarmUp")

    @Volatile
    private var warmed = false

    @JvmStatic
    fun warmUp() {
        if (warmed) return
        warmed = true
        val cameraStatus = DeviceStore.shared().deviceState.cameraStatus.value
        val microphoneStatus = DeviceStore.shared().deviceState.microphoneStatus.value
        val selfId = CallStore.shared.observerState.selfInfo.value.id
        logger.info("warmUp cameraStatus=$cameraStatus microphoneStatus=$microphoneStatus selfId=$selfId")
    }
}
