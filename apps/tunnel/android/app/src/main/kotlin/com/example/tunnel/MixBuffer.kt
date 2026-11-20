package com.example.tunnel

import java.util.TreeMap
import kotlin.math.*

/** Bounded reordering/jitter queue. No audio is persisted. */
internal class MixBuffer {
    private val packets = TreeMap<Long, FloatArray>()
    private var expected: Long? = null
    private val silence = FloatArray(256)
    @Volatile var missing: Long = 0
        private set
    private var consecutiveMissing = 0
    @Synchronized fun offer(sequence: Long, pcm: FloatArray): Boolean {
        if (pcm.size != 256 || sequence < 0 || packets.containsKey(sequence)) return false
        val next = expected
        if (next != null && (sequence < next || sequence - next >= 256)) return false
        if (packets.size >= 256) return false
        packets[sequence] = pcm
        return true
    }
    @Synchronized fun primed(): Boolean = packets.size >= 57 // 152ms at 48k/128
    @Synchronized fun bufferedFrames(): Int {
        val next = expected ?: packets.firstKeyOrNull() ?: return 0
        return if (packets.isEmpty()) 0 else
            ((packets.lastKey() - next + 1).coerceIn(0, 256) * 128).toInt()
    }
    @Synchronized fun pop(): FloatArray {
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
        check(consecutiveMissing <= 32) { "Wi-Fi instabile: audio interrotto" }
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
        val target = (1.0 + (queuedFrames - 7296) * 0.000001).coerceIn(0.999, 1.001)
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
