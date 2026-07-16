plugins {
    id("com.android.application")
    id("kotlin-android")
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.example.sound_analysis_app"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = "29.0.13113456"

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_11
        targetCompatibility = JavaVersion.VERSION_11
        isCoreLibraryDesugaringEnabled = true
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_11.toString()
    }

    packaging {
        resources {
            excludes += "META-INF/DEPENDENCIES"
        }
    }

    defaultConfig {
        applicationId = "com.example.sound_analysis_app"
        minSdk = 24
        targetSdk = 33
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("debug")
        }
    }
}

flutter {
    source = "../.."
}

dependencies {

    // ================= DESUGARING =================
    coreLibraryDesugaring(
        "com.android.tools:desugar_jdk_libs:2.1.4"
    )

    // ================= CAMERA X (ALL SAME VERSION) =================
    val cameraxVersion = "1.3.3"

    implementation("androidx.camera:camera-core:$cameraxVersion")
    implementation("androidx.camera:camera-camera2:$cameraxVersion")
    implementation("androidx.camera:camera-lifecycle:$cameraxVersion")
    implementation("androidx.camera:camera-video:$cameraxVersion")
    implementation("androidx.camera:camera-view:$cameraxVersion")

    // ================= REQUIRED FOR CAMERAX =================
    // 🔴 THIS FIXES ListenableFuture, addListener, preview issues
    implementation("com.google.guava:guava:31.1-android")

    // ================= ANDROID SUPPORT =================
    implementation("androidx.appcompat:appcompat:1.6.1")
    implementation("androidx.lifecycle:lifecycle-runtime-ktx:2.8.4")
    implementation("androidx.lifecycle:lifecycle-service:2.8.4")
    // TensorFlow Lite for on-device model inference
    // Updated to a newer runtime to support newer model op versions (e.g. FULLY_CONNECTED v12)
    implementation("org.tensorflow:tensorflow-lite:2.12.0")

    // Google Play Services - Location (required for fused location APIs)
    implementation("com.google.android.gms:play-services-location:21.0.1")
    implementation("com.google.api-client:google-api-client-android:1.34.0")
    implementation("com.google.http-client:google-http-client-gson:1.43.3")
    implementation("com.google.apis:google-api-services-drive:v3-rev20230822-2.0.0")
    implementation ("com.google.android.gms:play-services-auth:20.7.0")
    implementation ("com.google.api-client:google-api-client-android:1.34.0")
    implementation ("com.google.android.gms:play-services-location:21.0.1")

    implementation ("com.squareup.okhttp3:okhttp:4.12.0")

}
