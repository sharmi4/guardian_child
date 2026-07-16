package com.example.sound_analysis_app

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Intent
import android.content.pm.PackageManager
import android.media.MediaRecorder
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.util.Log
import androidx.camera.core.CameraSelector
import androidx.camera.lifecycle.ProcessCameraProvider
import androidx.camera.video.*
import androidx.core.app.NotificationCompat
import androidx.core.content.ContextCompat
import androidx.lifecycle.LifecycleService
import java.io.File
import kotlin.math.log10

class SoundForegroundService : LifecycleService() {

    companion object {
        private const val TAG = "SoundService"
        private const val CHANNEL_ID = "sound_channel"

        var highSoundDetected = false

        /** Latest mic level (dB), updated ~2x per second — used by panic video monitor */
        @Volatile
        var currentDb: Double = 0.0

        const val VOICE_THRESHOLD_DB = 75.0
    }

    // ---------------- AUDIO ----------------
    private var audioRecorder: MediaRecorder? = null
    private lateinit var audioFile: File
    private var isRecordingAudio = false

    // ---------------- VIDEO ----------------
    private var videoRecorder: VideoCapture<Recorder>? = null
    private var videoRecording: Recording? = null
    private var cameraProvider: ProcessCameraProvider? = null

    private val handler = Handler(Looper.getMainLooper())

    override fun onCreate() {
        super.onCreate()

        createNotificationChannel()

        val notification: Notification = buildNotification().build()

        startForeground(101, notification)

        startAudioMonitoring()
    }

    override fun onDestroy() {
        stopAudioRecording()
        stopVideoRecording()
        super.onDestroy()
    }

    // ---------------- AUDIO MONITORING ----------------
    private fun startAudioMonitoring() {

        if (isRecordingAudio) return

        if (
            ContextCompat.checkSelfPermission(
                this,
                Manifest.permission.RECORD_AUDIO
            ) != PackageManager.PERMISSION_GRANTED
        ) {
            Log.e(TAG, "No audio permission")
            return
        }

        isRecordingAudio = true

        audioFile = File(
            getExternalFilesDir(null),
            "audio_${System.currentTimeMillis()}.m4a"
        )

        try {

            audioRecorder = MediaRecorder().apply {

                setAudioSource(MediaRecorder.AudioSource.MIC)

                setOutputFormat(MediaRecorder.OutputFormat.MPEG_4)

                setAudioEncoder(MediaRecorder.AudioEncoder.AAC)

                setAudioSamplingRate(44100)

                setAudioEncodingBitRate(128000)

                setOutputFile(audioFile.absolutePath)

                prepare()

                start()
            }

        } catch (e: Exception) {

            e.printStackTrace()

            isRecordingAudio = false

            return
        }

        // Check audio every 500ms
        handler.postDelayed(object : Runnable {

            override fun run() {

                val rec = audioRecorder ?: return

                val amp = try {
                    rec.maxAmplitude
                } catch (e: Exception) {
                    0
                }

                val db = 20 * log10(amp.toDouble() + 1)
                currentDb = db

                Log.d(TAG, "Current dB: $db")

                // LOUD SOUND DETECTED — aligned with Flutter voiceThreshold = 75.0
                if (db >= 75.0 && isRecordingAudio) {

                    highSoundDetected = true

                    Log.d(TAG, "HIGH SOUND DETECTED")

                    stopAudioRecording()
                    // START VIDEO RECORDING IMMEDIATELY (do not block on audio conversion)
                    startVideoRecording()

                    // Process audio conversion in background to avoid ANR on service main thread.
                    // If conversion fails, fall back to uploading raw audio file.
                    Thread {
                        try {
                            val converted = try {
                                AudioConverter.convertM4AToWav(
                                    applicationContext,
                                    audioFile.absolutePath
                                )
                            } catch (e: Exception) {
                                Log.w(TAG, "Audio conversion failed: ${e.message}")
                                null
                            }

                            val pathToSend = converted ?: audioFile.absolutePath
                            SoundEventBus.sendSound(pathToSend, db)
                        } catch (e: Exception) {
                            Log.e(TAG, "Background audio process failed: ${e.message}", e)
                            // Last-resort fallback event with raw file path.
                            SoundEventBus.sendSound(audioFile.absolutePath, db)
                        }
                    }.start()

                    // RESET FLAG AFTER 10 SECONDS
                    handler.postDelayed({

                        highSoundDetected = false

                        Log.d(TAG, "HIGH SOUND RESET")

                    }, 10000)

                    // RESTART AUDIO MONITORING
                    handler.postDelayed({

                        startAudioMonitoring()

                    }, 1500)

                    return
                }

                handler.postDelayed(this, 500)
            }

        }, 500)
    }

