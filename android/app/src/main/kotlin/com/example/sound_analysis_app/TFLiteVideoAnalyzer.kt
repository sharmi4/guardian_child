package com.example.sound_analysis_app

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.media.MediaMetadataRetriever
import android.util.Log
import org.tensorflow.lite.Interpreter
import java.io.FileInputStream
import java.io.IOException
import java.lang.Exception
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.nio.MappedByteBuffer
import java.nio.channels.FileChannel

object TFLiteVideoAnalyzer {
    private const val TAG = "TFLiteVideoAnalyzer"
    private const val IMAGE_SIZE = 224
    private const val NUM_BYTES_PER_CHANNEL = 4 // float

    private fun loadModelFile(context: Context, assetPath: String): MappedByteBuffer? {
        val candidates = listOf(
            assetPath,
            assetPath.removePrefix("flutter_assets/"),
            assetPath.removePrefix("flutter_assets/").removePrefix("/") ,
            assetPath.removePrefix("/")
        ).distinct()

        for (p in candidates) {
            try {
                Log.d(TAG, "Trying model asset: $p")
                val afd = context.assets.openFd(p)
                return FileInputStream(afd.fileDescriptor).channel.map(
                    FileChannel.MapMode.READ_ONLY,
                    afd.startOffset,
                    afd.length
                )
            } catch (e: IOException) {
                Log.w(TAG, "Model asset not found at: $p")
            } catch (e: Exception) {
                Log.e(TAG, "Failed to load model at: $p", e)
            }
        }

        Log.e(TAG, "All model load attempts failed for: $assetPath")
        return null
    }

    private fun bitmapToByteBuffer(bitmap: Bitmap): ByteBuffer {
        val byteBuffer = ByteBuffer.allocateDirect(IMAGE_SIZE * IMAGE_SIZE * 3 * NUM_BYTES_PER_CHANNEL)
        byteBuffer.order(ByteOrder.nativeOrder())

        val intValues = IntArray(IMAGE_SIZE * IMAGE_SIZE)
        bitmap.getPixels(intValues, 0, IMAGE_SIZE, 0, 0, IMAGE_SIZE, IMAGE_SIZE)

        var pixel = 0
        for (i in 0 until IMAGE_SIZE) {
            for (j in 0 until IMAGE_SIZE) {
                val value = intValues[pixel++] // ARGB
                val r = ((value shr 16) and 0xFF).toFloat() / 255.0f
                val g = ((value shr 8) and 0xFF).toFloat() / 255.0f
                val b = (value and 0xFF).toFloat() / 255.0f
                byteBuffer.putFloat(r)
                byteBuffer.putFloat(g)
                byteBuffer.putFloat(b)
            }
        }
        byteBuffer.rewind()
        return byteBuffer
    }

    // Analyze a few frames from the video; returns true if either model reports a score above threshold
    // Default threshold lowered to 0.4 to increase sensitivity; adjust if too many false positives.
    fun detectThreat(context: Context, videoPath: String, threshold: Float = 0.4f): Boolean {
        try {
            val maskModelPath = "flutter_assets/assets/models/mask_model.tflite"
            val weaponModelPath = "flutter_assets/assets/models/weapon_model.tflite"

            val maskModel = loadModelFile(context, maskModelPath)
            val weaponModel = loadModelFile(context, weaponModelPath)

            if (maskModel == null || weaponModel == null) {
                Log.w(TAG, "Model files missing; will treat as threat to ensure upload")
                // If models aren't available on this device/build, be conservative and
                // return true so the recorded video is uploaded for remote analysis.
                return true
            }

            val maskInterpreter = try {
                Interpreter(maskModel)
            } catch (e: Exception) {
                Log.e(TAG, "Failed to create mask interpreter: ${e.message}")
                // Be conservative: if interpreter cannot be created, treat as threat so video will be uploaded
                retrieverReleaseSafe(null)
                return true
            }

            val weaponInterpreter = try {
                Interpreter(weaponModel)
            } catch (e: Exception) {
                Log.e(TAG, "Failed to create weapon interpreter: ${e.message}")
                try { maskInterpreter.close() } catch (_: Exception) {}
                retrieverReleaseSafe(null)
                return true
            }

            val retriever = MediaMetadataRetriever()
            retriever.setDataSource(videoPath)

            // Sample times in microseconds: start, 0.5s, 1s, 2s
            val sampleTimes = longArrayOf(0, 500_000, 1_000_000, 2_000_000)

            for (t in sampleTimes) {
                val bmp = retriever.getFrameAtTime(t, MediaMetadataRetriever.OPTION_CLOSEST)
                if (bmp == null) {
                    Log.d(TAG, "No frame at t=$t")
                    continue
                }
                val scaled = Bitmap.createScaledBitmap(bmp, IMAGE_SIZE, IMAGE_SIZE, true)

                val input = bitmapToByteBuffer(scaled)

                val outMask = Array(1) { FloatArray(1) }
                val outWeapon = Array(1) { FloatArray(1) }

                // Run mask model
                try {
                    input.rewind()
                    maskInterpreter.run(input, outMask)
                } catch (e: Exception) {
                    Log.w(TAG, "Mask model run failed (Array output), trying FloatArray fallback", e)
                    try {
                        val outMaskFlat = FloatArray(1)
                        input.rewind()
                        maskInterpreter.run(input, outMaskFlat)
                        outMask[0][0] = outMaskFlat.getOrNull(0) ?: 0f
                    } catch (e2: Exception) {
                        Log.e(TAG, "Mask model run completely failed", e2)
                    }
                }

                // Run weapon model
                try {
                    input.rewind()
                    weaponInterpreter.run(input, outWeapon)
                } catch (e: Exception) {
                    Log.w(TAG, "Weapon model run failed (Array output), trying FloatArray fallback", e)
                    try {
                        val outWeaponFlat = FloatArray(1)
                        input.rewind()
                        weaponInterpreter.run(input, outWeaponFlat)
                        outWeapon[0][0] = outWeaponFlat.getOrNull(0) ?: 0f
                    } catch (e2: Exception) {
                        Log.e(TAG, "Weapon model run completely failed", e2)
                    }
                }

                val maskScore = outMask.getOrNull(0)?.getOrNull(0) ?: 0f
                val weaponScore = outWeapon.getOrNull(0)?.getOrNull(0) ?: 0f

                Log.d(TAG, "Frame t=$t mask=$maskScore weapon=$weaponScore (threshold=$threshold)")

                if (maskScore >= threshold || weaponScore >= threshold) {
                    Log.i(TAG, "Threat detected at t=$t mask=$maskScore weapon=$weaponScore")
                    try { maskInterpreter.close() } catch (_: Exception) {}
                    try { weaponInterpreter.close() } catch (_: Exception) {}
                    retriever.release()
                    return true
                }
            }

            retriever.release()
            try { maskInterpreter.close() } catch (_: Exception) {}
            try { weaponInterpreter.close() } catch (_: Exception) {}
        } catch (e: Exception) {
            Log.e(TAG, "Detection failed: ${e.message}")
            // Conservative fallback: if anything goes wrong, upload the video for server-side review
            return true
        }

        // No threat detected in sampled frames
        return false
    }

