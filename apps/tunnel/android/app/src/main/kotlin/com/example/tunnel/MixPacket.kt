package com.example.tunnel

import java.nio.ByteBuffer
import java.nio.ByteOrder
import javax.crypto.Cipher
import javax.crypto.spec.GCMParameterSpec
import javax.crypto.spec.SecretKeySpec

/** TMX1: fixed size, authenticated header, separate nonce domains by direction.
 * A key is ephemeral and MUST NEVER be reused for a new session. */
internal class MixPacket(key: ByteArray, private val session: ByteArray) {
    private val secret = SecretKeySpec(key, "AES")
    private val cipher = Cipher.getInstance("AES/GCM/NoPadding")
    init { require(key.size == 32 && session.size == 16) }

    fun header(sequence: Long, audio: Boolean): ByteArray {
        require(sequence >= 0)
        return ByteBuffer.allocate(40).order(ByteOrder.LITTLE_ENDIAN).apply {
            put(byteArrayOf(84, 77, 88, 49))
            put(if (audio) 1.toByte() else 2.toByte())
            put(if (audio) 2.toByte() else 0.toByte())
            put(if (audio) 1.toByte() else 0.toByte())
            put(0.toByte())
            put(session)
            putLong(sequence)
            putInt(if (audio) 48000 else 0)
            putShort(if (audio) 128.toShort() else 0.toShort())
            putShort(0)
        }.array()
    }

    private fun nonce(header: ByteArray): ByteArray =
        byteArrayOf(84, 77, 88, header[4]) + header.copyOfRange(24, 32)

    fun decryptAudio(packet: ByteArray, length: Int): Pair<Long, FloatArray>? {
        if (length != 1080) return null
        val sequence = ByteBuffer.wrap(packet, 24, 8)
            .order(ByteOrder.LITTLE_ENDIAN).long
        if (sequence < 0) return null
        val expected = header(sequence, true)
        if (!expected.indices.all { packet[it] == expected[it] }) return null
        return try {
            cipher.init(Cipher.DECRYPT_MODE, secret, GCMParameterSpec(128, nonce(expected)))
            cipher.updateAAD(expected)
            val plain = cipher.doFinal(packet, 40, length - 40)
            val floats = FloatArray(256)
            ByteBuffer.wrap(plain).order(ByteOrder.LITTLE_ENDIAN)
                .asFloatBuffer().get(floats)
            // Android must never receive NaN/Inf; no normalizer, EQ or AGC.
            for (i in floats.indices) if (!floats[i].isFinite()) floats[i] = 0f
            sequence to floats
        } catch (_: java.security.GeneralSecurityException) { null }
    }

    fun heartbeat(sequence: Long, playing: Boolean, frames: Long): ByteArray {
        val header = header(sequence, false)
        val plain = ByteBuffer.allocate(9).order(ByteOrder.LITTLE_ENDIAN)
            .put(if (playing) 1.toByte() else 0.toByte()).putLong(frames).array()
        cipher.init(Cipher.ENCRYPT_MODE, secret, GCMParameterSpec(128, nonce(header)))
        cipher.updateAAD(header)
        return header + cipher.doFinal(plain)
    }
}
