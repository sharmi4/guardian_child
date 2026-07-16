package com.example.sound_analysis_app

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Intent
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.location.Location
import android.media.AudioFormat
import android.media.AudioRecord
import android.media.MediaRecorder
import android.media.MediaMetadataRetriever
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.util.Log
import androidx.camera.core.CameraSelector
import androidx.camera.lifecycle.ProcessCameraProvider
import androidx.camera.video.FileOutputOptions
import androidx.camera.video.Quality
import androidx.camera.video.QualitySelector
import androidx.camera.video.Recorder
import androidx.camera.video.Recording
import androidx.camera.video.VideoCapture
import androidx.camera.video.VideoRecordEvent
import androidx.core.app.NotificationCompat
import androidx.core.app.ServiceCompat
import androidx.core.content.ContextCompat
import androidx.lifecycle.LifecycleService
import com.google.android.gms.location.FusedLocationProviderClient
import com.google.android.gms.location.LocationCallback
import com.google.android.gms.location.LocationRequest
import com.google.android.gms.location.LocationResult
import com.google.android.gms.location.LocationServices
import com.google.android.gms.location.Priority
import java.io.File
import java.nio.ByteBuffer
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean
import android.media.MediaExtractor
import android.media.MediaCodec
import android.media.MediaFormat
import android.media.MediaMuxer
import kotlin.math.abs
import kotlin.math.log10
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.MultipartBody
import okhttp3.RequestBody.Companion.toRequestBody
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.asRequestBody
import org.json.JSONObject

/**
 * Lightweight Android monitor (stable):
 * - GPS + mic level every 1s (no extra foreground sound service)
 * - 30s video only after speed high for 3s; 20s cooldown between segments
 * - No per-frame bitmap analysis (prevents OOM / SIGKILL)
 */
class DetectionForegroundService : LifecycleService() {

    companion object {
        private const val TAG = "PanicMonitor"
        private const val CHANNEL_ID = "panic_monitor_channel"
        private const val NOTIFICATION_ID = 102
        const val SPEED_THRESHOLD_MS = 2.5
        private const val MAX_SPEED_MS = 12.0
        private const val TARGET_UPLOAD_DURATION_MS = 30_000L
        // Stop slightly after 30s to avoid encoder/muxer trimming that can yield shorter files.
        private const val SEGMENT_STOP_DELAY_MS = 30_600L
        private const val MONITOR_INTERVAL_MS = 1000L
        private const val SEGMENT_COOLDOWN_MS = 0L
        private const val SPEED_STREAK_REQUIRED = 0
        const val ACTION_START = "com.example.sound_analysis_app.PANIC_MONITOR_START"
        const val ACTION_STOP = "com.example.sound_analysis_app.PANIC_MONITOR_STOP"

        @Volatile
        private var isServiceRunning = false

        @Volatile
        private var serviceInstance: DetectionForegroundService? = null

        fun isCameraInUse(): Boolean {
            val svc = serviceInstance ?: return false
            return isServiceRunning && (
                svc.isRecordingSegment.get() ||
                svc.isCameraBinding.get() ||
                svc.activeRecording != null
            )
        }
    }

    private lateinit var fusedClient: FusedLocationProviderClient
    private lateinit var locationCallback: LocationCallback
    private var locationUpdatesActive = false

    private var lastLocation: Location? = null
    private var lastLocationTimeMs: Long = 0
    private var currentSpeedMs: Double = 0.0
    private var speedHighStreak = 0
    private var lastSegmentEndedAt = 0L

    private var cameraProvider: ProcessCameraProvider? = null
    private var videoCapture: VideoCapture<Recorder>? = null
    private var activeRecording: Recording? = null
    private var segmentStopRunnable: Runnable? = null
    private val isRecordingSegment = AtomicBoolean(false)
    private val isCameraBinding = AtomicBoolean(false)

    private var segmentHadHighSpeed = false
    private var segmentHadHighVoice = false
    private var segmentMaxSpeed = 0.0
    private var segmentMaxDb = 0.0

    private var audioRecord: AudioRecord? = null
    private var localDb: Double = 0.0
    private val httpClient = OkHttpClient()

