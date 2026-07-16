package com.example.sound_analysis_app

import android.content.Intent
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {

    private val SOUND_CHANNEL = "sound_monitor"
    private val GPS_CHANNEL = "gps_service"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        // 🔊 SOUND SERVICE CHANNEL
        val soundChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            SOUND_CHANNEL
        )

        SoundEventBus.channel = soundChannel
        SoundEventBus.appContext = applicationContext

        soundChannel.setMethodCallHandler { call, result ->
            when (call.method) {
                "startSoundService" -> {
                    val intent =
                        Intent(this, SoundForegroundService::class.java)

                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O)
                        startForegroundService(intent)
                    else
                        startService(intent)

                    result.success(null)
                }

                "stopSoundService" -> {
                    stopService(
                        Intent(this, SoundForegroundService::class.java)
                    )
                    result.success(null)
                }

                else -> result.notImplemented()
            }
        }

        // 📍 GPS SERVICE CHANNEL
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            GPS_CHANNEL
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "startGps" -> {
                    val intent = Intent(
                        this,
                        DetectionForegroundService::class.java
                    ).apply {
                        action = DetectionForegroundService.ACTION_START
                    }

                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O)
                        startForegroundService(intent)
                    else
                        startService(intent)

                    result.success(null)
                }

                "stopGps" -> {
                    val intent = Intent(
                        this,
                        DetectionForegroundService::class.java
                    ).apply {
                        action = DetectionForegroundService.ACTION_STOP
                    }

                    startService(intent)
                    result.success(null)
                }

                else -> result.notImplemented()
            }
        }

        // 🎥 BACKGROUND VIDEO SERVICE CHANNEL
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "background_video"
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "startBackgroundVideo" -> {
                    val intent = Intent(this, BackgroundVideoService::class.java).apply {
                        action = BackgroundVideoService.ACTION_START
                    }
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                        startForegroundService(intent)
                    } else {
                        startService(intent)
                    }
                    result.success(null)
                }
                "stopBackgroundVideo" -> {
                    val intent = Intent(this, BackgroundVideoService::class.java).apply {
                        action = BackgroundVideoService.ACTION_STOP
                    }
                    startService(intent)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }

        // 🚨 PANIC MONITOR (GPS speed + 1s video + movement detection)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "panic_monitor"
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "startPanicMonitor" -> {
                    val intent = Intent(
                        this,
                        DetectionForegroundService::class.java
                    ).apply {
                        action = DetectionForegroundService.ACTION_START
                    }
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                        startForegroundService(intent)
                    } else {
                        startService(intent)
                    }
                    result.success(null)
                }
                "stopPanicMonitor" -> {
                    val intent = Intent(
                        this,
                        DetectionForegroundService::class.java
                    ).apply {
                        action = DetectionForegroundService.ACTION_STOP
                    }
                    startService(intent)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }
}
