package com.rouxxel.asf.walknotification

/**
 * Delivers notification action events to a single listener. When no listener is
 * attached, the latest action is kept and delivered as soon as one attaches.
 */
class ActionBuffer {
    private var listener: ((String) -> Unit)? = null
    private var pending: String? = null

    /** Delivers [action] now, or keeps it (replacing older ones) until a listener attaches. */
    @Synchronized
    fun emit(action: String) {
        val current = listener
        if (current != null) current(action) else pending = action
    }

    /** Attaches [newListener] and flushes the buffered action, if any. */
    @Synchronized
    fun attach(newListener: (String) -> Unit) {
        listener = newListener
        val buffered = pending ?: return
        pending = null
        newListener(buffered)
    }

    /** Detaches the current listener; later actions are buffered again. */
    @Synchronized
    fun detach() {
        listener = null
    }

    /** Drops a buffered action without delivering it. */
    @Synchronized
    fun clear() {
        pending = null
    }

    /** The buffered action, if any. */
    @get:Synchronized
    val pendingAction: String? get() = pending
}

/** Process-wide action bus shared by the service and the channel handler. */
object WalkNotificationActions {
    const val PAUSE = "pause"
    const val RESUME = "resume"
    const val STOP = "stop"
    const val OPEN = "open"

    val buffer = ActionBuffer()
}