    private val mainHandler = Handler(Looper.getMainLooper())
    private val finalizeExecutor = Executors.newSingleThreadExecutor()
    private var monitorTickRunning = false

    private val monitorTick = object : Runnable {
        override fun run() {
            if (!isServiceRunning) return
            try {
                sampleLevelsAndMaybeRecord()
            } catch (e: Exception) {
                Log.e(TAG, "Monitor tick error: ${e.message}")
            }
            mainHandler.postDelayed(this, MONITOR_INTERVAL_MS)
        }
    }

    override fun onCreate() {
        super.onCreate()
        serviceInstance = this
        createNotificationChannel()
        fusedClient = LocationServices.getFusedLocationProviderClient(this)
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        super.onStartCommand(intent, flags, startId)

        when (intent?.action) {
            ACTION_STOP -> {
                stopMonitoring()
                isServiceRunning = false
                stopSelf()
                return START_NOT_STICKY
            }
        }

        if (isServiceRunning) {
            if (!isRecordingSegment.get() && activeRecording == null) {
                mainHandler.post { tryStartSegment() }
            }
            return START_STICKY
        }
        isServiceRunning = true

        try {
            val notification = buildNotification()
            val fgTypes = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                ServiceInfo.FOREGROUND_SERVICE_TYPE_CAMERA or
                    ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE or
                    ServiceInfo.FOREGROUND_SERVICE_TYPE_LOCATION
            } else {
                0
            }
            ServiceCompat.startForeground(this, NOTIFICATION_ID, notification, fgTypes)
        } catch (e: Exception) {
            Log.e(TAG, "startForeground failed: ${e.message}")
            isServiceRunning = false
            stopSelf()
            return START_NOT_STICKY
        }

        Log.d(TAG, "DetectionForegroundService started")

        startAudioLevelMonitor()
        startLocationUpdates()
        startMonitorTick()

        mainHandler.postDelayed({
            if (isServiceRunning) {
                Log.d(TAG, "Service started; beginning recording loop")
                tryStartSegment()
            }
        }, 1000)

