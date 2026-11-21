package com.example.tunnel

import android.app.*
import android.content.*
import android.content.pm.ServiceInfo
import android.media.*
import android.media.session.MediaSession
import android.media.session.PlaybackState
import android.net.wifi.WifiManager
import android.os.*
import androidx.core.content.ContextCompat
import java.net.*
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicLong

/** Playback owns socket, keys, audio focus and wake resources, not the Activity
 * or Dart timers. No restart/auto-resume after Stop, focus loss or process death. */
class MixPlaybackService : Service() {
    companion object {
        private const val CHANNEL = "tunnel_mix"
        private const val NOTIFICATION = 4401
        private const val STOP = "com.example.tunnel.MIX_STOP"
        @Volatile private var instance: MixPlaybackService? = null
        private var ready: ((Result<Int>) -> Unit)? = null
        @Volatile private var lastError: String? = null
        private var lastPackets = 0L
        private var lastRendered = 0L

        fun prepare(context: Context, callback: (Result<Int>) -> Unit) {
            if (instance != null || ready != null) {
                callback(Result.failure(IllegalStateException("Ascolto già in preparazione")))
                return
            }
            lastError = null
            lastPackets = 0
            lastRendered = 0
            ready = callback
            try {
                ContextCompat.startForegroundService(context,
                    Intent(context, MixPlaybackService::class.java))
            } catch (error: Exception) {
                ready = null
                callback(Result.failure(error))
            }
        }
        fun configure(host: String, port: Int, session: ByteArray, key: ByteArray) {
            val service = instance ?: error("Servizio audio non disponibile")
            require(host.matches(Regex("""[0-9]{1,3}(\.[0-9]{1,3}){3}"""))) {
                "Il PC non ha un indirizzo IPv4 audio valido."
            }
            val address = host.split('.').map(String::toInt)
            require(address.all { it in 0..255 }) { "Indirizzo IPv4 del PC non valido." }
            require(port in 1..65535 && session.size == 16 && key.size == 32) {
                "Configurazione della sessione audio non valida."
            }
            check(!service.configured) { "Ascolto già configurato" }
            val udp = service.socket?.takeIf { service.running.get() && !it.isClosed }
                ?: error("Ricevitore UDP non disponibile.")
            service.configured = true
            service.startWorkers(udp, address.map(Int::toByte).toByteArray(), port,
                session.copyOf(), key.copyOf())
        }
        fun stop() {
            val callback = ready
            ready = null
            callback?.invoke(Result.failure(IllegalStateException("Preparazione annullata")))
            instance?.end(null)
        }
        fun status(): Map<String, Any?> {
            val service = instance
            return mapOf(
                "active" to (service?.running?.get() == true),
                "playing" to (service?.playing?.get() == true),
                "refilling" to (service?.refilling?.get() == true),
                "missing" to (service?.buffer?.missing ?: 0L),
                "bufferMs" to ((service?.buffer?.bufferedFrames() ?: 0) / 48),
                "packets" to (service?.received?.get() ?: lastPackets),
                "renderedFrames" to (service?.rendered?.get() ?: lastRendered),
                "error" to lastError
            )
        }
    }

