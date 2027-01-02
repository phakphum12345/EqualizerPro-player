package com.phakphum.equalizerpro

import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class PcmChunkQueueTest {
    @Test
    fun dropsOldestChunkWhenProducerOutrunsConsumer() {
        val queue = PcmChunkQueue(4)

        (1..5).forEach { value ->
            queue.offerDroppingOldest(byteArrayOf(value.toByte()))
        }

        assertEquals(4, queue.size())
        assertArrayEquals(byteArrayOf(2), queue.poll())
        assertArrayEquals(byteArrayOf(3), queue.poll())
        assertArrayEquals(byteArrayOf(4), queue.poll())
        assertArrayEquals(byteArrayOf(5), queue.poll())
        assertNull(queue.poll())
    }

    @Test
    fun clearDiscardsQueuedPcmOnStop() {
        val queue = PcmChunkQueue(4)
        queue.offerDroppingOldest(byteArrayOf(1))
        queue.offerDroppingOldest(byteArrayOf(2))

        queue.closeAndClear()

        assertEquals(0, queue.size())
        assertNull(queue.poll())
    }

    @Test
    fun closedQueueRejectsLatePcmAndReopenStartsFreshSession() {
        val queue = PcmChunkQueue(4)
        queue.offerDroppingOldest(byteArrayOf(1))

        queue.closeAndClear()

        assertFalse(queue.offerDroppingOldest(byteArrayOf(2)))
        assertEquals(0, queue.size())

        queue.reopen()

        assertTrue(queue.offerDroppingOldest(byteArrayOf(3)))
        assertArrayEquals(byteArrayOf(3), queue.poll())
    }

    @Test(expected = IllegalArgumentException::class)
    fun rejectsZeroCapacity() {
        PcmChunkQueue(0)
    }

    @Test(expected = IllegalArgumentException::class)
    fun rejectsEmptyPcmChunk() {
        PcmChunkQueue(4).offerDroppingOldest(byteArrayOf())
    }
}
