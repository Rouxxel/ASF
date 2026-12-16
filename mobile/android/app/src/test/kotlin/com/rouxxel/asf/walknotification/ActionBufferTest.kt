package com.rouxxel.asf.walknotification

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class ActionBufferTest {

    @Test
    fun deliversImmediatelyWhenListening() {
        val buffer = ActionBuffer()
        val got = mutableListOf<String>()
        buffer.attach { got += it }
        buffer.emit("pause")
        buffer.emit("stop")
        assertEquals(listOf("pause", "stop"), got)
        assertNull(buffer.pendingAction)
    }

    @Test
    fun buffersLatestActionUntilListenerAttaches() {
        val buffer = ActionBuffer()
        buffer.emit("pause")
        buffer.emit("resume")
        assertEquals("resume", buffer.pendingAction)
        val got = mutableListOf<String>()
        buffer.attach { got += it }
        assertEquals(listOf("resume"), got)
        assertNull(buffer.pendingAction)
    }

    @Test
    fun buffersAgainAfterDetach() {
        val buffer = ActionBuffer()
        val first = mutableListOf<String>()
        buffer.attach { first += it }
        buffer.detach()
        buffer.emit("open")
        assertEquals(emptyList<String>(), first)
        val second = mutableListOf<String>()
        buffer.attach { second += it }
        assertEquals(listOf("open"), second)
    }

    @Test
    fun clearDropsBufferedAction() {
        val buffer = ActionBuffer()
        buffer.emit("stop")
        buffer.clear()
        val got = mutableListOf<String>()
        buffer.attach { got += it }
        assertEquals(emptyList<String>(), got)
    }
}