        return START_STICKY
    }

    private fun currentVoiceDb(): Double {
        readLocalAudioDb()
        return maxOf(localDb, SoundForegroundService.currentDb)
    }

    private fun startAudioLevelMonitor() {
        if (ContextCompat.checkSelfPermission(this, Manifest.permission.RECORD_AUDIO)
            != PackageManager.PERMISSION_GRANTED
        ) {
            return
        }
        try {
            val sampleRate = 8000
            val minBuf = AudioRecord.getMinBufferSize(
                sampleRate,
                AudioFormat.CHANNEL_IN_MONO,
                AudioFormat.ENCODING_PCM_16BIT
            )
            if (minBuf <= 0) return

            audioRecord = AudioRecord(
                MediaRecorder.AudioSource.MIC,
                sampleRate,
                AudioFormat.CHANNEL_IN_MONO,
                AudioFormat.ENCODING_PCM_16BIT,
                minBuf * 2
            )
            audioRecord?.startRecording()
        } catch (e: Exception) {
            Log.e(TAG, "AudioRecord start failed: ${e.message}")
            audioRecord = null
        }
    }

    private fun readLocalAudioDb() {
        val rec = audioRecord ?: return
        try {
            val buffer = ShortArray(256)
            val read = rec.read(buffer, 0, buffer.size)
            if (read > 0) {
                var maxAmp = 0
                for (i in 0 until read) {
                    val v = abs(buffer[i].toInt())
                    if (v > maxAmp) maxAmp = v
                }
                localDb = 20 * log10(maxAmp.toDouble() + 1)
            }
        } catch (_: Exception) {
        }
    }

    private fun stopAudioLevelMonitor() {
        try {
            audioRecord?.stop()
            audioRecord?.release()
        } catch (_: Exception) {
        }
        audioRecord = null
    }

    private fun startMonitorTick() {
        if (monitorTickRunning) return
        monitorTickRunning = true
        mainHandler.postDelayed(monitorTick, MONITOR_INTERVAL_MS)
    }

    private fun sampleLevelsAndMaybeRecord() {
        val voiceDb = currentVoiceDb()
        val highSpeed = currentSpeedMs >= SPEED_THRESHOLD_MS
        val highVoice = voiceDb >= SoundForegroundService.VOICE_THRESHOLD_DB

        if (highSpeed) {
            speedHighStreak++
        } else {
            speedHighStreak = 0
        }

        if (isRecordingSegment.get()) {
            if (highSpeed) segmentHadHighSpeed = true
            if (highVoice) segmentHadHighVoice = true
            if (currentSpeedMs > segmentMaxSpeed) segmentMaxSpeed = currentSpeedMs
            if (voiceDb > segmentMaxDb) segmentMaxDb = voiceDb
            return
        }

        val cooldownOk = System.currentTimeMillis() - lastSegmentEndedAt >= SEGMENT_COOLDOWN_MS

        // Start segments as often as cooldown allows (now immediate), recording
        // short per-second clips in the background for later analysis/upload.
        if (cooldownOk) {
            Log.d(TAG, "🎬 Starting new 1-second recording segment (speed=${String.format("%.2f", currentSpeedMs)}ms, voice=${String.format("%.1f", voiceDb)}dB)")
            tryStartSegment()
        }
    }

    private fun buildNotification(): Notification {
        return NotificationCompat.Builder(this, CHANNEL_ID)
            .setContentTitle("Guardian Angel")
            .setContentText("Monitoring speed & voice")
            .setSmallIcon(R.mipmap.ic_launcher)
            .setOngoing(true)
            .build()
    }

    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                CHANNEL_ID,
                "Panic Monitor",
                NotificationManager.IMPORTANCE_LOW
            )
            getSystemService(NotificationManager::class.java)?.createNotificationChannel(channel)
        }
    }

    private fun startLocationUpdates() {
        if (locationUpdatesActive) return
        locationUpdatesActive = true

        val request = LocationRequest.Builder(Priority.PRIORITY_BALANCED_POWER_ACCURACY, 2000L)
            .setMinUpdateIntervalMillis(2000L)
            .build()

        locationCallback = object : LocationCallback() {
            override fun onLocationResult(result: LocationResult) {
                result.lastLocation?.let {
                    updateSpeed(it)
                    saveSpeedToPrefs(currentSpeedMs)
                }
            }
        }

        try {
            fusedClient.requestLocationUpdates(request, locationCallback, mainHandler.looper)
        } catch (e: SecurityException) {
            Log.e(TAG, "Location permission missing: ${e.message}")
            locationUpdatesActive = false
        }
    }

    private fun updateSpeed(loc: Location) {
        val now = System.currentTimeMillis()
        val prev = lastLocation
        var speed = 0.0
        if (prev != null && lastLocationTimeMs > 0) {
            val dt = (now - lastLocationTimeMs) / 1000.0
            if (dt > 0) {
                speed = prev.distanceTo(loc).toDouble() / dt
            }
        } else if (loc.hasSpeed() && loc.speed >= 0) {
            speed = loc.speed.toDouble()
        }
        if (speed > MAX_SPEED_MS) speed = 0.0
        currentSpeedMs = speed
        lastLocation = loc
        lastLocationTimeMs = now
    }

    private fun saveSpeedToPrefs(speed: Double) {
        getSharedPreferences("FlutterSharedPreferences", MODE_PRIVATE)
            .edit()
            .putString("flutter.current_speed", speed.toString())
            .putString(
                "flutter.is_running_fast",
                (speed >= SPEED_THRESHOLD_MS).toString()
            )
            .apply()
    }

    private fun resetSegmentMetrics() {
        val voiceDb = currentVoiceDb()
        segmentHadHighSpeed = currentSpeedMs >= SPEED_THRESHOLD_MS
        segmentHadHighVoice = voiceDb >= SoundForegroundService.VOICE_THRESHOLD_DB
        segmentMaxSpeed = currentSpeedMs
        segmentMaxDb = voiceDb
    }

    private fun tryStartSegment() {
        if (isRecordingSegment.get() || isCameraBinding.get()) {
            Log.d(TAG, "⏸️ Recording already active, skipping")
            return
        }

        // Check camera permission
        if (ContextCompat.checkSelfPermission(this, Manifest.permission.CAMERA)
            != PackageManager.PERMISSION_GRANTED
        ) {
            Log.e(TAG, "❌ CAMERA PERMISSION MISSING — Cannot record video.")
            return
        }

        // Verify Drive token is available BEFORE binding camera
        val driveToken = NativeDriveUploader.getDriveToken(this)
        if (driveToken.isNullOrBlank()) {
            Log.w(TAG, "⚠️ No Drive token available — videos will queue for Flutter backup")
        } else {
            Log.d(TAG, "✅ Drive token available: ${driveToken.take(20)}...")
        }

        // Camera stays bound continuously — bind once, record back-to-back
        if (videoCapture != null) {
            Log.d(TAG, "📷 Camera already bound, starting segment")
            recordThirtySecondSegment()
            return
        }
        if (!isCameraBinding.compareAndSet(false, true)) {
            Log.d(TAG, "⏳ Camera binding already in progress")
            return
        }

        Log.d(TAG, "🔗 Starting camera bind...")
        val future = ProcessCameraProvider.getInstance(this)
        future.addListener({
            try {
                val provider = future.get()
                cameraProvider = provider

                val recorder = Recorder.Builder()
                    .setQualitySelector(QualitySelector.from(Quality.LOWEST))
                    .build()
                videoCapture = VideoCapture.withOutput(recorder)

                provider.unbindAll()
                provider.bindToLifecycle(
                    this,
                    CameraSelector.DEFAULT_BACK_CAMERA,
                    videoCapture!!
                )
                Log.d(TAG, "✅ Camera bound successfully — ready for continuous 1s recording")
                // Give encoder 500ms to warm up before first frame
                mainHandler.postDelayed({
                    Log.d(TAG, "🎥 Starting first segment after camera warmup")
                    recordThirtySecondSegment()
                }, 500)
            } catch (e: Exception) {
                Log.e(TAG, "❌ Camera bind failed: ${e.message}", e)
                e.printStackTrace()
                videoCapture = null
                cameraProvider = null
                isCameraBinding.set(false)
                // Retry after delay
                mainHandler.postDelayed({ tryStartSegment() }, 5000)
            } finally {
                isCameraBinding.set(false)
            }
        }, ContextCompat.getMainExecutor(this))
    }

    private fun recordThirtySecondSegment() {
        val capture = videoCapture ?: run {
            Log.w(TAG, "⚠️ VideoCapture is null, attempting rebind")
            tryStartSegment()
            return
        }
        
        if (!isRecordingSegment.compareAndSet(false, true)) {
            Log.d(TAG, "⏸️ Recording already in progress")
            return
        }

        resetSegmentMetrics()

        // Use external files directory (survives app deletion and system cache cleanup)
        val videoDir = getExternalFilesDir("videos") ?: cacheDir
        if (!videoDir.exists()) {
            videoDir.mkdirs()
            Log.d(TAG, "📁 Created video directory: ${videoDir.absolutePath}")
        }
        
        val file = File(
            videoDir,
            "video_${System.currentTimeMillis()}.mp4"
        )
        val options = FileOutputOptions.Builder(file).build()

        Log.d(TAG, "🎥 Starting 1-second recording to: ${file.absolutePath}")
        Log.d(TAG, "📋 Metrics => speed=${segmentMaxSpeed} db=${segmentMaxDb}")

        try {
            activeRecording = capture.output
                .prepareRecording(this, options)
                .start(ContextCompat.getMainExecutor(this)) { event ->
                    when (event) {
                        is VideoRecordEvent.Start -> {
                            Log.d(TAG, "🔴 Segment recording started, will stop at ${System.currentTimeMillis() + SEGMENT_STOP_DELAY_MS}")
                            getSharedPreferences("FlutterSharedPreferences", MODE_PRIVATE)
                                .edit()
                                .putString(
                                    "flutter.last_panic_video_ms",
                                    System.currentTimeMillis().toString()
                                )
                                .apply()

                            segmentStopRunnable?.let { mainHandler.removeCallbacks(it) }
                            segmentStopRunnable = Runnable {
                                try {
                                    Log.d(TAG, "⏹️ Stopping segment after delay=${SEGMENT_STOP_DELAY_MS}ms")
                                    activeRecording?.stop()
                                } catch (e: Exception) {
                                    Log.e(TAG, "❌ Stop segment failed: ${e.message}")
                                    isRecordingSegment.set(false)
                                    mainHandler.post { releaseCamera() }
                                }
                            }
                            mainHandler.postDelayed(segmentStopRunnable!!, SEGMENT_STOP_DELAY_MS)
                        }
                        is VideoRecordEvent.Finalize -> {
                            Log.d(TAG, "✅ Recording finalized, processing file...")
                            segmentStopRunnable?.let { mainHandler.removeCallbacks(it) }
                            segmentStopRunnable = null
                            isRecordingSegment.set(false)
                            activeRecording = null
                            lastSegmentEndedAt = System.currentTimeMillis()
                            getSharedPreferences("FlutterSharedPreferences", MODE_PRIVATE)
                                .edit()
                                .putString(
                                    "flutter.last_panic_video_ms",
                                    System.currentTimeMillis().toString()
                                )
                                .apply()
                            if (event.hasError()) {
                                Log.e(TAG, "❌ Recording error: ${event.error} — rebinding camera")
                                try { file.delete() } catch (_: Exception) {}
                                // Release and rebind on error so next segment can start fresh
                                mainHandler.post {
                                    releaseCamera()
                                    mainHandler.postDelayed({ tryStartSegment() }, 2000)
                                }
                                return@start
                            }
                            Log.d(TAG, "📹 Video file created: ${file.name} (${file.length()} bytes)")
                            finalizeSegmentAsync(file)
                            // Start next segment immediately — camera stays bound
                            mainHandler.post { 
                                Log.d(TAG, "⏳ Starting next 1-second segment...")
                                recordThirtySecondSegment() 
                            }
                        }
                    }
                }
        } catch (e: Exception) {
            Log.e(TAG, "Record failed: ${e.message}")
            isRecordingSegment.set(false)
            releaseCamera()
        }
    }

    private fun finalizeSegmentAsync(file: File) {
        val hadHighSpeed = segmentHadHighSpeed
        val hadHighVoice = segmentHadHighVoice
        val maxSpeed = segmentMaxSpeed
        val maxDb = segmentMaxDb
        val callThreadAlert = hadHighSpeed && hadHighVoice

        // Check for recent Flutter-detected panic or running motion flags stored
        // by the Dart `AlarmController`. Flutter writes timestamps (ms) into
        // SharedPreferences under keys `flutter.last_panic_ms` and
        // `flutter.last_running_ms`. If a recent panic/running event exists
        // within the segment duration, consider this a panicMovement.
        var panicMovement = false
        try {
            val prefs = getSharedPreferences("FlutterSharedPreferences", MODE_PRIVATE)
            val lastPanicStr = prefs.getString("flutter.last_panic_ms", null)
            val lastRunningStr = prefs.getString("flutter.last_running_ms", null)
            val now = System.currentTimeMillis()
            val lastPanic = lastPanicStr?.toLongOrNull() ?: 0L
            val lastRunning = lastRunningStr?.toLongOrNull() ?: 0L
            val recentWindow = TARGET_UPLOAD_DURATION_MS
            Log.d(TAG, "Prefs lastPanic=$lastPanic lastRunning=$lastRunning now=$now window=$recentWindow")
            if (lastPanic > 0 && now - lastPanic <= recentWindow) panicMovement = true
            if (lastRunning > 0 && now - lastRunning <= recentWindow) panicMovement = true
            Log.d(TAG, "panicMovement computed=$panicMovement")
        } catch (ex: Exception) {
            Log.e(TAG, "Failed reading prefs for panic timestamps: ${ex.message}")
        }

        finalizeExecutor.execute {
            try {
                if (!file.exists()) {
                    Log.e(TAG, "❌ Video file does not exist: ${file.absolutePath}")
                    return@execute
                }
                
                val fileSize = file.length()
                Log.d(TAG, "📹 Video file created: ${file.name} (${fileSize} bytes)")
                
                // For short low-quality videos, even small files are valid.
                // Only reject if file is nearly empty (encoder didn't write frames)
                if (fileSize < 100) {
                    Log.w(TAG, "⚠️ Video file too small (${fileSize} bytes), likely encoder issue")
                    file.delete()
                    return@execute
                }

                val durationMs = getVideoDurationMs(file)
                if (durationMs < TARGET_UPLOAD_DURATION_MS) {
                    Log.w(TAG, "⏱️ Skipping upload: clip duration ${durationMs}ms is below required ${TARGET_UPLOAD_DURATION_MS}ms")
                    try { file.delete() } catch (_: Exception) {}
                    return@execute
                }

                // Analyze this exact 1-second clip for panic.
                val aiThreat = try {
                    TFLiteVideoAnalyzer.detectThreat(this@DetectionForegroundService, file.absolutePath, 0.2f)
                } catch (e: Exception) {
                    Log.e(TAG, "AI panic analysis failed: ${e.message}")
                    false
                }

                val panicDetected = callThreadAlert || panicMovement || aiThreat
                Log.d(TAG, "5s clip panic analysis => aiThreat=$aiThreat speedVoice=$callThreadAlert panicMovement=$panicMovement")

                val uploadedToDrive = NativeDriveUploader.uploadVideo(
                    this@DetectionForegroundService,
                    file
                )

                if (!uploadedToDrive) {
                    Log.e(TAG, "❌ Native upload failed — queueing 5s clip for Flutter retry: ${file.absolutePath}")
                    NativeDriveUploader.queuePendingVideo(this@DetectionForegroundService, file.absolutePath)
                    return@execute
                }

                Log.d(TAG, "✅ Uploaded 5-second video: ${file.name}")

                if (panicDetected) {
                    Log.d(TAG, "🚨 PANIC DETECTED — sending 5s video to Thread API")
                    sendThreadAlert(file, callThreadAlert, panicMovement || aiThreat)
                }

                Log.d(TAG, "📡 Sending onVideoRecorded event to Flutter (5s clip): path=${file.absolutePath}")
                SoundEventBus.sendVideoPath(
                    file.absolutePath,
                    panicDetected,
                    maxSpeed,
                    maxDb,
                    panicDetected,
                    panicMovement || aiThreat
                )

                if (!panicDetected) {
                    try { file.delete() } catch (_: Exception) {}
                }
            } catch (e: Exception) {
                Log.e(TAG, "Finalize failed: ${e.message}")
            }
        }
    }

    private fun sendThreadAlert(file: File, callThreadAlert: Boolean, panicMovement: Boolean) {
        if (!callThreadAlert && !panicMovement) return

        try {
            val token = NativeDriveUploader.getAuthToken(this)
            if (token.isNullOrBlank()) {
                Log.e(TAG, "No auth_token available for thread upload")
                return
            }
            val prefs = getSharedPreferences("FlutterSharedPreferences", MODE_PRIVATE)
            val savedGps = prefs.getString("flutter.saved_gps", null)
                ?: prefs.getString("saved_gps", null)
            var latitude: Double? = null
            var longitude: Double? = null
            if (!savedGps.isNullOrBlank()) {
                try {
                    val gpsJson = JSONObject(savedGps)
                    latitude = gpsJson.optDouble("latitude")
                    longitude = gpsJson.optDouble("longitude")
                } catch (_: Exception) {
                }
            }

            val requestBody = MultipartBody.Builder()
                .setType(MultipartBody.FORM)
                .addFormDataPart("type", "video")
                .addFormDataPart("title", "Auto Video")
                .addFormDataPart(
                    "description",
                    if (latitude != null && longitude != null) {
                        "Background panic video at $latitude,$longitude"
                    } else {
                        "Background panic video"
                    }
                )
                .apply {
                    if (latitude != null && longitude != null) {
                        addFormDataPart("latitude", latitude.toString())
                        addFormDataPart("longitude", longitude.toString())
                    }
                }
                .addFormDataPart(
                    "file",
                    file.name,
                    file.asRequestBody("video/mp4".toMediaType())
                )
                .build()

            val request = Request.Builder()
                .url("https://api.myguardianangel.in/api/v1/child/thread")
                .addHeader("Authorization", "Bearer $token")
                .addHeader("Accept", "application/json")
                .post(requestBody)
                .build()

            val response = httpClient.newCall(request).execute()
            Log.d(TAG, "Thread upload status: ${response.code}")
            response.close()
        } catch (e: Exception) {
            Log.e(TAG, "Thread upload failed: ${e.message}", e)
        }
    }

    private fun getPendingRawClipCount(): Int {
        val prefs = getSharedPreferences("FlutterSharedPreferences", MODE_PRIVATE)
        val existing = prefs.getString("flutter.pending_videos", null)
            ?: prefs.getString("pending_videos", "") ?: ""
        if (existing.isEmpty()) return 0
        return existing.split('|').count { it.isNotEmpty() }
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

    private fun releaseCamera() {
        segmentStopRunnable?.let { mainHandler.removeCallbacks(it) }
        segmentStopRunnable = null
        try {
            activeRecording?.stop()
        } catch (_: Exception) {
        }
        activeRecording = null
        isRecordingSegment.set(false)
        try {
            cameraProvider?.unbindAll()
        } catch (_: Exception) {
        }
        cameraProvider = null
        videoCapture = null
        Log.d(TAG, "Camera released")
    }

    private fun queuePendingVideo(path: String) {
        val prefs = getSharedPreferences("FlutterSharedPreferences", MODE_PRIVATE)
        val existing = prefs.getString("flutter.pending_videos", null)
            ?: prefs.getString("pending_videos", "") ?: ""
        val updated = if (existing.isEmpty()) path else "$existing|$path"
        prefs.edit()
            .putString("flutter.pending_videos", updated)
            .putString("pending_videos", updated)
            .apply()
        Log.d(TAG, "Pending videos updated: $updated")
    }

    // Remove the last N pending clips and delete their files
    private fun removeUsedPendingClips(n: Int) {
        try {
            val prefs = getSharedPreferences("FlutterSharedPreferences", MODE_PRIVATE)
            val existing = prefs.getString("flutter.pending_videos", null)
                ?: prefs.getString("pending_videos", "") ?: ""
            if (existing.isEmpty()) return
            val parts = existing.split('|').filter { it.isNotEmpty() }.toMutableList()
            val removeCount = minOf(n, parts.size)
            val toRemove = parts.takeLast(removeCount)
            for (p in toRemove) {
                try { File(p).delete() } catch (_: Exception) {}
            }
            for (i in 0 until removeCount) parts.removeAt(parts.size - 1)
            val updated = parts.joinToString("|")
            prefs.edit().putString("flutter.pending_videos", updated).putString("pending_videos", updated).apply()
            Log.d(TAG, "Removed $removeCount pending clips; remaining=${parts.size}")
        } catch (e: Exception) {
            Log.e(TAG, "removeUsedPendingClips error: ${e.message}")
        }
    }

    private fun stopMonitoring() {
        monitorTickRunning = false
        mainHandler.removeCallbacks(monitorTick)
        locationUpdatesActive = false
        speedHighStreak = 0
        try {
            if (::locationCallback.isInitialized) {
                fusedClient.removeLocationUpdates(locationCallback)
            }
        } catch (_: Exception) {
        }
        stopAudioLevelMonitor()
        releaseCamera()
        try {
            finalizeExecutor.shutdown()
        } catch (_: Exception) {
        }
    }

    // Stitch the latest `count` raw clips into a single MP4 using MediaExtractor/MediaMuxer
    private fun stitchLatestClips(count: Int): String? {
        try {
            val prefs = getSharedPreferences("FlutterSharedPreferences", MODE_PRIVATE)
            val existing = prefs.getString("flutter.pending_videos", null)
                ?: prefs.getString("pending_videos", "") ?: ""
            if (existing.isEmpty()) return null
            val parts = existing.split('|').filter { it.isNotEmpty() }
            if (parts.size < count) return null
            val inputs = parts.takeLast(count)
            val outFile = File(getExternalFilesDir(null), "stitched_${System.currentTimeMillis()}.mp4")
            val success = concatenateMp4Files(inputs, outFile.absolutePath)
            return if (success) outFile.absolutePath else null
        } catch (e: Exception) {
            Log.e(TAG, "stitchLatestClips failed: ${e.message}")
            return null
        }
    }

    private fun concatenateMp4Files(inputPaths: List<String>, outputPath: String): Boolean {
        try {
            val muxer = MediaMuxer(outputPath, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
            var videoTrackIndex = -1
            var audioTrackIndex = -1
            var started = false
            val buffer = ByteBuffer.allocate(1024 * 1024)
            val bufferInfo = MediaCodec.BufferInfo()
            var globalVideoOffset = 0L
            var globalAudioOffset = 0L

            for (path in inputPaths) {
                val extractor = MediaExtractor()
                extractor.setDataSource(path)
                val trackCount = extractor.trackCount
                val trackMap = mutableMapOf<Int, Int>()

                for (t in 0 until trackCount) {
                    val format = extractor.getTrackFormat(t)
                    val mime = format.getString(MediaFormat.KEY_MIME) ?: ""
                    if (mime.startsWith("video/")) {
                        if (videoTrackIndex == -1) videoTrackIndex = muxer.addTrack(format)
                        trackMap[t] = videoTrackIndex
                    } else if (mime.startsWith("audio/")) {
                        if (audioTrackIndex == -1) audioTrackIndex = muxer.addTrack(format)
                        trackMap[t] = audioTrackIndex
                    }
                }

                if (!started) {
                    muxer.start()
                    started = true
                }

                // copy samples
                for (t in 0 until trackCount) {
                    val outTrack = trackMap[t] ?: continue
                    extractor.selectTrack(t)
                    var lastPts = 0L
                    var sampleSize = extractor.readSampleData(buffer, 0)
                    while (sampleSize >= 0) {
                        bufferInfo.offset = 0
                        bufferInfo.size = sampleSize
                        bufferInfo.flags = extractor.sampleFlags
                        val pts = extractor.sampleTime
                        if (pts >= 0) {
                            val offset = if (outTrack == videoTrackIndex) globalVideoOffset else globalAudioOffset
                            bufferInfo.presentationTimeUs = pts + offset
                            lastPts = pts
                        } else {
                            bufferInfo.presentationTimeUs = 0L
                        }
                        muxer.writeSampleData(outTrack, buffer, bufferInfo)
                        extractor.advance()
                        sampleSize = extractor.readSampleData(buffer, 0)
                    }
                    extractor.unselectTrack(t)

                    // bump global offsets using track duration when available
                    val format = extractor.getTrackFormat(t)
                    if (format.containsKey(MediaFormat.KEY_DURATION)) {
                        val dur = format.getLong(MediaFormat.KEY_DURATION)
                        val mime = format.getString(MediaFormat.KEY_MIME) ?: ""
                        if (mime.startsWith("video/")) globalVideoOffset += dur
                        if (mime.startsWith("audio/")) globalAudioOffset += dur
                    } else {
                        // fallback: use lastPts
                        if (lastPts > 0) {
                            if (outTrack == videoTrackIndex) globalVideoOffset += lastPts
                            if (outTrack == audioTrackIndex) globalAudioOffset += lastPts
                        }
                    }
                }

                extractor.release()
            }

            if (started) {
                muxer.stop()
                muxer.release()
            }
            Log.d(TAG, "Concatenation complete: $outputPath")
            return true
        } catch (e: Exception) {
            Log.e(TAG, "concatenateMp4Files error: ${e.message}")
            return false
        }
    }

    override fun onDestroy() {
        stopMonitoring()
        isServiceRunning = false
        if (serviceInstance == this) serviceInstance = null
        super.onDestroy()
    }

    override fun onTaskRemoved(rootIntent: Intent?) {
        super.onTaskRemoved(rootIntent)
        val prefs = getSharedPreferences("FlutterSharedPreferences", MODE_PRIVATE)
        val keepRunning = prefs.getString("flutter.gps_on", "false") == "true"
        if (!keepRunning) return

        val restartIntent = Intent(applicationContext, DetectionForegroundService::class.java).apply {
            action = ACTION_START
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            startForegroundService(restartIntent)
        } else {
            startService(restartIntent)
        }
    }
}
