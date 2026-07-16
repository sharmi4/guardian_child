package com.example.sound_analysis_app

import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.MethodChannel

object SoundEventBus {
    lateinit var appContext: Context
    var channel: MethodChannel? = null

    fun sendSound(path: String, db: Double) {
        Handler(Looper.getMainLooper()).post {
            channel?.invokeMethod("onSoundDetected", mapOf("path" to path, "db" to db))
        }
    }

    fun sendVideoPath(
        path: String,
        threatDetected: Boolean = false,
        speedMs: Double = 0.0,
        db: Double = 0.0,
        callThreadAlert: Boolean = false,
        panicMovement: Boolean = false
    ) {
        Handler(Looper.getMainLooper()).post {
            channel?.invokeMethod(
                "onVideoRecorded",
                mapOf(
                    "path" to path,
                    "threatDetected" to threatDetected,
                    "panicMovement" to panicMovement,
                    "speed" to speedMs,
                    "db" to db,
                    "callThreadAlert" to callThreadAlert
                )
            )
        }
    }

    fun startVideoRecording() {
        val intent = Intent(appContext, BackgroundVideoService::class.java).apply {
            action = BackgroundVideoService.ACTION_START
        }

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            appContext.startForegroundService(intent)
        } else {
            appContext.startService(intent)
        }
    }
}
