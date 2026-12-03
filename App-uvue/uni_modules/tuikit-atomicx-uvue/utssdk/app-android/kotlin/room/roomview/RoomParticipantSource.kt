package uts.sdk.modules.atomicx.kotlin.roomview

import io.trtc.tuikit.atomicxcore.api.device.DeviceStatus
import io.trtc.tuikit.atomicxcore.api.room.RoomParticipant
import io.trtc.tuikit.atomicxcore.api.room.RoomParticipantStore
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch

/**
 * Subscribes to [RoomParticipantStore] (atomicx-core) and exposes a UI-friendly view of a room's
 * participants and their speaking volumes.
 *
 * Lifecycle:
 *  - [start] creates the store for the room and collects its state flows.
 *  - [stop] cancels the collection and clears all internal state, so a single
 *    instance can be reused across rebinds (e.g. when a host view is detached
 *    and reattached, or the room id changes).
 *
 * Threading: state is collected on the main dispatcher, which is also where listener callbacks
 * fire.
 */
internal class RoomParticipantSource(
    private val listener: Listener
) {

    private val logger = RoomViewLogger.getLogger("RoomParticipantSource")

    /** Callbacks for participant-related state changes. */
    interface Listener {
        /**
         * Fired whenever the participant list changes, with the screen-share
         * participant already derived. Either or both may be empty / null.
         *
         * The supplied list is a fresh snapshot (callers don't need to copy it
         * before retaining it, but mutating it is undefined).
         */
        fun onParticipantsChanged(
            participants: List<RoomParticipant>,
            screenShareParticipant: RoomParticipant?
        )

        /**
         * Fired whenever the speaking-volume map changes.
         *
         * The map is keyed by `userID` and values are the most recent volume
         * (0..100). Users not present in the map are silent for this tick.
         */
        fun onSpeakingVolumesChanged(volumes: Map<String, Int>)
    }

    private var roomID: String = ""
    private var scope: CoroutineScope? = null
    private var collectJob: Job? = null

    /** Begin observing the participant store for [roomID]. Idempotent for the same id. */
    fun start(roomID: String) {
        if (roomID.isEmpty()) return
        if (collectJob != null && this.roomID == roomID) return
        if (collectJob != null) {
            // Re-bind to a different room: tear down first to drop stale state.
            stop()
        }
        this.roomID = roomID
        val store = RoomParticipantStore.create(roomID)
        val newScope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
        scope = newScope
        collectJob = newScope.launch {
            launch {
                store.state.participantList.collect { list ->
                    val screenShare = list.firstOrNull { it.screenShareStatus == DeviceStatus.ON }
                    logger.info("participantList: total=${list.size}, screenShare=${screenShare?.userID}")
                    listener.onParticipantsChanged(list.toList(), screenShare)
                }
            }
            launch {
                store.state.speakingUsers.collect { volumes ->
                    listener.onSpeakingVolumesChanged(volumes)
                }
            }
        }
    }

    /** Stop observing and reset all internal state. Safe to call when not started. */
    fun stop() {
        if (collectJob == null) return
        scope?.cancel()
        scope = null
        collectJob = null
        roomID = ""
    }
}
