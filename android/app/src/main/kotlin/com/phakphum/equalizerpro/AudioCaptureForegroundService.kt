package com.phakphum.equalizerpro

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.media.AudioAttributes
import android.media.AudioDeviceCallback
import android.media.AudioDeviceInfo
import android.media.AudioManager
import android.media.AudioFormat
import android.media.AudioPlaybackCaptureConfiguration
import android.media.AudioRecord
import android.media.projection.MediaProjection
import android.media.projection.MediaProjectionManager
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import java.util.concurrent.TimeUnit

object AudioCaptureEvents {
    @Volatile
    var sink: io.flutter.plugin.common.EventChannel.EventSink? = null

    private val mainHandler = Handler(Looper.getMainLooper())

    fun emitState(status: String, detail: String? = null) {
        val event = mutableMapOf<String, Any>("type" to "state", "status" to status)
        if (detail != null) event["detail"] = detail
        mainHandler.post { sink?.success(event) }
    }

    fun emitPcm(bytes: ByteArray) {
        // Deliver from the bounded dispatcher thread; do not enqueue an unbounded
        // second copy of PCM events on the Android main-thread message queue.
        sink?.success(mapOf("type" to "pcm", "data" to bytes))
    }
}

class AudioCaptureForegroundService : Service() {
    companion object {
        const val ACTION_START = "com.phakphum.equalizerpro.CAPTURE_START"
        const val ACTION_STOP = "com.phakphum.equalizerpro.CAPTURE_STOP"
        const val EXTRA_RESULT_CODE = "result_code"
        const val EXTRA_RESULT_DATA = "result_data"
        private const val CHANNEL_ID = "equalizer_audio_capture"
        private const val NOTIFICATION_ID = 7301
    }

