package com.example.sound_analysis_app

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Intent
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import androidx.core.app.NotificationCompat
import androidx.lifecycle.LifecycleService

class BackgroundVideoService : LifecycleService() {
    companion object {
        const val ACTION_START = "com.example.sound_analysis_app.START_BACKGROUND_VIDEO"
        const val ACTION_STOP = "com.example.sound_analysis_app.STOP_BACKGROUND_VIDEO"
    }

    private val TAG = "BackgroundVideoService"
    @Volatile private var isRecording = false
    @Volatile private var isStarting = false
    @Volatile private var isCancelled = false
    private val mainHandler = Handler(Looper.getMainLooper())
    private var heartbeatRunnable: Runnable? = null
    private var restartRunnable: Runnable? = null
    private var wakeLock: PowerManager.WakeLock? = null

    private val NOTIFICATION_ID = 2

    override fun onBind(intent: Intent): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_STOP -> {
                android.util.Log.d(TAG, "Stop action received")
                stopRecordingAndRelease()
                stopSelf()
                return START_NOT_STICKY
            }
            ACTION_START -> {
                android.util.Log.d(TAG, "Start action received")
            }
        }

        if (isRecording || isStarting) {
            android.util.Log.d(TAG, "Recording already active")
            return START_STICKY
        }

        try {
            startForeground(NOTIFICATION_ID, createNotification())
        } catch (e: Exception) {
            android.util.Log.e(TAG, "startForeground failed: ${e.message}", e)
            return START_NOT_STICKY
        }

        acquireWakeLock()
        startHeartbeat()
        isStarting = true
        startBackgroundRecording()
        return START_STICKY
    }

    private fun createNotification(): Notification {
        val channelId = "video_channel"
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                channelId,
                "Background Video",
                NotificationManager.IMPORTANCE_LOW
            )
            val manager = getSystemService(NotificationManager::class.java)
            manager.createNotificationChannel(channel)
        }
        return NotificationCompat.Builder(this, channelId)
            .setContentTitle("Guardian Angel — Recording")
            .setContentText("Background video recording active")
            .setSmallIcon(R.mipmap.ic_launcher)
            .build()
    }

    private fun startBackgroundRecording() {
        // Camera2 from a service is blocked on OPPO/OnePlus (ColorOS) and restricted on
        // Android 11+ generally. We launch a transparent Activity instead — the Activity
        // context satisfies the OS camera policy while remaining invisible to the user.
        android.util.Log.d(TAG, "Launching transparent VideoRecordingActivity for background camera access")
        val intent = Intent(this, VideoRecordingActivity::class.java).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_NO_ANIMATION)
            setPackage(packageName)
        }
        try {
            startActivity(intent)
            isRecording = true
            isStarting = false
            android.util.Log.d(TAG, "VideoRecordingActivity launched successfully")
        } catch (e: Exception) {
            android.util.Log.e(TAG, "Failed to launch VideoRecordingActivity: ${e.message}", e)
            isStarting = false
            isRecording = false
            scheduleRetry()
        }
    }

    private fun stopRecordingAndRelease() {
        isCancelled = true
        // Tell the transparent VideoRecordingActivity to stop and finish
        try {
            sendBroadcast(Intent(VideoRecordingActivity.ACTION_STOP))
            android.util.Log.d(TAG, "Stop broadcast sent to VideoRecordingActivity")
        } catch (e: Exception) {
            android.util.Log.e(TAG, "Failed to send stop broadcast: ${e.message}")
        }
        isRecording = false
        isStarting = false
        stopHeartbeat()
        cancelRetry()
        releaseWakeLock()
    }

    private fun startHeartbeat() {
        stopHeartbeat()
        heartbeatRunnable = object : Runnable {
            override fun run() {
                if (isRecording) {
                    android.util.Log.d(TAG, "Heartbeat: background video recording active")
                    updateNotification("Background video recording active")
                }
                heartbeatRunnable?.let { mainHandler.postDelayed(it, 10_000) }
            }
        }
        heartbeatRunnable?.let { mainHandler.post(it) }
    }

    private fun stopHeartbeat() {
        heartbeatRunnable?.let { mainHandler.removeCallbacks(it) }
        heartbeatRunnable = null
    }

    private fun scheduleRetry() {
        cancelRetry()
        restartRunnable = object : Runnable {
            override fun run() {
                if (isRecording || isStarting) return
                android.util.Log.d(TAG, "Retrying background video recording")
                startBackgroundRecording()
            }
        }
        restartRunnable?.let { mainHandler.postDelayed(it, 15_000) }
    }

    private fun cancelRetry() {
        restartRunnable?.let { mainHandler.removeCallbacks(it) }
        restartRunnable = null
    }

    private fun acquireWakeLock() {
        try {
            val powerManager = getSystemService(POWER_SERVICE) as PowerManager
            wakeLock = powerManager.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "guardian_angel:video_recorder")
            wakeLock?.acquire()
            android.util.Log.d(TAG, "Wake lock acquired")
        } catch (e: Exception) {
            android.util.Log.e(TAG, "Wake lock acquisition failed: ${e.message}")
        }
    }

    private fun releaseWakeLock() {
        try {
            wakeLock?.let {
                if (it.isHeld) it.release()
            }
        } catch (e: Exception) {
            android.util.Log.e(TAG, "Wake lock release failed: ${e.message}")
        }
        wakeLock = null
    }

    private fun updateNotification(text: String) {
        try {
            val notification = createNotification().apply {
                flags = Notification.FLAG_ONGOING_EVENT
            }
            val manager = getSystemService(NotificationManager::class.java)
            manager.notify(NOTIFICATION_ID, notification)
        } catch (e: Exception) {
            android.util.Log.e(TAG, "Notification update failed: ${e.message}")
        }
    }

    override fun onDestroy() {
        android.util.Log.d(TAG, "Service destroyed, stopping recording")
        stopRecordingAndRelease()
        super.onDestroy()
    }

    override fun onTaskRemoved(rootIntent: Intent?) {
        super.onTaskRemoved(rootIntent)
        android.util.Log.d(TAG, "Task removed; keeping background recording service alive")
    }
}