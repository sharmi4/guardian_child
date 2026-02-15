package com.example.sound_analysis_app

import android.app.*
import android.content.Intent
import android.os.*
import androidx.core.app.NotificationCompat
import com.google.android.gms.location.*
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.text.SimpleDateFormat
import java.util.*

class LocationForegroundService : Service() {

    private lateinit var fusedLocationClient: FusedLocationProviderClient
    private lateinit var locationCallback: LocationCallback

    private lateinit var flutterEngine: FlutterEngine
    private lateinit var methodChannel: MethodChannel

    override fun onCreate() {
        super.onCreate()
        createNotificationChannel()

        // 🔹 Start foreground
        startForeground(
            NOTIFICATION_ID,
            NotificationCompat.Builder(this, CHANNEL_ID)
                .setContentTitle("Guardian Angel")
                .setContentText("Tracking GPS location")
                .setSmallIcon(R.mipmap.ic_launcher)
                .setOngoing(true)
                .build()
        )

        // 🔹 Flutter engine for MethodChannel
        flutterEngine = FlutterEngine(this)
        flutterEngine.dartExecutor.executeDartEntrypoint(
            DartExecutor.DartEntrypoint.createDefault()
        )

        methodChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "guardian_channel"
        )

        fusedLocationClient =
            LocationServices.getFusedLocationProviderClient(this)

        val locationRequest = LocationRequest.Builder(
            Priority.PRIORITY_HIGH_ACCURACY,
            15000L
        ).build()

        locationCallback = object : LocationCallback() {
            override fun onLocationResult(result: LocationResult) {
                result.lastLocation?.let {
                    saveAndNotifyFlutter(it.latitude, it.longitude)
                }
            }
        }

        fusedLocationClient.requestLocationUpdates(
            locationRequest,
            locationCallback,
            Looper.getMainLooper()
        )
    }

    private fun saveAndNotifyFlutter(lat: Double, lng: Double) {
        val file = File(filesDir, "gps_log.json")

        val time = SimpleDateFormat(
            "yyyy-MM-dd HH:mm:ss",
            Locale.US
        ).format(Date())

        file.appendText(
            """{"lat":$lat,"lng":$lng,"time":"$time"}\n"""
        )

        // ✅ Send file path to Flutter
        methodChannel.invokeMethod(
            "onGpsFileReady",
            file.absolutePath
        )
    }

    override fun onDestroy() {
        fusedLocationClient.removeLocationUpdates(locationCallback)
        flutterEngine.destroy()
        super.onDestroy()
    }

    override fun onBind(intent: Intent?): IBinder? = null

    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                CHANNEL_ID,
                "Location Service",
                NotificationManager.IMPORTANCE_LOW
            )
            getSystemService(NotificationManager::class.java)
                .createNotificationChannel(channel)
        }
    }

    companion object {
        const val CHANNEL_ID = "guardian_location_channel"
        const val NOTIFICATION_ID = 1001
    }
}
