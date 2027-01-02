package com.phakphum.equalizerpro

import java.util.concurrent.ArrayBlockingQueue
import java.util.concurrent.TimeUnit

/**
 * A bounded single-producer/single-consumer PCM queue.
 *
 * When capture outpaces DSP playback, discard the oldest chunk so latency
 * remains bounded and the newest audio is preferred over stale audio.
 */
internal class PcmChunkQueue(capacity: Int) {
    private val chunks = ArrayBlockingQueue<ByteArray>(capacity.also {
        require(it > 0) { "PCM queue capacity must be positive." }
    })
    private var accepting = true

    @Synchronized
    fun offerDroppingOldest(chunk: ByteArray): Boolean {
        if (!accepting) return false
        require(chunk.isNotEmpty()) { "PCM chunks must not be empty." }
        while (!chunks.offer(chunk)) {
            chunks.poll()
        }
        return true
    }

    fun poll(timeout: Long, unit: TimeUnit): ByteArray? = chunks.poll(timeout, unit)

    fun poll(): ByteArray? = chunks.poll()

    fun isNotEmpty(): Boolean = chunks.isNotEmpty()

    fun size(): Int = chunks.size

    @Synchronized
    fun closeAndClear() {
        accepting = false
        chunks.clear()
    }

    @Synchronized
    fun reopen() {
        chunks.clear()
        accepting = true
    }
}
