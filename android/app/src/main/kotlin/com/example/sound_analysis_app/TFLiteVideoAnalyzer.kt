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

    private fun bitmapToByteBuffer(bitmap: Bitmap, isFloatModel: Boolean): ByteBuffer {

    val pixels = IntArray(IMAGE_SIZE * IMAGE_SIZE)
    bitmap.getPixels(pixels, 0, IMAGE_SIZE, 0, 0, IMAGE_SIZE, IMAGE_SIZE)

    return if (isFloatModel) {
        // FLOAT MODEL
        val buffer = ByteBuffer.allocateDirect(IMAGE_SIZE * IMAGE_SIZE * 3 * 4)
        buffer.order(ByteOrder.nativeOrder())

        var index = 0
        for (i in 0 until IMAGE_SIZE) {
            for (j in 0 until IMAGE_SIZE) {
                val value = pixels[index++]

                buffer.putFloat(((value shr 16) and 0xFF) / 255f)
                buffer.putFloat(((value shr 8) and 0xFF) / 255f)
                buffer.putFloat((value and 0xFF) / 255f)
            }
        }

        buffer.rewind()
        buffer

    } else {
        // UINT8 MODEL
        val buffer = ByteBuffer.allocateDirect(IMAGE_SIZE * IMAGE_SIZE * 3)
        buffer.order(ByteOrder.nativeOrder())

        var index = 0
        for (i in 0 until IMAGE_SIZE) {
            for (j in 0 until IMAGE_SIZE) {
                val value = pixels[index++]

                buffer.put(((value shr 16) and 0xFF).toByte())
                buffer.put(((value shr 8) and 0xFF).toByte())
                buffer.put((value and 0xFF).toByte())
            }
        }

        buffer.rewind()
        buffer
    }
}

    // Analyze a few frames from the video; returns true if either model reports a score above threshold
    // Default threshold lowered to 0.4 to increase sensitivity; adjust if too many false positives.
    fun detectThreat(context: Context, videoPath: String, threshold: Float = 0.4f): Boolean {

    Log.d(TAG, "detectThreat started")

    try {
        val weaponModelPath = "models/weapon_model.tflite"
        val weaponModel = loadModelFile(context, weaponModelPath) ?: return true

        val weaponInterpreter = Interpreter(weaponModel)

        // ✅ Detect input type
        val inputType = weaponInterpreter.getInputTensor(0).dataType()
        val isFloatModel = inputType.name.contains("FLOAT")

        Log.e(TAG, "Model input type = $inputType")

        // ✅ Detect output shape dynamically
        val outputShape = weaponInterpreter.getOutputTensor(0).shape()
        val outputSize = outputShape.last()

        Log.e(TAG, "Output shape = ${outputShape.contentToString()}")

        val retriever = MediaMetadataRetriever()
        retriever.setDataSource(videoPath)

        val duration =
            retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)?.toLongOrNull()
                ?: 2000L

        val frameCount = 8
        val interval = (duration / frameCount) * 1000

        for (i in 0 until frameCount) {

            val timeUs = i * interval

            val bmp = retriever.getFrameAtTime(timeUs, MediaMetadataRetriever.OPTION_CLOSEST)
                ?: continue

            val scaled = Bitmap.createScaledBitmap(bmp, IMAGE_SIZE, IMAGE_SIZE, true)

            val input = bitmapToByteBuffer(scaled, isFloatModel)

            val output = Array(1) { FloatArray(outputSize) }

            input.rewind()
            weaponInterpreter.run(input, output)

            // 🔍 Debug actual values
            Log.e(TAG, "Frame $i output = ${output[0].joinToString()}")

            val score = output[0].maxOrNull() ?: 0f

            Log.d(TAG, "Frame $i → weaponScore=$score")

            if (score >= threshold) {
                Log.i(TAG, "🔥 WEAPON DETECTED at frame $i score=$score")

                retriever.release()
                weaponInterpreter.close()
                return true
            }
        }

        retriever.release()
        weaponInterpreter.close()

    } catch (e: Exception) {
        Log.e(TAG, "Detection error: ${e.message}")
        return true
    }

    return false
}

    private fun retrieverReleaseSafe(retriever: MediaMetadataRetriever?) {
        try {
            retriever?.release()
        } catch (_: Exception) {}
    }

    // Run detection on a single bitmap frame. Returns true if either model score >= threshold.
    fun detectBitmap(context: Context, bitmap: Bitmap, threshold: Float = 0.4f): Boolean {

    var maskInterpreter: Interpreter? = null
    var weaponInterpreter: Interpreter? = null

    try {
        val maskModelPath = "models/mask_model.tflite"
        val weaponModelPath = "models/weapon_model.tflite"

        val maskModel = loadModelFile(context, maskModelPath)
        val weaponModel = loadModelFile(context, weaponModelPath)

        if (maskModel == null || weaponModel == null) {
            Log.e(TAG, "❌ Model loading failed")
            return false
        }

        maskInterpreter = Interpreter(maskModel)
        weaponInterpreter = Interpreter(weaponModel)

        // ✅ Detect input type (FLOAT / UINT8)
        val inputType = weaponInterpreter.getInputTensor(0).dataType()
        val isFloatModel = inputType.name.contains("FLOAT")

        Log.d(TAG, "Input type = $inputType")

        // ✅ Get output sizes dynamically
        val maskOutputSize = maskInterpreter.getOutputTensor(0).shape().last()
        val weaponOutputSize = weaponInterpreter.getOutputTensor(0).shape().last()

        val scaled = Bitmap.createScaledBitmap(bitmap, IMAGE_SIZE, IMAGE_SIZE, true)

        // ✅ IMPORTANT: use updated function
        val input = bitmapToByteBuffer(scaled, isFloatModel)

        val maskOutput = Array(1) { FloatArray(maskOutputSize) }
        val weaponOutput = Array(1) { FloatArray(weaponOutputSize) }

        // Run mask model
        input.rewind()
        maskInterpreter.run(input, maskOutput)

        // Run weapon model
        input.rewind()
        weaponInterpreter.run(input, weaponOutput)

        // Debug logs
        Log.d(TAG, "Mask output = ${maskOutput[0].joinToString()}")
        Log.d(TAG, "Weapon output = ${weaponOutput[0].joinToString()}")

        val maskScore = maskOutput[0].maxOrNull() ?: 0f
        val weaponScore = weaponOutput[0].maxOrNull() ?: 0f

        Log.d(TAG, "Result → mask=$maskScore weapon=$weaponScore")

        return (maskScore >= threshold || weaponScore >= threshold)

    } catch (e: Exception) {
        Log.e(TAG, "❌ detectBitmap failed: ${e.message}")
        return false
    } finally {
        try { maskInterpreter?.close() } catch (_: Exception) {}
        try { weaponInterpreter?.close() } catch (_: Exception) {}
    }
}
}
