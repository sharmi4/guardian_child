package com.example.sound_analysis_app

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.pm.PackageManager
import android.media.MediaRecorder
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.util.Log
import androidx.core.app.NotificationCompat
import androidx.core.content.ContextCompat
import androidx.lifecycle.LifecycleService
import androidx.camera.core.CameraSelector
import androidx.camera.lifecycle.ProcessCameraProvider
import androidx.camera.video.*
import java.io.File
import kotlin.math.log10

class SoundForegroundService : LifecycleService() {

    companion object {
        private const val TAG = "SoundService"
        private const val CHANNEL_ID = "sound_channel"
    }

    // ---------------- AUDIO ----------------
    private var audioRecorder: MediaRecorder? = null
    private lateinit var audioFile: File
    private var isRecordingAudio = false

    // ---------------- VIDEO ----------------
    private var videoRecorder: VideoCapture<Recorder>? = null
    private var videoRecording: Recording? = null

    private val handler = Handler(Looper.getMainLooper())

    override fun onCreate() {
        super.onCreate()

        // 🔹 Step 1: Create notification channel
        createNotificationChannel()

        // 🔹 Step 2: Build notification
        val notification: Notification = buildNotification().build()

        // 🔹 Step 3: Start foreground service
        startForeground(1, notification)

        // 🔹 Step 4: Start monitoring audio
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

        if (ContextCompat.checkSelfPermission(this, Manifest.permission.RECORD_AUDIO)
            != PackageManager.PERMISSION_GRANTED
        ) {
            Log.e(TAG, "No audio permission")
            return
        }

        isRecordingAudio = true
        audioFile = File(getExternalFilesDir(null), "audio_${System.currentTimeMillis()}.m4a")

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
                val amp = try { rec.maxAmplitude } catch (e: Exception) { 0 }
                val db = 20 * log10(amp.toDouble() + 1)
                Log.d(TAG, "Current dB: $db")

                if (db > 70 && isRecordingAudio) {
                    // Loud sound detected
                    stopAudioRecording()

                    // Try converting to WAV; if conversion succeeds send the WAV path, otherwise send original
                    val converted = try {
                        AudioConverter.convertM4AToWav(applicationContext, audioFile.absolutePath)
                    } catch (e: Exception) {
                        Log.w(TAG, "Audio conversion failed: ${e.message}")
                        null
                    }

                    val pathToSend = converted ?: audioFile.absolutePath
                    SoundEventBus.sendSound(pathToSend, db)
                    startVideoRecording()  // Trigger video recording
                    handler.postDelayed({ startAudioMonitoring() }, 1500) // restart audio monitoring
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
        // Use Activity-based recording which provides a Preview surface and avoids
        // "waiting for video keyframe" muxer issues on some devices.
        SoundEventBus.startVideoRecording()
    }

    private fun stopVideoRecording() {
        try {
            videoRecording?.stop()
        } catch (e: Exception) {
            e.printStackTrace()
        } finally {
            videoRecording = null
            videoRecorder = null
        }
    }

    // ---------------- NOTIFICATION ----------------
    private fun buildNotification(): NotificationCompat.Builder {
        return NotificationCompat.Builder(this, CHANNEL_ID)
            .setContentTitle("Guardian Angel")
            .setContentText("Monitoring audio & video")
            .setSmallIcon(R.mipmap.ic_launcher) // Must be a valid drawable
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
                description = "Foreground service for sound/video monitoring"
            }
            val manager = getSystemService(NotificationManager::class.java)
            manager?.createNotificationChannel(channel)
        }
    }
}
