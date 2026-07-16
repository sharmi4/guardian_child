package com.example.sound_analysis_app

import android.Manifest
import android.content.BroadcastReceiver
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Color
import android.media.MediaMetadataRetriever
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.util.Log
import android.view.ViewGroup
import android.view.WindowManager
import android.widget.FrameLayout
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import okhttp3.MediaType.Companion.toMediaTypeOrNull
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import org.json.JSONObject
import androidx.appcompat.app.AppCompatActivity
import androidx.camera.core.CameraSelector
import androidx.camera.core.Preview
import androidx.camera.lifecycle.ProcessCameraProvider
import androidx.camera.video.FileOutputOptions
import androidx.camera.video.Quality
import androidx.camera.video.QualitySelector
import androidx.camera.video.Recorder
import androidx.camera.video.Recording
import androidx.camera.video.VideoCapture
import androidx.camera.video.VideoRecordEvent
import androidx.camera.view.PreviewView
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import java.io.File

class VideoRecordingActivity : AppCompatActivity() {

    private val THREAD_API_URL = "https://api.myguardianangel.in/api/v1/child/thread"
    private val NOTIFICATION_CHANNEL_ID = "emergency_alert_channel"  
    private val NOTIFICATION_ID = 1001

    companion object {
        private const val TAG = "VideoRecordingActivity"
        const val ACTION_STOP = "com.example.sound_analysis_app.STOP_VIDEO_RECORDING"
        private const val TARGET_SEGMENT_DURATION_MS = 30_000L
        // Stop slightly after 30s so saved clips are reliably >= 30 seconds.
        private const val SEGMENT_STOP_DELAY_MS = 30_600L
    }

