package com.example.sound_analysis_app

import android.content.Context
import android.content.SharedPreferences
import android.util.Log
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.asRequestBody
import okhttp3.RequestBody.Companion.toRequestBody
import org.json.JSONObject
import java.io.File
import java.util.concurrent.TimeUnit

/** Reads Flutter SharedPreferences + uploads files to Google Drive from native services. */
object NativeDriveUploader {
    private const val TAG = "NativeDriveUploader"
    private val client = OkHttpClient.Builder()
        .connectTimeout(60, TimeUnit.SECONDS)
        .readTimeout(120, TimeUnit.SECONDS)
        .writeTimeout(120, TimeUnit.SECONDS)
        .build()

    fun getDriveToken(context: Context): String? {
        val prefs = flutterPrefs(context)
        return prefs.getString("flutter.drive_token", null)
            ?: prefs.getString("drive_token", null)
    }

    fun getAuthToken(context: Context): String? {
        val prefs = flutterPrefs(context)
        return prefs.getString("flutter.auth_token", null)
            ?: prefs.getString("auth_token", null)
    }

    private fun flutterPrefs(context: Context): SharedPreferences {
        return context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
    }

    /**
     * Two-step Drive upload (more reliable than hand-built multipart):
     * 1) uploadType=media  2) PATCH name/mimeType
     */
    fun uploadVideo(context: Context, file: File): Boolean {
        val token = getDriveToken(context)
        Log.d(TAG, "📋 Checking Drive token...")
        if (token.isNullOrBlank()) {
            Log.e(TAG, "❌ NO DRIVE TOKEN — Video cannot be uploaded. Sign in and enable GPS.")
            Log.d(TAG, "Token debug: token=$token")
            return false
        }
        
        Log.d(TAG, "✅ Drive token found: ${token.take(20)}...")
        
        if (!file.exists()) {
            Log.e(TAG, "❌ Video file does not exist: ${file.absolutePath}")
            return false
        }
        
        val fileSize = file.length()
        Log.d(TAG, "📹 Attempting Drive upload: ${file.name} (${fileSize} bytes)")
        
        // Even very small 1-second clips are valid; encoder may produce minimal data
        if (fileSize < 100) {
            Log.w(TAG, "⚠️ Video file very small (${fileSize} bytes), may fail upload")
        }

        return try {
            val mediaRequest = Request.Builder()
                .url("https://www.googleapis.com/upload/drive/v3/files?uploadType=media")
                .addHeader("Authorization", "Bearer $token")
                .addHeader("Content-Type", "video/mp4")
                .post(file.asRequestBody("video/mp4".toMediaType()))
                .build()

            Log.d(TAG, "📤 Uploading to Drive...")
            val mediaResponse = client.newCall(mediaRequest).execute()
            val mediaBody = mediaResponse.body?.string()
            Log.d(TAG, "📡 Drive media upload response: code=${mediaResponse.code} body=$mediaBody")

            if (!mediaResponse.isSuccessful || mediaBody.isNullOrBlank()) {
                Log.e(TAG, "❌ Drive media upload failed: code=${mediaResponse.code}")
                mediaResponse.close()
                return false
            }

            val fileId = JSONObject(mediaBody).optString("id", "")
            if (fileId.isEmpty()) {
                Log.e(TAG, "❌ No file ID in Drive response")
                mediaResponse.close()
                return false
            }
            mediaResponse.close()

            Log.d(TAG, "✅ File uploaded, fileId=$fileId")

            val metadata = JSONObject()
                .put("name", file.name)
                .put("mimeType", "video/mp4")

            val patchRequest = Request.Builder()
                .url("https://www.googleapis.com/drive/v3/files/$fileId")
                .addHeader("Authorization", "Bearer $token")
                .addHeader("Content-Type", "application/json")
                .patch(metadata.toString().toRequestBody("application/json".toMediaType()))
                .build()

            val patchResponse = client.newCall(patchRequest).execute()
            Log.d(TAG, "📝 Drive metadata patch: code=${patchResponse.code}")
            val ok = patchResponse.isSuccessful
            patchResponse.close()
            
            if (ok) {
                Log.d(TAG, "✅ Video successfully uploaded to Drive: ${file.name}")
            } else {
                Log.e(TAG, "❌ Drive metadata patch failed")
            }
            ok
        } catch (e: Exception) {
            Log.e(TAG, "Drive upload failed: ${e.message}", e)
            false
        }
    }

    fun queuePendingVideo(context: Context, path: String) {
        val prefs = flutterPrefs(context)
        val existing = prefs.getString("flutter.pending_videos", null)
            ?: prefs.getString("pending_videos", "") ?: ""
        val updated = if (existing.isEmpty()) path else "$existing|$path"
        prefs.edit()
            .putString("flutter.pending_videos", updated)
            .putString("pending_videos", updated)
            .apply()
        Log.d(TAG, "Queued for Flutter retry: $path")
    }
}
