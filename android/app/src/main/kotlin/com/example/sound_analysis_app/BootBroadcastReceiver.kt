package com.example.sound_analysis_app

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import android.util.Log

class BootBroadcastReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != Intent.ACTION_BOOT_COMPLETED) return

        Log.d("BootBroadcastReceiver", "Boot completed — restoring background monitors")

        val prefs = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
        val gpsOn = prefs.getString("flutter.gps_on", "false") == "true"

        if (gpsOn) {
            startNativeGpsService(context)
        }

        // Sound monitor is started from Flutter after login to avoid boot-time service pile-up
    }

    private fun startNativeGpsService(context: Context) {
        val intent = Intent(context, LocationForegroundService::class.java)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            context.startForegroundService(intent)
        } else {
            context.startService(intent)
        }
    }

}
