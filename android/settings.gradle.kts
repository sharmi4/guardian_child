pluginManagement {
    val flutterSdkPath = run {
        val properties = java.util.Properties()
        file("local.properties").inputStream().use { properties.load(it) }
        properties.getProperty("flutter.sdk")
            ?: error("flutter.sdk not set in local.properties")
    }

    includeBuild("$flutterSdkPath/packages/flutter_tools/gradle")

    repositories {
        google()
        mavenCentral()
        gradlePluginPortal()
    }
}

/**
 * 🔴 THIS BLOCK IS REQUIRED
 * Without this, Google & Flutter deps will NOT resolve
 */
dependencyResolutionManagement {

    // ✅ DO NOT FAIL on plugin repos (Flutter needs them)
    repositoriesMode.set(RepositoriesMode.PREFER_SETTINGS)

    repositories {
        // Google Play Services (play-services-auth, location, etc.)
        google()

        // Standard Java/Kotlin deps
        mavenCentral()

        // Flutter engine artifacts (io.flutter:*)
        maven { url = uri("https://storage.googleapis.com/download.flutter.io") }

        // flutter_sound_core lives here
        maven { url = uri("https://jitpack.io") }
    }
}

plugins {
    id("dev.flutter.flutter-plugin-loader") version "1.0.0"
    id("com.android.application") version "8.7.0" apply false
    id("org.jetbrains.kotlin.android") version "2.2.0" apply false
}

include(":app")
