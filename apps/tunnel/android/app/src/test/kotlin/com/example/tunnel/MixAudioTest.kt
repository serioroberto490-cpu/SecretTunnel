package com.example.tunnel

import org.junit.Assert.*
import org.junit.Test
import javax.crypto.Cipher
import javax.crypto.spec.GCMParameterSpec
import javax.crypto.spec.SecretKeySpec
import kotlin.math.*

class MixAudioTest {
    private val key = ByteArray(32) { it.toByte() }
    private val session = ByteArray(16) { it.toByte() }
    private fun ByteArray.hex() = joinToString("") { "%02x".format(it.toInt() and 255) }

    @Test fun windowsCngAndAndroidJceAgreeOnWireFormat() {
        val packet = MixPacket(key, session)
        val header = packet.header(0, true)
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.ENCRYPT_MODE, SecretKeySpec(key, "AES"),
            GCMParameterSpec(128, byteArrayOf(84, 77, 88, 1) + ByteArray(8)))
        cipher.updateAAD(header)
        val encrypted = cipher.doFinal(ByteArray(1024))
        // Independently produced by the Windows CNG implementation.
        assertEquals("3090926890595edc25fc6fc5096474bb5284d98b0c1944239c3997fcb5e174c7",
            encrypted.copyOfRange(0, 32).hex())
        assertEquals("c4ef072c6d5172384d89440c5f06d1f2",
            encrypted.copyOfRange(encrypted.size - 16, encrypted.size).hex())
        val wire = header + encrypted
        val decoded = packet.decryptAudio(wire, wire.size)!!
        assertEquals(0L, decoded.first)
        assertArrayEquals(FloatArray(256), decoded.second, 0f)
        wire[80] = (wire[80].toInt() xor 1).toByte()
        assertNull(packet.decryptAudio(wire, wire.size))
        wire[80] = (wire[80].toInt() xor 1).toByte()
        wire[32] = 0
        assertNull(packet.decryptAudio(wire, wire.size))
        assertNull(packet.decryptAudio(ByteArray(100), 100))
    }

    @Test fun jitterReordersRejectsReplayAndHasBoundedStorage() {
        val buffer = MixBuffer()
        for (seq in 56 downTo 0) assertTrue(buffer.offer(seq.toLong(), FloatArray(256) { seq.toFloat() }))
        assertTrue(buffer.primed())
        assertFalse(buffer.offer(0, FloatArray(256)))
        assertEquals(0f, buffer.pop()[0], 0f)
        assertFalse(buffer.offer(0, FloatArray(256)))
        assertFalse(buffer.offer(10000, FloatArray(256)))
        for (seq in 1..56) assertEquals(seq.toFloat(), buffer.pop()[0], 0f)
        assertEquals(0f, buffer.pop()[0], 0f)
        assertEquals(1L, buffer.missing)
    }

    @Test fun resamplerPreservesStereoDcAndRemainsBoundedDuringDrift() {
        val source = FloatArray(256) { if (it % 2 == 0) 0.25f else -0.5f }
        val resampler = MixResampler()
        val output = FloatArray(256)
        var consumed = 0
        repeat(1000) {
            resampler.render(output, if (it < 500) 7800 else 6800) {
                consumed++; source
            }
            if (it > 2) for (i in 0 until 128) {
                assertEquals(0.25f, output[i * 2], 0.00001f)
                assertEquals(-0.5f, output[i * 2 + 1], 0.00001f)
            }
        }
        assertTrue(consumed in 995..1005)
    }

    @Test fun prolongedStarvationFailsInsteadOfGrowingLatencyOrPlayingStaleAudio() {
        val buffer = MixBuffer()
        buffer.offer(0, FloatArray(256))
        buffer.pop()
        repeat(32) { buffer.pop() }
        try { buffer.pop(); fail("Starvation must interrupt the check") }
        catch (_: IllegalStateException) {}
    }
}
