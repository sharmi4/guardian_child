package com.example.sound_analysis_app

import android.content.Intent
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {

    private val CHANNEL = "sound_monitor"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        val channel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            CHANNEL
        )

        SoundEventBus.channel = channel
        SoundEventBus.appContext = applicationContext

        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "startSoundService" -> {
                    val intent = Intent(this, SoundForegroundService::class.java)
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O)
                        startForegroundService(intent)
                    else
                        startService(intent)
                    result.success(null)
                }

                "stopSoundService" -> {
                    stopService(Intent(this, SoundForegroundService::class.java))
                    result.success(null)
                }

                else -> result.notImplemented()
            }
        }
    }
}
