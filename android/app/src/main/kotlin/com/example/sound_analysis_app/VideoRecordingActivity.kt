package com.example.sound_analysis_app

import android.Manifest
import android.content.pm.PackageManager
import android.os.Bundle
import android.util.Log
import androidx.appcompat.app.AppCompatActivity
import androidx.camera.core.*
import androidx.camera.lifecycle.ProcessCameraProvider
import androidx.camera.video.*
import androidx.camera.view.PreviewView
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import java.io.File

class VideoRecordingActivity : AppCompatActivity() {

    private val TAG = "VideoRecordingActivity"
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

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)

        preview = PreviewView(this)
        setContentView(preview)
        // Keep activity visible / screen on while recording to reduce system backgrounding
        window.addFlags(android.view.WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        try {
            setTurnScreenOn(true)
            setShowWhenLocked(true)
        } catch (_: Exception) {}
        if (allPermissionsGranted()) {
            startCamera()
        } else {
            ActivityCompat.requestPermissions(this, REQUIRED_PERMISSIONS, REQUEST_PERMISSIONS)
        }
    }

    private fun allPermissionsGranted(): Boolean {
        for (perm in REQUIRED_PERMISSIONS) {
            if (ContextCompat.checkSelfPermission(this, perm) != PackageManager.PERMISSION_GRANTED) {
                return false
            }
        }
        return true
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == REQUEST_PERMISSIONS) {
            if (grantResults.isNotEmpty() && grantResults.all { it == PackageManager.PERMISSION_GRANTED }) {
                startCamera()
            } else {
                Log.e(TAG, "Required permissions not granted, closing activity")
                finish()
            }
        }
    }

    private fun startCamera() {
        try {
            val future = ProcessCameraProvider.getInstance(this)
            future.addListener({
                try {
                    val provider = future.get()

                    val previewUse = Preview.Builder().build().apply {
                        setSurfaceProvider(preview.surfaceProvider)
                    }

                    val recorder = Recorder.Builder()
                        .setQualitySelector(QualitySelector.from(Quality.SD))
                        .build()

                    capture = VideoCapture.withOutput(recorder)

                    // Add ImageAnalysis-style periodic sampling using PreviewView bitmap (simpler than ImageProxy conversions)
                    // We'll sample the preview bitmap periodically while recording.

                    provider.unbindAll()
                    provider.bindToLifecycle(
                        this,
                        CameraSelector.DEFAULT_BACK_CAMERA,
                        previewUse,
                        capture
                    )

                    record()
                } catch (e: Exception) {
                    Log.e(TAG, "Camera provider bind failed: ${e.message}")
                    e.printStackTrace()
                    finish()
                }
            }, ContextCompat.getMainExecutor(this))
        } catch (e: Exception) {
            Log.e(TAG, "startCamera exception: ${e.message}")
            e.printStackTrace()
            finish()
        }
    }

    private fun record() {
        val file = File(
            getExternalFilesDir(null),
            "video_${System.currentTimeMillis()}.mp4"
        )

        val options = FileOutputOptions.Builder(file).build()

        // Prepare periodic analyzer but start it only after we receive VideoRecordEvent.Start
        val analyzerHandler = android.os.Handler(android.os.Looper.getMainLooper())
        val runnable = object : Runnable {
            override fun run() {
                try {
                    if (!recordingActive || recording == null) {
                        periodicAnalyzerRunning = false
                        return
                    }

                    val bmp = preview.bitmap
                    if (bmp != null && !analysisRunning) {
                        analysisRunning = true
                        Thread {
                            try {
                                val detected = TFLiteVideoAnalyzer.detectBitmap(this@VideoRecordingActivity, bmp)
                                Log.d(TAG, "Periodic detect result: $detected")
                                if (detected) {
                                    try {
                                        recording?.stop()
                                    } catch (e: Exception) {
                                        Log.w(TAG, "Failed to stop recording on detection: ${e.message}")
                                    }
                                }
                            } catch (e: Exception) {
                                Log.e(TAG, "Periodic detection error: ${e.message}")
                            } finally {
                                analysisRunning = false
                            }
                        }.start()
                    }
                } catch (e: Exception) {
                    Log.w(TAG, "Analyzer loop error: ${e.message}")
                } finally {
                    if (periodicAnalyzerRunning) analyzerHandler.postDelayed(this, 1000)
                }
            }
        }

        try {
            recording = capture.output
                .prepareRecording(this, options)
                .withAudioEnabled()
                .start(ContextCompat.getMainExecutor(this)) { event ->
                    if (event is VideoRecordEvent.Start) {
                        Log.d(TAG, "Recording START event")
                        recordingActive = true
                        if (!periodicAnalyzerRunning) {
                            periodicAnalyzerRunning = true
                            analyzerHandler.postDelayed(runnable, 500)
                        }
                    } else if (event is VideoRecordEvent.Finalize && !event.hasError()) {
                        // stop analyzer
                        recordingActive = false
                        periodicAnalyzerRunning = false
                        analyzerHandler.removeCallbacksAndMessages(null)

                        // Run threat detection on a background thread and only queue/send if detected
                        Thread {
                            try {
                                Log.d(TAG, "Analyzing recorded video for threats: ${file.absolutePath}")
                                val detected = TFLiteVideoAnalyzer.detectThreat(this@VideoRecordingActivity, file.absolutePath)
                                Log.d(TAG, "Threat detection result: $detected")

                                if (detected) {
                                    try {
                                        // Write into Flutter's SharedPreferences so Dart's SharedPreferences can read it
                                        val prefs = getSharedPreferences("FlutterSharedPreferences", MODE_PRIVATE)
                                        val existing = prefs.getString("pending_videos", "") ?: ""
                                        val updated = if (existing.isEmpty()) file.absolutePath else existing + "|" + file.absolutePath
                                        prefs.edit().putString("pending_videos", updated).apply()
                                        Log.d(TAG, "Queued video for upload (FlutterSharedPreferences): ${file.absolutePath}")
                                    } catch (e: Exception) {
                                        Log.w(TAG, "Failed to queue pending video: ${e.message}")
                                    }

                                    // Notify Flutter if available
                                    SoundEventBus.sendVideoPath(file.absolutePath)
                                } else {
                                    // No threat detected; delete to save space
                                    try {
                                        if (file.exists()) {
                                            file.delete()
                                            Log.d(TAG, "Deleted non-threat video: ${file.absolutePath}")
                                        }
                                    } catch (e: Exception) {
                                        Log.w(TAG, "Failed to delete non-threat video: ${e.message}")
                                    }
                                }
                            } catch (e: Exception) {
                                Log.e(TAG, "Error during threat analysis: ${e.message}")
                            } finally {
                                runOnUiThread { finish() }
                            }
                        }.start()
                    } else if (event is VideoRecordEvent.Finalize && event.hasError()) {
                        Log.e(TAG, "Video finalize error: ${event.error}")
                        // stop analyzer
                        recordingActive = false
                        periodicAnalyzerRunning = false
                        analyzerHandler.removeCallbacksAndMessages(null)
                        // Queue the file for upload even if finalize reports an error
                        try {
                            val prefs = getSharedPreferences("FlutterSharedPreferences", MODE_PRIVATE)
                            val existing = prefs.getString("pending_videos", "") ?: ""
                            val updated = if (existing.isEmpty()) file.absolutePath else existing + "|" + file.absolutePath
                            prefs.edit().putString("pending_videos", updated).apply()
                            Log.d(TAG, "Queued video after finalize error: ${file.absolutePath}")
                        } catch (e: Exception) {
                            Log.w(TAG, "Failed to queue video after finalize error: ${e.message}")
                        }

                        try {
                            SoundEventBus.sendVideoPath(file.absolutePath)
                        } catch (e: Exception) {
                            Log.w(TAG, "Failed to notify Flutter after finalize error: ${e.message}")
                        }

                        // Don't finish immediately; allow the system a moment to stabilize and avoid
                        // rapid activity restarts/closures on some devices. Finish after a short delay.
                        preview.postDelayed({
                            try { finish() } catch (_: Exception) {}
                        }, 3000)
                    }
                }
        } catch (e: Exception) {
            Log.e(TAG, "recording start failed: ${e.message}")
            e.printStackTrace()
            finish()
        }

        // Stop recording automatically after 10 seconds to match service behavior
        preview.postDelayed({ recording?.stop() }, 10_000)

        // We'll set periodicAnalyzerRunning = true and post the first run once we get the Start event
    }
}
