package com.example.sound_analysis_app

import android.content.Context
import android.content.Intent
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

    fun sendVideoPath(path: String) {
        Handler(Looper.getMainLooper()).post {
            channel?.invokeMethod("onVideoRecorded", mapOf("path" to path))
        }
    }

    fun startVideoRecording() {
        val intent = Intent(appContext, VideoRecordingActivity::class.java)
        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        appContext.startActivity(intent)
    }
}
