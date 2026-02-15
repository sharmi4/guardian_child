package com.example.sound_analysis_app

import android.content.Context
import android.net.Uri
import com.google.android.gms.auth.api.signin.GoogleSignIn
import com.google.android.gms.auth.api.signin.GoogleSignInAccount
import com.google.android.gms.auth.api.signin.GoogleSignInOptions
import com.google.android.gms.tasks.Tasks
import com.google.api.client.extensions.android.http.AndroidHttp
import com.google.api.client.googleapis.auth.oauth2.GoogleCredential
import com.google.api.client.json.gson.GsonFactory
import com.google.api.client.http.InputStreamContent
import com.google.api.services.drive.Drive
import com.google.api.services.drive.model.File
import java.io.FileInputStream
import java.util.Collections

object DriveUploader {

    private const val DRIVE_SCOPE = "https://www.googleapis.com/auth/drive.file"

    fun uploadJson(context: Context, filePath: String) {
        try {
            // 1️⃣ Get signed-in Google account
            val account: GoogleSignInAccount =
                GoogleSignIn.getLastSignedInAccount(context)
                    ?: throw IllegalStateException("User not signed in")

            // 2️⃣ Create credential from ID token
            val credential = GoogleCredential().setAccessToken(
                Tasks.await(account.serverAuthCodeTask(context))
            )

            // 3️⃣ Build Drive client
            val drive = Drive.Builder(
                AndroidHttp.newCompatibleTransport(),
                GsonFactory.getDefaultInstance(),
                credential
            )
                .setApplicationName("Guardian Angel")
                .build()

            // 4️⃣ File metadata
            val metadata = File().apply {
                name = "gps_${System.currentTimeMillis()}.json"
            }

            // 5️⃣ File content
            val mediaContent = InputStreamContent(
                "application/json",
                FileInputStream(filePath)
            )

            // 6️⃣ Upload
            drive.files()
                .create(metadata, mediaContent)
                .setFields("id")
                .execute()

        } catch (e: Exception) {
            e.printStackTrace()
        }
    }
}