    private val stopReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context?, intent: Intent?) {
            Log.d(TAG, "Stop broadcast received — finishing recording activity")
            try { recording?.stop() } catch (_: Exception) {}
            finish()
        }
    }

    private val REQUIRED_PERMISSIONS = arrayOf(
        Manifest.permission.CAMERA,
        Manifest.permission.RECORD_AUDIO
    )

    private val REQUEST_PERMISSIONS = 42

    private lateinit var preview: PreviewView

    private lateinit var capture: VideoCapture<Recorder>

    private var recording: Recording? = null

    private var analysisRunning = false

    private var periodicAnalyzerRunning = false

    private var recordingActive = false

    private var lastBitmap: Bitmap? = null

    private var highMovementDetected = false

    private val analyzerHandler = Handler(Looper.getMainLooper())
    private var segmentStopRunnable: Runnable? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)

        createNotificationChannel()

        preview = PreviewView(this)

        // Force TextureView-backed preview. Some OEMs ignore alpha on SurfaceView,
        // which can make camera feed visible even when preview alpha is 0.
        preview.implementationMode = PreviewView.ImplementationMode.COMPATIBLE
        preview.layoutParams = FrameLayout.LayoutParams(
            ViewGroup.LayoutParams.MATCH_PARENT,
            ViewGroup.LayoutParams.MATCH_PARENT
        )

        setContentView(preview)

        // Show the live camera preview during recording.
        preview.alpha = 1f
        preview.visibility = android.view.View.VISIBLE

        // Register stop receiver so BackgroundVideoService can shut us down cleanly
        registerReceiver(stopReceiver, IntentFilter(ACTION_STOP))

        window.addFlags(
            WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
        )

        try {
            setTurnScreenOn(true)
            setShowWhenLocked(true)
        } catch (_: Exception) {
        }

        if (allPermissionsGranted()) {
            startCamera()
        } else {
            ActivityCompat.requestPermissions(
                this,
                REQUIRED_PERMISSIONS,
                REQUEST_PERMISSIONS
            )
        }
    }

    // ---------------------------------------------------
    // PERMISSION
    // ---------------------------------------------------
    private fun allPermissionsGranted(): Boolean {

        return REQUIRED_PERMISSIONS.all {

            ContextCompat.checkSelfPermission(
                this,
                it
            ) == PackageManager.PERMISSION_GRANTED
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {

        super.onRequestPermissionsResult(
            requestCode,
            permissions,
            grantResults
        )

        if (requestCode == REQUEST_PERMISSIONS) {

            if (
                grantResults.isNotEmpty()
                &&
                grantResults.all {
                    it == PackageManager.PERMISSION_GRANTED
                }
            ) {

                startCamera()

            } else {

                Log.e(TAG, "Permissions denied")

                finish()
            }
        }
    }

    // ---------------------------------------------------
    // CAMERA
    // ---------------------------------------------------
    private fun startCamera() {

        try {

            val future =
                ProcessCameraProvider.getInstance(this)

            future.addListener({

                try {

                    val provider = future.get()

                    val previewUse =
                        Preview.Builder().build().apply {

                            setSurfaceProvider(
                                preview.surfaceProvider
                            )
                        }

                    val recorder =
                        Recorder.Builder()
                            .setQualitySelector(
                                QualitySelector.from(
                                    Quality.HD
                                )
                            )
                            .build()

                    capture =
                        VideoCapture.withOutput(recorder)

                    provider.unbindAll()

                    provider.bindToLifecycle(
                        this,
                        CameraSelector.DEFAULT_BACK_CAMERA,
                        previewUse,
                        capture
                    )

                    startContinuousRecording()

                } catch (e: Exception) {

                    Log.e(
                        TAG,
                        "Camera bind failed: ${e.message}"
                    )

                    e.printStackTrace()
                }

            }, ContextCompat.getMainExecutor(this))

        } catch (e: Exception) {

            Log.e(
                TAG,
                "startCamera error: ${e.message}"
            )

            e.printStackTrace()
        }
    }

    // ---------------------------------------------------
    // MOVEMENT DETECTION
    // ---------------------------------------------------
    private fun detectFastMovement(
        oldBitmap: Bitmap,
        newBitmap: Bitmap
    ): Boolean {

        try {

            val width = 50
            val height = 50

            val oldSmall =
                Bitmap.createScaledBitmap(
                    oldBitmap,
                    width,
                    height,
                    false
                )

            val newSmall =
                Bitmap.createScaledBitmap(
                    newBitmap,
                    width,
                    height,
                    false
                )

            var diffCount = 0

            for (x in 0 until width step 5) {

                for (y in 0 until height step 5) {

                    val p1 = oldSmall.getPixel(x, y)
                    val p2 = newSmall.getPixel(x, y)

                    val r =
                        kotlin.math.abs(
                            Color.red(p1) - Color.red(p2)
                        )

                    val g =
                        kotlin.math.abs(
                            Color.green(p1) - Color.green(p2)
                        )

                    val b =
                        kotlin.math.abs(
                            Color.blue(p1) - Color.blue(p2)
                        )

                    if ((r + g + b) > 40) {
                        diffCount++
                    }
                }
            }

            Log.d(TAG, "Movement diffCount = $diffCount")

            return diffCount > 20

        } catch (e: Exception) {

            Log.e(
                TAG,
                "Movement detection failed: ${e.message}"
            )
        }

        return false
    }

    // ---------------------------------------------------
    // CONTINUOUS RECORDING
    // ---------------------------------------------------
    private fun startContinuousRecording() {

        val file = File(
            getExternalFilesDir(null),
            "video_${System.currentTimeMillis()}.mp4"
        )

        val options =
            FileOutputOptions.Builder(file).build()

        val analyzerRunnable = object : Runnable {

            override fun run() {

                try {

                    if (!recordingActive || recording == null) {
                        periodicAnalyzerRunning = false
                        return
                    }

                    val bmp = preview.bitmap

                    if (bmp != null && !analysisRunning) {

                        // ----------------------------
                        // MOVEMENT DETECTION
                        // ----------------------------
                        lastBitmap?.let { oldBmp ->

                            highMovementDetected =
                                detectFastMovement(
                                    oldBmp,
                                    bmp
                                )

                            if (highMovementDetected) {

                                Log.d(
                                    TAG,
                                    "FAST MOVEMENT DETECTED"
                                )
                            }
                        }

                        lastBitmap = bmp

                        analysisRunning = true

                        Thread {

                            try {

                                // ----------------------------
                                // AI THREAT DETECTION
                                // ----------------------------
                                val aiThreatDetected =
                                    TFLiteVideoAnalyzer.detectBitmap(
                                        this@VideoRecordingActivity,
                                        bmp
                                    )

                                // ----------------------------
                                // FINAL THREAT LOGIC
                                // ----------------------------
                                val finalThreat =
                                    aiThreatDetected
                                            ||
                                            (
                                                    SoundForegroundService.highSoundDetected
                                                            &&
                                                            highMovementDetected
                                                    )

                                Log.d(
                                    TAG,
                                    "Threat => AI:$aiThreatDetected Sound:${SoundForegroundService.highSoundDetected} Movement:$highMovementDetected"
                                )

                                // ----------------------------
                                // STORE THREAT FLAG
                                // ----------------------------
                                if (finalThreat) {

                                    Log.d(
                                        TAG,
                                        "FINAL THREAT DETECTED"
                                    )

                                    getSharedPreferences(
                                        "FlutterSharedPreferences",
                                        MODE_PRIVATE
                                    ).edit()
                                        .putBoolean(
                                            "current_segment_threat",
                                            true
                                        )
                                        .apply()
                                }

                            } catch (e: Exception) {

                                Log.e(
                                    TAG,
                                    "AI Detection error: ${e.message}"
                                )

                            } finally {

                                analysisRunning = false
                            }

                        }.start()
                    }

                } catch (e: Exception) {

                    Log.e(
                        TAG,
                        "Analyzer loop error: ${e.message}"
                    )

                } finally {

                    if (periodicAnalyzerRunning) {

                        analyzerHandler.postDelayed(
                            this,
                            1000
                        )
                    }
                }
            }
        }

        try {

            recording =
                capture.output
                    .prepareRecording(
                        this,
                        options
                    )
                    .withAudioEnabled()
                    .start(
                        ContextCompat.getMainExecutor(this)
                    ) { event ->

                        when (event) {

                            is VideoRecordEvent.Start -> {

                                Log.d(
                                    TAG,
                                    "Recording started"
                                )

                                recordingActive = true

                                if (!periodicAnalyzerRunning) {

                                    periodicAnalyzerRunning = true

                                    analyzerHandler.postDelayed(
                                        analyzerRunnable,
                                        1000
                                    )
                                }

                                segmentStopRunnable?.let { analyzerHandler.removeCallbacks(it) }
                                segmentStopRunnable = Runnable {
                                    try {
                                        Log.d(TAG, "Stopping current segment after ${SEGMENT_STOP_DELAY_MS}ms")
                                        recording?.stop()
                                    } catch (e: Exception) {
                                        Log.e(TAG, "Failed to stop segment: ${e.message}")
                                    }
                                }
                                analyzerHandler.postDelayed(segmentStopRunnable!!, SEGMENT_STOP_DELAY_MS)
                            }

                            is VideoRecordEvent.Finalize -> {

                                Log.d(
                                    TAG,
                                    "Recording finalized"
                                )

                                recordingActive = false

                                periodicAnalyzerRunning = false

                                analyzerHandler.removeCallbacksAndMessages(
                                    null
                                )

                                segmentStopRunnable = null

                                // Keep rolling capture: start next clip immediately,
                                // then process/upload the finalized clip in background.
                                if (!isFinishing && !isDestroyed) {
                                    runOnUiThread {
                                        if (!isFinishing && !isDestroyed) {
                                            startContinuousRecording()
                                        }
                                    }
                                }

                                Thread {

                                    try {

                                        val prefs =
                                            getSharedPreferences(
                                                "FlutterSharedPreferences",
                                                MODE_PRIVATE
                                            )

                                        // ----------------------------
                                        // THREAT FLAG
                                        // ----------------------------
                                        val movementThreat =
                                            prefs.getBoolean(
                                                "current_segment_threat",
                                                false
                                            )

                                        // ----------------------------
                                        // AI VIDEO CHECK
                                        // ----------------------------
                                        val aiThreat =
                                            TFLiteVideoAnalyzer.detectThreat(
                                                this@VideoRecordingActivity,
                                                file.absolutePath,
                                                0.2f
                                            )

                                        val finalThreat =
                                            aiThreat || movementThreat

                                        Log.d(
                                            TAG,
                                            "FINAL VIDEO THREAT = $finalThreat"
                                        )

                                        // RESET FLAG
                                        prefs.edit()
                                            .putBoolean(
                                                "current_segment_threat",
                                                false
                                            )
                                            .apply()

                                        // ----------------------------
                                        // COPY VIDEO FOR UPLOAD
                                        // ----------------------------
                                        val durationMs = getVideoDurationMs(file)
                                        if (durationMs < TARGET_SEGMENT_DURATION_MS) {
                                            Log.w(
                                                TAG,
                                                "Skipping upload: clip duration ${durationMs}ms is below required ${TARGET_SEGMENT_DURATION_MS}ms"
                                            )
                                            try { file.delete() } catch (_: Exception) {}
                                            return@Thread
                                        }

                                        val queuedFile = File(
                                            file.parentFile,
                                            "${file.nameWithoutExtension}_clip.mp4"
                                        )

                                        try {
                                            file.copyTo(queuedFile, overwrite = true)
                                            file.delete()
                                        } catch (e: Exception) {
                                            Log.e(TAG, "Failed to copy queued video: ${e.message}")
                                        }

                                        val queuedPath = queuedFile.absolutePath

                                        // ----------------------------
                                        // SAVE FOR UPLOAD
                                        // ----------------------------
                                        val existing =
                                            prefs.getString(
                                                "flutter.pending_videos",
                                                ""
                                            )
                                                ?: prefs.getString(
                                                "pending_videos",
                                                ""
                                            ) ?: ""

                                        val updated =
                                            if (existing.isEmpty()) {
                                                queuedPath
                                            } else {
                                                "$existing|$queuedPath"
                                            }

                                        prefs.edit()
                                            .putString(
                                                "flutter.pending_videos",
                                                updated
                                            )
                                            .putString(
                                                "pending_videos",
                                                updated
                                            )
                                            .apply()

                                        Log.d(
                                            TAG,
                                            "Queued video upload: $queuedPath"
                                        )

                                        // ----------------------------
                                        // SEND TO FLUTTER
                                        // ----------------------------
                                        SoundEventBus.sendVideoPath(
                                            queuedPath,
                                            finalThreat
                                        )

                                        // ----------------------------
                                        // EMERGENCY ALERT: CALL THREAD API & NOTIFY
                                        // ----------------------------
                                        if (finalThreat) {
                                            sendEmergencyAlert()
                                            showEmergencyNotification()
                                        }

                                    } catch (e: Exception) {

                                        Log.e(
                                            TAG,
                                            "Finalize process failed: ${e.message}"
                                        )
                                    }

                                }.start()
                            }
                        }
                    }

        } catch (e: Exception) {

            Log.e(
                TAG,
                "Recording failed: ${e.message}"
            )

            e.printStackTrace()
        }

        // Keep recording until the background service explicitly stops it.
    }

    override fun onDestroy() {

        try { unregisterReceiver(stopReceiver) } catch (_: Exception) {}

        try {

            recording?.stop()

        } catch (_: Exception) {
        }

        analyzerHandler.removeCallbacksAndMessages(null)

        super.onDestroy()
    }

    private fun getVideoDurationMs(file: File): Long {
        var retriever: MediaMetadataRetriever? = null
        return try {
            retriever = MediaMetadataRetriever()
            retriever.setDataSource(file.absolutePath)
            val duration = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)
            duration?.toLongOrNull() ?: 0L
        } catch (e: Exception) {
            Log.e(TAG, "Failed to read video duration: ${e.message}")
            0L
        } finally {
            try { retriever?.release() } catch (_: Exception) {}
        }
    }

    // ---------------------------------------------
    // EMERGENCY ALERT: CALL THREAD API
    // ---------------------------------------------
    private fun sendEmergencyAlert() {
        Thread {
            try {
                val client = OkHttpClient()
                val json = JSONObject()
                // Add required fields to the JSON body as per your API spec
                json.put("message", "Panic/Threat detected by device.")
                // Add more fields if needed (e.g., userId, location, etc.)

                val body = json.toString().toRequestBody("application/json".toMediaTypeOrNull())
                val request = Request.Builder()
                    .url(THREAD_API_URL)
                    .post(body)
                    .build()
                val response = client.newCall(request).execute()
                Log.d(TAG, "Thread API response: ${response.code}")
            } catch (e: Exception) {
                Log.e(TAG, "Thread API call failed: ${e.message}")
            }
        }.start()
    }

    // ---------------------------------------------
    // SHOW EMERGENCY NOTIFICATION
    // ---------------------------------------------
    private fun showEmergencyNotification() {
        val intent = Intent(this, VideoRecordingActivity::class.java)
        intent.flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK
        val pendingIntent = PendingIntent.getActivity(this, 0, intent, PendingIntent.FLAG_IMMUTABLE)

        val builder = NotificationCompat.Builder(this, NOTIFICATION_CHANNEL_ID)
            .setSmallIcon(android.R.drawable.ic_dialog_alert)
            .setContentTitle("Emergency Alert")
            .setContentText("Panic/Threat detected! Emergency contacts/services have been notified.")
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setContentIntent(pendingIntent)
            .setAutoCancel(true)

        with(NotificationManagerCompat.from(this)) {
            notify(NOTIFICATION_ID, builder.build())
        }
    }

    // ---------------------------------------------
    // CREATE NOTIFICATION CHANNEL
    // ---------------------------------------------
    private fun createNotificationChannel() {
        if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.O) {
            val name = "Emergency Alert Channel"
            val descriptionText = "Channel for emergency threat alerts"
            val importance = NotificationManager.IMPORTANCE_HIGH
            val channel = NotificationChannel(NOTIFICATION_CHANNEL_ID, name, importance).apply {
                description = descriptionText
            }
            val notificationManager: NotificationManager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            notificationManager.createNotificationChannel(channel)
        }
    }
}