    private val main = Handler(Looper.getMainLooper())
    private val running = AtomicBoolean(false)
    private val playing = AtomicBoolean(false)
    private val hasPlayed = AtomicBoolean(false)
    private val refilling = AtomicBoolean(false)
    private val rendered = AtomicLong(0)
    private val received = AtomicLong(0)
    private val lastAudio = AtomicLong(0)
    private val buffer = MixBuffer()
    @Volatile private var socket: DatagramSocket? = null
    @Volatile private var track: AudioTrack? = null
    @Volatile private var configured = false
    private var wake: PowerManager.WakeLock? = null
    private var wifi: WifiManager.WifiLock? = null
    private var focus: AudioFocusRequest? = null
    private var media: MediaSession? = null
    private var receiverRegistered = false
    private val noisy = object : BroadcastReceiver() {
        override fun onReceive(context: Context?, intent: Intent?) {
            if (instance === this@MixPlaybackService) end("Uscita audio cambiata")
        }
    }
    private val attributes by lazy {
        AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_MEDIA)
            .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC).build()
    }

    override fun onBind(intent: Intent?) = null
    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == STOP) { end(null); return START_NOT_STICKY }
        if (instance != null) return START_NOT_STICKY
        instance = this
        try {
            val manager = getSystemService(NotificationManager::class.java)
            if (Build.VERSION.SDK_INT >= 26) {
                manager.createNotificationChannel(NotificationChannel(
                    CHANNEL, "Ascolto mix", NotificationManager.IMPORTANCE_LOW
                ).apply { setSound(null, null); enableVibration(false) })
            }
            media = MediaSession(this, "Tunnel mix").apply {
                setCallback(object : MediaSession.Callback() {
                    override fun onStop() {
                        if (instance === this@MixPlaybackService) end(null)
                    }
                    override fun onPause() {
                        if (instance === this@MixPlaybackService) end(null)
                    }
                })
                setPlaybackState(PlaybackState.Builder()
                    .setActions(PlaybackState.ACTION_STOP or PlaybackState.ACTION_PAUSE)
                    .setState(PlaybackState.STATE_BUFFERING, 0, 1f).build())
                isActive = true
            }
            val stop = PendingIntent.getService(this, 0,
                Intent(this, MixPlaybackService::class.java).setAction(STOP),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
            val open = PendingIntent.getActivity(this, 0,
                Intent(this, MainActivity::class.java),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
            val builder = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(this, CHANNEL)
                else @Suppress("DEPRECATION") Notification.Builder(this)
            val notification = builder.setSmallIcon(android.R.drawable.ic_media_play)
                .setContentTitle("Tunnel · check mix")
                .setContentText("Ascolto locale · 48 kHz stereo")
                .setContentIntent(open).setOngoing(true).setOnlyAlertOnce(true)
                .addAction(Notification.Action.Builder(null, "Interrompi", stop).build())
                .setStyle(Notification.MediaStyle().setMediaSession(media!!.sessionToken)
                    .setShowActionsInCompactView(0)).build()
            if (Build.VERSION.SDK_INT >= 29)
                startForeground(NOTIFICATION, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK)
            else startForeground(NOTIFICATION, notification)
            if (ready == null) { end(null); return START_NOT_STICKY }
            val am = getSystemService(AudioManager::class.java)
            val granted = if (Build.VERSION.SDK_INT >= 26) {
                focus = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN)
                    .setAudioAttributes(attributes).setAcceptsDelayedFocusGain(false)
                    .setOnAudioFocusChangeListener({ change ->
                        if (instance === this && change != AudioManager.AUDIOFOCUS_GAIN)
                            end("Ascolto interrotto da Android")
                    }, main).build()
                am.requestAudioFocus(focus!!)
            } else {
                @Suppress("DEPRECATION")
                am.requestAudioFocus(legacyFocus, AudioManager.STREAM_MUSIC, AudioManager.AUDIOFOCUS_GAIN)
            }
            check(granted == AudioManager.AUDIOFOCUS_REQUEST_GRANTED) { "Uscita audio occupata" }
            socket = DatagramSocket(null).apply {
                reuseAddress = false
                bind(InetSocketAddress(InetAddress.getByName("0.0.0.0"), 0))
                soTimeout = 100
                receiveBufferSize = 128 * 1024
            }
            wake = getSystemService(PowerManager::class.java)
                .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "Tunnel:mix").apply { acquire() }
            @Suppress("DEPRECATION")
            wifi = (applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager)
                .createWifiLock(WifiManager.WIFI_MODE_FULL_HIGH_PERF, "Tunnel:mix")
                .apply { acquire() }
            ContextCompat.registerReceiver(this, noisy,
                IntentFilter(AudioManager.ACTION_AUDIO_BECOMING_NOISY),
                ContextCompat.RECEIVER_NOT_EXPORTED)
            receiverRegistered = true
            running.set(true)
            ready?.invoke(Result.success(socket!!.localPort))
            ready = null
            main.postDelayed({
                if (instance === this && !configured) end("Preparazione audio scaduta")
            }, 10000)
        } catch (error: Exception) {
            ready?.invoke(Result.failure(error)); ready = null
            end(error.message ?: "Avvio audio non riuscito")
        }
        return START_NOT_STICKY
    }

    private val legacyFocus = AudioManager.OnAudioFocusChangeListener {
        if (it != AudioManager.AUDIOFOCUS_GAIN) main.post {
            if (instance === this) end("Ascolto interrotto da Android")
        }
    }

    private fun startWorkers(
        udp: DatagramSocket, address: ByteArray, port: Int, session: ByteArray, key: ByteArray
    ) {
        val network = Thread({
            var connected = false
            try {
                if (!running.get()) return@Thread
                // Android may reject DatagramSocket.connect on the UI thread.
                // Keep the prepared local port and use only the authenticated PC endpoint.
                udp.connect(InetSocketAddress(InetAddress.getByAddress(address), port))
                connected = true
                val codec = MixPacket(key, session)
                key.fill(0)
                val bytes = ByteArray(1500)
                val packet = DatagramPacket(bytes, bytes.size)
                val started = SystemClock.elapsedRealtime()
                var lastHeartbeat = 0L
                var sequence = 0L
                var invalid = 0
                var invalidWindow = started
                while (running.get()) {
                    val now = SystemClock.elapsedRealtime()
                    if (now - invalidWindow >= 1000) { invalid = 0; invalidWindow = now }
                    if (now - started > 10000 && !hasPlayed.get()) {
                        if (received.get() == 0L) error("Nessun pacchetto audio ricevuto: controlla sul PC la conferma UDP.")
                        error("Pacchetti ricevuti, ma l’uscita Android non ha avviato la riproduzione.")
                    }
                    val last = lastAudio.get()
                    if (last > 0 && now - last > 3000)
                        error("Nessun nuovo pacchetto audio dal PC per 3 secondi.")
                    if (now - lastHeartbeat >= 500) {
                        val feedback = codec.heartbeat(sequence++, playing.get(), rendered.get())
                        udp.send(DatagramPacket(feedback, feedback.size))
                        lastHeartbeat = now
                    }
                    try {
                        packet.length = bytes.size
                        udp.receive(packet)
                        if (invalid >= 100) { Thread.sleep(5); continue }
                        val decoded = codec.decryptAudio(bytes, packet.length)
                        if (decoded == null) { invalid++; continue }
                        if (buffer.offer(decoded.first, decoded.second)) {
                            received.incrementAndGet()
                            lastAudio.set(now)
                        }
                    } catch (_: SocketTimeoutException) { /* feedback and watchdog */ }
                }
            } catch (error: Exception) {
                if (running.get()) main.post {
                    if (instance === this && running.get())
                        end(if (connected) error.message ?: "Errore rete audio (${error.javaClass.simpleName})."
                            else "Impossibile collegare il socket UDP al PC (${error.javaClass.simpleName}).")
                }
            } finally { key.fill(0) }
        }, "TunnelMixNetwork")
        val player = Thread({
            var output: AudioTrack? = null
            try {
                try { Process.setThreadPriority(Process.THREAD_PRIORITY_AUDIO) }
                catch (_: SecurityException) { /* OEM may deny a priority boost */ }
                val resampler = MixResampler()
                val minimum = AudioTrack.getMinBufferSize(48000,
                    AudioFormat.CHANNEL_OUT_STEREO, AudioFormat.ENCODING_PCM_FLOAT)
                check(minimum > 0) { "Formato audio non supportato" }
                val builder = AudioTrack.Builder().setAudioAttributes(attributes)
                    .setAudioFormat(AudioFormat.Builder().setSampleRate(48000)
                        .setChannelMask(AudioFormat.CHANNEL_OUT_STEREO)
                        .setEncoding(AudioFormat.ENCODING_PCM_FLOAT).build())
                    .setTransferMode(AudioTrack.MODE_STREAM)
                    .setBufferSizeInBytes(maxOf(minimum, 1280 * 8))
                // Mix checking prioritizes the normal high-quality MEDIA path,
                // not an OEM fast path that may trade quality for latency.
                output = builder.build()
                check(output.state == AudioTrack.STATE_INITIALIZED) { "Uscita audio non disponibile" }
                val speaker = getSystemService(AudioManager::class.java)
                    .getDevices(AudioManager.GET_DEVICES_OUTPUTS)
                    .firstOrNull { it.type == AudioDeviceInfo.TYPE_BUILTIN_SPEAKER }
                if (speaker != null) output.setPreferredDevice(speaker)
                track = output
                while (running.get() && !buffer.primed()) Thread.sleep(5)
                if (!running.get()) return@Thread
                output.play()
                main.post {
                    media?.setPlaybackState(PlaybackState.Builder()
                        .setActions(PlaybackState.ACTION_STOP or PlaybackState.ACTION_PAUSE)
                        .setState(PlaybackState.STATE_PLAYING, 0, 1f).build())
                }
                val floats = FloatArray(256)
                var lastHead = 0L
                var lastProgress = SystemClock.elapsedRealtime()
                while (running.get()) {
                    try {
                        resampler.render(floats, buffer.bufferedFrames(), buffer::pop)
                    } catch (_: MixBuffer.NeedsRefill) {
                        playing.set(false)
                        refilling.set(true)
                        output.pause()
                        output.flush()
                        lastHead = output.playbackHeadPosition.toLong() and 0xffffffffL
                        val deadline = SystemClock.elapsedRealtime() + 4000
                        while (running.get() && !buffer.resumeAfterRefill()) {
                            check(SystemClock.elapsedRealtime() < deadline) {
                                "Buffer audio esaurito: il flusso dal PC non si è ripreso."
                            }
                            Thread.sleep(5)
                        }
                        if (!running.get()) break
                        resampler.reset()
                        output.play()
                        lastProgress = SystemClock.elapsedRealtime()
                        continue
                    }
                    var offset = 0
                    while (offset < floats.size && running.get()) {
                        // Bounded cancellation even if Android pauses the output:
                        // never leave a worker stuck in a blocking write.
                        val count = output.write(floats, offset, floats.size - offset, AudioTrack.WRITE_NON_BLOCKING)
                        check(count >= 0) { "Riproduzione audio interrotta" }
                        if (count == 0) {
                            check(SystemClock.elapsedRealtime() - lastProgress < 3000) { "Uscita audio Android bloccata" }
                            Thread.sleep(2); continue
                        }
                        offset += count
                    }
                    val head = output.playbackHeadPosition.toLong() and 0xffffffffL
                    if (head != lastHead) {
                        rendered.addAndGet((head - lastHead) and 0xffffffffL)
                        lastHead = head
                        lastProgress = SystemClock.elapsedRealtime()
                        playing.set(true)
                        hasPlayed.set(true)
                        refilling.set(false)
                    }
                    check(SystemClock.elapsedRealtime() - lastProgress < 3000) { "Uscita audio bloccata" }
                }
            } catch (error: Exception) {
                if (running.get()) main.post {
                    if (instance === this && running.get())
                        end(error.message ?: "Errore player audio")
                }
            } finally {
                playing.set(false)
                try { output?.stop() } catch (_: Exception) {}
                try { output?.release() } catch (_: Exception) {}
                track = null
            }
        }, "TunnelMixPlayback")
        network.start()
        player.start()
    }

    private fun end(error: String?) {
        if (error != null) lastError = error
        running.set(false)
        playing.set(false)
        socket?.close()
        // Pause wakes a blocked write; the playback worker owns final release.
        try { track?.pause() } catch (_: Exception) {}
        stopSelf()
    }

    override fun onDestroy() {
        running.set(false); playing.set(false)
        main.removeCallbacksAndMessages(null)
        socket?.close(); socket = null
        try { track?.pause() } catch (_: Exception) {}
        try { if (receiverRegistered) unregisterReceiver(noisy) } catch (_: Exception) {}
        receiverRegistered = false
        val am = getSystemService(AudioManager::class.java)
        try {
            if (Build.VERSION.SDK_INT >= 26) focus?.let { am.abandonAudioFocusRequest(it) }
            else @Suppress("DEPRECATION") am.abandonAudioFocus(legacyFocus)
        } catch (_: Exception) {}
        focus = null
        try { media?.release() } catch (_: Exception) {}
        media = null
        try { wake?.let { if (it.isHeld) it.release() } } catch (_: Exception) {}
        wake = null
        try { wifi?.let { if (it.isHeld) it.release() } } catch (_: Exception) {}
        wifi = null
        if (instance === this) {
            lastPackets = received.get()
            lastRendered = rendered.get()
            instance = null
        }
        ready?.invoke(Result.failure(IllegalStateException("Preparazione annullata")))
        ready = null
        stopForeground(STOP_FOREGROUND_REMOVE)
        super.onDestroy()
    }
}
