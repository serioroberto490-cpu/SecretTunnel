package com.example.tunnel

import java.util.TreeMap
import kotlin.math.*

/** Bounded reordering/jitter queue. No audio is persisted. */
internal class MixBuffer {
    companion object {
        const val TARGET_PACKETS = 750 // 2 s at 48 kHz, 128 frames per packet.
        const val TARGET_FRAMES = TARGET_PACKETS * 128
        const val MAX_PACKETS = 1500 // 4 s, ~1.5 MB of PCM payload.
        private const val START_RUN = 32
    }

    class NeedsRefill : Exception()

    private val packets = TreeMap<Long, FloatArray>()
    private var expected: Long? = null
    private var refillFloor: Long? = null
    private val silence = FloatArray(256)
    @Volatile var missing: Long = 0
        private set
    private var consecutiveMissing = 0
    @Synchronized fun offer(sequence: Long, pcm: FloatArray): Boolean {
        if (pcm.size != 256 || sequence < 0 || packets.containsKey(sequence)) return false
        val floor = refillFloor
        if (floor != null && sequence < floor) return false
        val next = expected
        if (next != null && (sequence < next || sequence - next >= MAX_PACKETS)) return false
        if (next == null && packets.isNotEmpty()) {
            if (packets.lastKey() - sequence >= MAX_PACKETS) return false
            if (sequence - packets.firstKey() >= MAX_PACKETS)
                packets.headMap(sequence - MAX_PACKETS + 1).clear()
        }
        if (packets.size >= MAX_PACKETS) return false
        packets[sequence] = pcm
        return true
    }
    @Synchronized fun primed(): Boolean = expected != null || (refillFloor == null && selectStart())
    @Synchronized fun resumeAfterRefill(): Boolean = refillFloor != null && selectStart()

    // Require an unbroken lead-in, not two perfect seconds: a few isolated
    // losses behind it are concealed by the same policy as during playback.
    private fun selectStart(): Boolean {
        if (packets.size < TARGET_PACKETS) return false
        var previous = -2L
        var run = 0
        var index = 0
        for (sequence in packets.keys) {
            run = if (sequence == previous + 1) run + 1 else 1
            if (run == START_RUN && packets.size - (index - run + 1) >= TARGET_PACKETS) {
                val start = sequence - run + 1
                packets.headMap(start).clear()
                expected = start
                refillFloor = null
                consecutiveMissing = 0
                return true
            }
            previous = sequence
            index++
        }
        return false
    }
    @Synchronized fun bufferedFrames(): Int {
        val next = expected ?: packets.firstKeyOrNull() ?: return 0
        return if (packets.isEmpty()) 0 else
            ((packets.lastKey() - next + 1).coerceIn(0, MAX_PACKETS.toLong()) * 128).toInt()
    }
    @Synchronized fun pop(): FloatArray {
        if (refillFloor != null) throw NeedsRefill()
        if (expected == null) expected = packets.firstKeyOrNull() ?: error("Buffer audio vuoto")
        val seq = expected!!
        expected = seq + 1
        val block = packets.remove(seq)
        if (block != null) {
            consecutiveMissing = 0
            return block
        }
        missing++
        consecutiveMissing++
        if (consecutiveMissing > 32) {
            refillFloor = expected
            expected = null
            throw NeedsRefill()
        }
        return silence
    }
    private fun TreeMap<Long, FloatArray>.firstKeyOrNull(): Long? =
        if (isEmpty()) null else firstKey()
}

/** 32-tap, 1024-phase windowed sinc with a gently varying consumption ratio.
 * Runs on the native Android playback worker, never on Flutter/UI.
 * Small adaptive resampling is necessary because PC and phone clocks differ. */
internal class MixResampler {
    private val samples = FloatArray(2048)
    private var written = 16L
    private var position = 16.0
    private var ratio = 1.0
    fun reset() {
        samples.fill(0f)
        written = 16L
        position = 16.0
        ratio = 1.0
    }
    private val coefficients: Array<FloatArray> = Array(1024) { phase ->
        val fraction = phase / 1024.0
        val taps = FloatArray(32) { tap ->
            val distance = tap - 15.0 - fraction
            val x = distance * 0.94
            val sinc = if (abs(x) < 1e-10) 1.0 else sin(PI * x) / (PI * x)
            (0.94 * sinc * (0.5 + 0.5 * cos(PI * distance / 16.0))).toFloat()
        }
        val sum = taps.sum()
        for (i in taps.indices) taps[i] /= sum
        taps
    }
    fun render(out: FloatArray, queuedFrames: Int, read: () -> FloatArray) {
        val target = (1.0 + (queuedFrames - MixBuffer.TARGET_FRAMES) * 0.000001).coerceIn(0.999, 1.001)
        ratio += (target - ratio) * 0.01
        for (frame in 0 until out.size / 2) {
            val center = floor(position).toLong()
            while (written <= center + 16) {
                val block = read()
                for (i in 0 until 128) {
                    val slot = ((written + i) % 1024).toInt() * 2
                    samples[slot] = block[i * 2]
                    samples[slot + 1] = block[i * 2 + 1]
                }
                written += 128
            }
            val phase = ((position - floor(position)) * 1024).toInt().coerceIn(0, 1023)
            val taps = coefficients[phase]
            var left = 0.0
            var right = 0.0
            for (tap in 0 until 32) {
                val slot = ((center - 15 + tap) % 1024).toInt() * 2
                left += samples[slot] * taps[tap]
                right += samples[slot + 1] * taps[tap]
            }
            out[frame * 2] = left.toFloat()
            out[frame * 2 + 1] = right.toFloat()
            position += ratio
        }
    }
}