    private fun stopAudioRecording() {

        try {

            audioRecorder?.let { recorder ->

                try {

                    recorder.stop()

                } catch (e: RuntimeException) {

                    Log.e(TAG, "Audio stop failed: ${e.message}")

                } finally {

                    recorder.reset()

                    recorder.release()

                    audioRecorder = null

                    isRecordingAudio = false
                }
            }

        } catch (e: Exception) {

            e.printStackTrace()

            audioRecorder = null

            isRecordingAudio = false
        }
    }

    // ---------------- VIDEO RECORDING ----------------
    fun startVideoRecording() {
        // Try the 1-second native detection recorder first. If it does not
        // acquire camera quickly on this device, fall back to the legacy
        // background activity-based recorder.
        try {
            val intent = Intent(this, DetectionForegroundService::class.java).apply {
                action = DetectionForegroundService.ACTION_START
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                startForegroundService(intent)
            } else {
                startService(intent)
            }
            Log.d(TAG, "Video recording requested via DetectionForegroundService")

            handler.postDelayed({
                if (!DetectionForegroundService.isCameraInUse()) {
                    Log.w(TAG, "Detection service camera inactive. Falling back to BackgroundVideoService")
                    startLegacyBackgroundVideo()
                }
            }, 2500)
        } catch (e: Exception) {
            Log.e(TAG, "Failed to start DetectionForegroundService for video: ${e.message}", e)
            startLegacyBackgroundVideo()
        }
    }

    private fun startLegacyBackgroundVideo() {
        try {
            val fallbackIntent = Intent(this, BackgroundVideoService::class.java).apply {
                action = BackgroundVideoService.ACTION_START
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                startForegroundService(fallbackIntent)
            } else {
                startService(fallbackIntent)
            }
            Log.d(TAG, "Legacy background video service start requested")
        } catch (fallbackError: Exception) {
            Log.e(TAG, "Failed to start legacy background video service: ${fallbackError.message}", fallbackError)
        }
    }

    fun stopVideoRecording() {
        try {
            val detectionIntent = Intent(this, DetectionForegroundService::class.java).apply {
                action = DetectionForegroundService.ACTION_STOP
            }
            startService(detectionIntent)

            val intent = Intent(this, BackgroundVideoService::class.java).apply {
                action = BackgroundVideoService.ACTION_STOP
            }

            startService(intent)
            Log.d(TAG, "Video services stop requested")
        } catch (e: Exception) {
            Log.e(TAG, "Failed to stop video services: ${e.message}", e)
        }
    }

    // ---------------- NOTIFICATION ----------------
    private fun buildNotification(): NotificationCompat.Builder {

        return NotificationCompat.Builder(this, CHANNEL_ID)
            .setContentTitle("Guardian Angel")
            .setContentText("Monitoring audio & video")
            .setSmallIcon(R.mipmap.ic_launcher)
            .setOngoing(true)
            .setPriority(NotificationCompat.PRIORITY_LOW)
    }

    private fun createNotificationChannel() {

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {

            val channel = NotificationChannel(
                CHANNEL_ID,
                "Sound Monitor",
                NotificationManager.IMPORTANCE_LOW
            ).apply {

                description =
                    "Foreground service for sound/video monitoring"
            }

            val manager =
                getSystemService(NotificationManager::class.java)

            manager?.createNotificationChannel(channel)
        }
    }
}