    private fun retrieverReleaseSafe(retriever: MediaMetadataRetriever?) {
        try {
            retriever?.release()
        } catch (_: Exception) {}
    }

    // Run detection on a single bitmap frame. Returns true if either model score >= threshold.
    fun detectBitmap(context: Context, bitmap: Bitmap, threshold: Float = 0.4f): Boolean {
        try {
            val maskModelPath = "flutter_assets/assets/models/mask_model.tflite"
            val weaponModelPath = "flutter_assets/assets/models/weapon_model.tflite"

            val maskModel = loadModelFile(context, maskModelPath)
            val weaponModel = loadModelFile(context, weaponModelPath)

            if (maskModel == null || weaponModel == null) {
                Log.w(TAG, "Model files missing for bitmap detect; skipping periodic bitmap detection")
                // Don't trigger recording stop from periodic bitmap checks when models are unavailable.
                return false
            }

            val maskInterpreter = try {
                Interpreter(maskModel)
            } catch (e: Exception) {
                Log.e(TAG, "Failed to create mask interpreter for bitmap: ${e.message}")
                // If interpreters can't be created during live periodic checks, skip detection
                return false
            }

            val weaponInterpreter = try {
                Interpreter(weaponModel)
            } catch (e: Exception) {
                Log.e(TAG, "Failed to create weapon interpreter for bitmap: ${e.message}")
                try { maskInterpreter.close() } catch (_: Exception) {}
                return false
            }

            val scaled = Bitmap.createScaledBitmap(bitmap, IMAGE_SIZE, IMAGE_SIZE, true)
            val input = bitmapToByteBuffer(scaled)

            val outMask = Array(1) { FloatArray(1) }
            val outWeapon = Array(1) { FloatArray(1) }

            try {
                input.rewind()
                maskInterpreter.run(input, outMask)
            } catch (e: Exception) {
                Log.w(TAG, "Mask model run failed on bitmap, fallback", e)
                try {
                    val outMaskFlat = FloatArray(1)
                    input.rewind()
                    maskInterpreter.run(input, outMaskFlat)
                    outMask[0][0] = outMaskFlat.getOrNull(0) ?: 0f
                } catch (e2: Exception) {
                    Log.e(TAG, "Mask model run completely failed on bitmap", e2)
                }
            }

            input.rewind()
            try {
                weaponInterpreter.run(input, outWeapon)
            } catch (e: Exception) {
                Log.w(TAG, "Weapon model run failed on bitmap, fallback", e)
                try {
                    val outWeaponFlat = FloatArray(1)
                    input.rewind()
                    weaponInterpreter.run(input, outWeaponFlat)
                    outWeapon[0][0] = outWeaponFlat.getOrNull(0) ?: 0f
                } catch (e2: Exception) {
                    Log.e(TAG, "Weapon model run completely failed on bitmap", e2)
                }
            }

            val maskScore = outMask.getOrNull(0)?.getOrNull(0) ?: 0f
            val weaponScore = outWeapon.getOrNull(0)?.getOrNull(0) ?: 0f

            Log.d(TAG, "Bitmap detect mask=$maskScore weapon=$weaponScore (threshold=$threshold)")

            try { maskInterpreter.close() } catch (_: Exception) {}
            try { weaponInterpreter.close() } catch (_: Exception) {}

            return maskScore >= threshold || weaponScore >= threshold
        } catch (e: Exception) {
            Log.e(TAG, "detectBitmap failed: ${e.message}")
            return false
        }

        return false
    }
}