    @Volatile
    private var running = false
    @Volatile
    private var captureSession = 0L
    private var projection: MediaProjection? = null
    private var projectionCallback: MediaProjection.Callback? = null
    private var recorder: AudioRecord? = null
    private var readerThread: Thread? = null
    private val pcmQueue = PcmChunkQueue(4)
    private var dispatchThread: Thread? = null
    private var audioManager: AudioManager? = null
    private var audioDeviceCallback: AudioDeviceCallback? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_STOP) {
            stopCapture("stopped")
            stopSelf()
            return START_NOT_STICKY
        }

        if (running) return START_NOT_STICKY

        val resultCode = intent?.getIntExtra(EXTRA_RESULT_CODE, 0) ?: 0
        val resultData = if (Build.VERSION.SDK_INT >= 33) {
            intent?.getParcelableExtra(EXTRA_RESULT_DATA, Intent::class.java)
        } else {
            @Suppress("DEPRECATION")
            intent?.getParcelableExtra(EXTRA_RESULT_DATA)
        }
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q || resultData == null) {
            AudioCaptureEvents.emitState("unavailable", "Android 10 or later and valid consent are required.")
            stopSelf()
            return START_NOT_STICKY
        }

        createNotificationChannel()
        val notification = buildNotification()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            startForeground(
                NOTIFICATION_ID,
                notification,
                ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PROJECTION,
            )
        } else {
            startForeground(NOTIFICATION_ID, notification)
        }

        try {
            startCapture(resultCode, resultData)
        } catch (error: Exception) {
            AudioCaptureEvents.emitState("error", error.message ?: "Audio capture could not start.")
            stopCapture("error")
            stopSelf()
        }
        return START_NOT_STICKY
    }

    private fun startCapture(resultCode: Int, resultData: Intent) {
        val manager = getSystemService(MEDIA_PROJECTION_SERVICE) as MediaProjectionManager
        val mediaProjection = manager.getMediaProjection(resultCode, resultData)
            ?: throw IllegalStateException("MediaProjection consent was not granted.")
        projection = mediaProjection

        val callback = object : MediaProjection.Callback() {
            override fun onStop() {
                AudioCaptureEvents.emitState("revoked", "Android revoked the capture session.")
                stopCapture("revoked", stopProjection = false)
                stopSelf()
            }
        }
        projectionCallback = callback
        mediaProjection.registerCallback(callback, Handler(Looper.getMainLooper()))

        val config = AudioPlaybackCaptureConfiguration.Builder(mediaProjection)
            .addMatchingUsage(AudioAttributes.USAGE_MEDIA)
            .addMatchingUsage(AudioAttributes.USAGE_GAME)
            // Never capture EqualizerPro's own output; this prevents feedback
            // when local playback and system-audio capture overlap.
            .excludeUid(applicationInfo.uid)
            .build()
        val format = AudioFormat.Builder()
            .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
            .setSampleRate(48000)
            .setChannelMask(AudioFormat.CHANNEL_IN_STEREO)
            .build()
        val minimum = AudioRecord.getMinBufferSize(
            48000,
            AudioFormat.CHANNEL_IN_STEREO,
            AudioFormat.ENCODING_PCM_16BIT,
        )
        if (minimum <= 0) throw IllegalStateException("The device does not support the requested PCM format.")

        val audioRecord = AudioRecord.Builder()
            .setAudioFormat(format)
            .setBufferSizeInBytes(maxOf(minimum * 2, 16384))
            .setAudioPlaybackCaptureConfig(config)
            .build()
        if (audioRecord.state != AudioRecord.STATE_INITIALIZED) {
            audioRecord.release()
            throw IllegalStateException("AudioRecord could not be initialized for playback capture.")
        }

        pcmQueue.reopen()
        recorder = audioRecord
        audioRecord.startRecording()
        captureSession += 1
        val session = captureSession
        running = true
        startDispatcher(session)
        AudioCaptureEvents.emitState("capturing")
        registerAudioRouteMonitor()

        readerThread = Thread({
            val buffer = ByteArray(4096)
            var readFailure: String? = null
            try {
                while (running && captureSession == session) {
                    val count = audioRecord.read(buffer, 0, buffer.size, AudioRecord.READ_BLOCKING)
                    if (!running || captureSession != session) break
                    if (count > 0) {
                        val chunk = buffer.copyOf(count)
                        pcmQueue.offerDroppingOldest(chunk)
                    } else if (count < 0) {
                        readFailure = "AudioRecord read failed: $count"
                        break
                    }
                }
            } catch (error: Exception) {
                if (running && captureSession == session) {
                    readFailure = error.message ?: "AudioRecord capture failed."
                }
            }
            val failure = readFailure
            if (failure != null && running && captureSession == session) {
                Handler(Looper.getMainLooper()).post {
                    if (running && captureSession == session) {
                        AudioCaptureEvents.emitState("error", failure)
                        stopCapture("error")
                        stopSelf()
                    }
                }
            }
        }, "EqualizerPro-PcmCapture").apply { start() }
    }

    private fun startDispatcher(session: Long) {
        dispatchThread = Thread({
            while (running && captureSession == session) {
                val chunk = try {
                    pcmQueue.poll(100, TimeUnit.MILLISECONDS)
                } catch (_: InterruptedException) {
                    null
                } ?: continue
                if (!running || captureSession != session) break
                AudioCaptureEvents.emitPcm(chunk)
            }
        }, "EqualizerPro-PcmDispatch").apply { start() }
    }

    private fun registerAudioRouteMonitor() {
        val manager = getSystemService(Context.AUDIO_SERVICE) as AudioManager
        val callback = object : AudioDeviceCallback() {
            override fun onAudioDevicesAdded(addedDevices: Array<out AudioDeviceInfo>) {
                stopForAudioRouteChange()
            }

            override fun onAudioDevicesRemoved(removedDevices: Array<out AudioDeviceInfo>) {
                stopForAudioRouteChange()
            }
        }
        audioManager = manager
        audioDeviceCallback = callback
        manager.registerAudioDeviceCallback(callback, Handler(Looper.getMainLooper()))
    }

    private fun stopForAudioRouteChange() {
        if (!running) return
        // Stop rather than continue with stale capture state after a route change.
        stopCapture(
            "route_changed",
            detail = "Audio route changed; restart capture to continue.",
        )
        stopSelf()
    }

    private fun stopCapture(
        status: String,
        stopProjection: Boolean = true,
        detail: String? = null,
    ) {
        running = false
        captureSession += 1
        pcmQueue.closeAndClear()
        val manager = audioManager
        val routeCallback = audioDeviceCallback
        if (manager != null && routeCallback != null) {
            manager.unregisterAudioDeviceCallback(routeCallback)
        }
        audioManager = null
        audioDeviceCallback = null
        recorder?.let { audioRecord ->
            try {
                if (audioRecord.recordingState == AudioRecord.RECORDSTATE_RECORDING) audioRecord.stop()
            } catch (_: IllegalStateException) {
                // The recorder may already have stopped after projection revocation.
            }
            audioRecord.release()
        }
        recorder = null
        val captureReader = readerThread
        val pcmDispatcher = dispatchThread
        readerThread = null
        dispatchThread = null
        captureReader?.interrupt()
        pcmDispatcher?.interrupt()
        joinWorker(captureReader)
        joinWorker(pcmDispatcher)

        val currentProjection = projection
        val currentProjectionCallback = projectionCallback
        if (currentProjection != null && currentProjectionCallback != null) {
            currentProjection.unregisterCallback(currentProjectionCallback)
        }
        projectionCallback = null
        projection = null
        if (stopProjection) currentProjection?.stop()

        if (status != "revoked") AudioCaptureEvents.emitState(status, detail)
        stopForeground(STOP_FOREGROUND_REMOVE)
    }

    private fun joinWorker(thread: Thread?) {
        if (thread == null || thread === Thread.currentThread()) return
        try {
            thread.join(500)
        } catch (_: InterruptedException) {
            Thread.currentThread().interrupt()
        }
    }

    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                CHANNEL_ID,
                "Audio playback capture",
                NotificationManager.IMPORTANCE_LOW,
            )
            getSystemService(NotificationManager::class.java).createNotificationChannel(channel)
        }
    }

    private fun buildNotification(): Notification {
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }
        return builder
            .setContentTitle("EqualizerPro audio capture")
            .setContentText("Capturing permitted app audio. Stop capture in EqualizerPro.")
            .setSmallIcon(android.R.drawable.ic_media_play)
            .setOngoing(true)
            .build()
    }

    override fun onDestroy() {
        stopCapture("stopped")
        super.onDestroy()
    }
}
