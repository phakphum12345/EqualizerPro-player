package com.phakphum.equalizerpro

import java.util.ArrayDeque
import java.util.concurrent.TimeUnit
import java.util.concurrent.locks.ReentrantLock
import kotlin.concurrent.withLock

/**
 * A bounded single-producer/single-consumer PCM queue.
 *
 * When capture outpaces DSP playback, discard the oldest chunk atomically so
 * latency remains bounded and the newest audio is preferred over stale audio.
 */
internal class PcmChunkQueue(private val capacity: Int) {
    private val lock = ReentrantLock()
    private val notEmpty = lock.newCondition()
    private val chunks = ArrayDeque<ByteArray>()
    private var accepting = true

    init {
        require(capacity > 0) { "PCM queue capacity must be positive." }
    }

    fun offerDroppingOldest(chunk: ByteArray): Boolean {
        require(chunk.isNotEmpty()) { "PCM chunks must not be empty." }
        return lock.withLock {
            if (!accepting) return@withLock false
            if (chunks.size == capacity) chunks.removeFirst()
            chunks.addLast(chunk)
            notEmpty.signal()
            true
        }
    }

    @Throws(InterruptedException::class)
    fun poll(timeout: Long, unit: TimeUnit): ByteArray? {
        var remaining = unit.toNanos(timeout)
        lock.lock()
        try {
            while (chunks.isEmpty() && accepting && remaining > 0) {
                remaining = notEmpty.awaitNanos(remaining)
            }
            return if (chunks.isEmpty()) null else chunks.removeFirst()
        } finally {
            lock.unlock()
        }
    }

    fun poll(): ByteArray? = lock.withLock {
        if (chunks.isEmpty()) null else chunks.removeFirst()
    }

    fun isNotEmpty(): Boolean = lock.withLock { chunks.isNotEmpty() }

    fun size(): Int = lock.withLock { chunks.size }

    fun closeAndClear() {
        lock.withLock {
            accepting = false
            chunks.clear()
            notEmpty.signalAll()
        }
    }

    fun reopen() {
        lock.withLock {
            chunks.clear()
            accepting = true
            notEmpty.signalAll()
        }
    }
}
