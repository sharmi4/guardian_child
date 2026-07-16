package com.example.sound_analysis_app

import android.app.*
import android.content.Intent
import android.os.*
import androidx.core.app.NotificationCompat
import com.google.android.gms.location.*
import okhttp3.*
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.RequestBody.Companion.toRequestBody
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.*
import java.util.concurrent.Executors

class LocationForegroundService : Service() {

    private lateinit var fusedClient: FusedLocationProviderClient
    private lateinit var callback: LocationCallback
    private val executor = Executors.newSingleThreadExecutor()
    private val client = OkHttpClient()

    override fun onCreate() {
        super.onCreate()
        createChannel()
        startForeground(1003, notification())

        fusedClient = LocationServices.getFusedLocationProviderClient(this)
        startBackgroundVideoRecording()

        val request = LocationRequest.Builder(
            Priority.PRIORITY_HIGH_ACCURACY,
            15000
        ).build()

        callback = object : LocationCallback() {
            override fun onLocationResult(result: LocationResult) {
                result.lastLocation?.let {
                    executor.execute {
                        uploadToDrive(it.latitude, it.longitude)
                    }
                }
            }
        }

        fusedClient.requestLocationUpdates(
            request,
            callback,
            Looper.getMainLooper()
        )
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        return START_STICKY
    }

    private fun uploadToDrive(lat: Double, lng: Double) {
        try {
            val prefs = getSharedPreferences(
                "FlutterSharedPreferences",
                MODE_PRIVATE
            )

            val gpsJson = JSONObject().apply {
                put("latitude", lat)
                put("longitude", lng)
                put("time", System.currentTimeMillis())
            }.toString()

            prefs.edit()
                .putString("saved_gps", gpsJson)
                .putString("flutter.saved_gps", gpsJson)
                .apply()

            val tokenJson = prefs.getString("flutter.drive_token", null)
            val fileId = prefs.getString("flutter.drive_file_id", null)
            if (tokenJson == null) {
                android.util.Log.e("LocationService", "No drive_token in prefs")
                return
            }
            if (fileId == null) {
                android.util.Log.e("LocationService", "No drive_file_id in prefs")
                return
            }

            val token = JSONObject(tokenJson).getString("Authorization")

            // Always write a test string for debugging
            val testContent = "TEST WRITE SUCCESS\n"
            android.util.Log.d("LocationService", "Uploading test content: [$testContent]")

            val putRequest = Request.Builder()
                .url("https://www.googleapis.com/upload/drive/v3/files/$fileId?uploadType=media")
                .addHeader("Authorization", token)
                .put(
                    testContent.toRequestBody("text/plain".toMediaType())
                )
                .build()
            val putResponse = client.newCall(putRequest).execute()
            android.util.Log.d("LocationService", "PUT response code: ${putResponse.code}")
            if (!putResponse.isSuccessful) {
                android.util.Log.e("LocationService", "PUT failed: ${putResponse.body?.string()}")
            }

        } catch (e: Exception) {
            android.util.Log.e("LocationService", "Exception: ${e.message}", e)
        }
    }

    private fun notification(): Notification =
        NotificationCompat.Builder(this, "gps_channel")
            .setContentTitle("Guardian Angel")
            .setContentText("GPS tracking running")
            .setSmallIcon(R.mipmap.ic_launcher)
            .build()

    private fun createChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                "gps_channel",
                "GPS",
                NotificationManager.IMPORTANCE_LOW
            )
            getSystemService(NotificationManager::class.java)
                .createNotificationChannel(channel)
        }
    }

    override fun onDestroy() {
        fusedClient.removeLocationUpdates(callback)
        stopBackgroundVideoRecording()
        executor.shutdown()
        super.onDestroy()
    }

    override fun onTaskRemoved(rootIntent: Intent?) {
        super.onTaskRemoved(rootIntent)
        val prefs = getSharedPreferences("FlutterSharedPreferences", MODE_PRIVATE)
        val gpsOn = prefs.getString("flutter.gps_on", "false") == "true"
        if (!gpsOn) return

        val restartIntent = Intent(applicationContext, LocationForegroundService::class.java)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            startForegroundService(restartIntent)
        } else {
            startService(restartIntent)
        }
    }

    override fun onBind(intent: Intent?) = null

    private fun startBackgroundVideoRecording() {
        val intent = Intent(this, DetectionForegroundService::class.java).apply {
            action = DetectionForegroundService.ACTION_START
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            startForegroundService(intent)
        } else {
            startService(intent)
        }
    }

    private fun stopBackgroundVideoRecording() {
        val intent = Intent(this, DetectionForegroundService::class.java).apply {
            action = DetectionForegroundService.ACTION_STOP
        }
        startService(intent)
    }
}
