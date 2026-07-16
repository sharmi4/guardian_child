package com.example.sound_analysis_app

import android.content.Context
import android.media.*
import android.media.AudioFormat
import android.util.Log
import java.io.File
import java.io.FileOutputStream
import java.io.IOException
import java.nio.ByteBuffer

object AudioConverter {

        // Encrypt a file using AES/CBC/PKCS5Padding. Returns path to encrypted file.
        fun encryptFileAES(context: Context, inputPath: String): String {
            val keyBytes = ByteArray(16) { 0x42.toByte() } // Example static key (replace securely!)
            val ivBytes = ByteArray(16) { 0x24.toByte() }  // Example static IV (replace securely!)
            val keySpec = javax.crypto.spec.SecretKeySpec(keyBytes, "AES")
            val ivSpec = javax.crypto.spec.IvParameterSpec(ivBytes)
            val cipher = javax.crypto.Cipher.getInstance("AES/CBC/PKCS5Padding")
            cipher.init(javax.crypto.Cipher.ENCRYPT_MODE, keySpec, ivSpec)

            val inputFile = File(inputPath)
            // Save encrypted file with .mp4 extension so backend accepts it
            val encryptedFile = File(inputFile.parent, inputFile.nameWithoutExtension + "_enc.mp4")

            inputFile.inputStream().use { fis ->
                encryptedFile.outputStream().use { fos ->
                    val cipherOut = javax.crypto.CipherOutputStream(fos, cipher)
                    fis.copyTo(cipherOut)
                    cipherOut.flush()
                    cipherOut.close()
                }
            }
            return encryptedFile.absolutePath
        }
    private const val TAG = "AudioConverter"

    // Convert an AAC-in-MP4 (.m4a) file to WAV (PCM 16-bit little-endian)
    // Returns path to WAV file or null on failure
    fun convertM4AToWav(context: Context, inputPath: String): String? {
        try {
            val extractor = MediaExtractor()
            extractor.setDataSource(inputPath)

            var trackIndex = -1
            var format: MediaFormat? = null
            for (i in 0 until extractor.trackCount) {
                val f = extractor.getTrackFormat(i)
                val mime = f.getString(MediaFormat.KEY_MIME) ?: ""
                if (mime.startsWith("audio/")) {
                    trackIndex = i
                    format = f
                    break
                }
            }

            if (trackIndex < 0 || format == null) {
                Log.e(TAG, "No audio track found in $inputPath")
                extractor.release()
                return null
            }

            extractor.selectTrack(trackIndex)

            val mime = format.getString(MediaFormat.KEY_MIME) ?: return null
            val codec = MediaCodec.createDecoderByType(mime)
            codec.configure(format, null, null, 0)
            codec.start()

            val outFile = File(context.getExternalFilesDir(null), "audio_converted_${System.currentTimeMillis()}.wav")
            val fos = FileOutputStream(outFile)

            // Determine output format params from decoder format
            val sampleRate = if (format.containsKey(MediaFormat.KEY_SAMPLE_RATE)) format.getInteger(MediaFormat.KEY_SAMPLE_RATE) else 44100
            val channels = if (format.containsKey(MediaFormat.KEY_CHANNEL_COUNT)) format.getInteger(MediaFormat.KEY_CHANNEL_COUNT) else 1
            val pcmEncoding = if (format.containsKey(MediaFormat.KEY_PCM_ENCODING)) format.getInteger(MediaFormat.KEY_PCM_ENCODING) else AudioFormat.ENCODING_PCM_16BIT

            // Write WAV header placeholder (will update sizes later)
            writeWavHeader(fos, channels, 16, sampleRate, 0)

            val inputBuffers = codec.inputBuffers
            val outputBuffers = codec.outputBuffers
            val info = MediaCodec.BufferInfo()

            extractor.seekTo(0, MediaExtractor.SEEK_TO_CLOSEST_SYNC)

            var sawInputEOS = false
            var sawOutputEOS = false
            var totalPcmBytes = 0

            while (!sawOutputEOS) {
                if (!sawInputEOS) {
                    val inIndex = codec.dequeueInputBuffer(10000)
                    if (inIndex >= 0) {
                        val buffer = inputBuffers[inIndex]
                        val sampleSize = extractor.readSampleData(buffer, 0)
                        if (sampleSize < 0) {
                            codec.queueInputBuffer(inIndex, 0, 0, 0L, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                            sawInputEOS = true
                        } else {
                            val presentationTimeUs = extractor.sampleTime
                            codec.queueInputBuffer(inIndex, 0, sampleSize, presentationTimeUs, 0)
                            extractor.advance()
                        }
                    }
                }

                val outIndex = codec.dequeueOutputBuffer(info, 10000)
                if (outIndex >= 0) {
                    val outputBuffer = codec.getOutputBuffer(outIndex)
                    if (outputBuffer != null) {
                        outputBuffer.position(info.offset)
                        outputBuffer.limit(info.offset + info.size)

                        if (pcmEncoding == AudioFormat.ENCODING_PCM_FLOAT) {
                            // Convert float samples to 16-bit PCM little-endian
                            val floatBuf = outputBuffer.asFloatBuffer()
                            val floatArr = FloatArray(floatBuf.remaining())
                            floatBuf.get(floatArr)
                            val conv = ByteArray(floatArr.size * 2)
                            var idx = 0
                            for (f in floatArr) {
                                val sample = (f * 32767.0f).toInt().coerceIn(-32768, 32767)
                                conv[idx++] = (sample and 0xFF).toByte()
                                conv[idx++] = ((sample shr 8) and 0xFF).toByte()
                            }
                            fos.write(conv)
                            totalPcmBytes += conv.size
                        } else {
                            // Assume 16-bit PCM little-endian
                            val chunk = ByteArray(info.size)
                            outputBuffer.get(chunk)
                            fos.write(chunk)
                            totalPcmBytes += chunk.size
                        }
                    }

                    codec.releaseOutputBuffer(outIndex, false)

                    if (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) {
                        sawOutputEOS = true
                    }
                } else if (outIndex == MediaCodec.INFO_OUTPUT_BUFFERS_CHANGED) {
                    // no-op
                } else if (outIndex == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                    // format changed
                }
            }

            // finalize
            try {
                fos.flush()
            } catch (e: IOException) { /* ignore */ }

            codec.stop()
            codec.release()
            extractor.release()

            // Rewrite WAV header with correct sizes and actual params
            rewriteWavHeader(outFile, totalPcmBytes, channels, 16, sampleRate)

            return outFile.absolutePath
        } catch (e: Exception) {
            Log.e(TAG, "Conversion failed: ${e.message}")
            return null
        }
    }

    private fun writeWavHeader(fos: FileOutputStream, channels: Int, bitDepth: Int, sampleRate: Int, totalPcmBytes: Int) {
        val byteRate = sampleRate * channels * bitDepth / 8
        val blockAlign = (channels * bitDepth / 8)

        val header = ByteArray(44)

        // RIFF
        header[0] = 'R'.code.toByte()
        header[1] = 'I'.code.toByte()
        header[2] = 'F'.code.toByte()
        header[3] = 'F'.code.toByte()

        // size (placeholder)
        // will be filled later

        // WAVE
        header[8] = 'W'.code.toByte()
        header[9] = 'A'.code.toByte()
        header[10] = 'V'.code.toByte()
        header[11] = 'E'.code.toByte()

        // fmt 
        header[12] = 'f'.code.toByte()
        header[13] = 'm'.code.toByte()
        header[14] = 't'.code.toByte()
        header[15] = ' '.code.toByte()

        // Subchunk1Size (16 for PCM)
        header[16] = 16
        header[17] = 0
        header[18] = 0
        header[19] = 0

        // AudioFormat (1 = PCM)
        header[20] = 1
        header[21] = 0

        // NumChannels
        header[22] = channels.toByte()
        header[23] = 0

        // SampleRate
        header[24] = (sampleRate and 0xff).toByte()
        header[25] = ((sampleRate shr 8) and 0xff).toByte()
        header[26] = ((sampleRate shr 16) and 0xff).toByte()
        header[27] = ((sampleRate shr 24) and 0xff).toByte()

        // ByteRate
        header[28] = (byteRate and 0xff).toByte()
        header[29] = ((byteRate shr 8) and 0xff).toByte()
        header[30] = ((byteRate shr 16) and 0xff).toByte()
        header[31] = ((byteRate shr 24) and 0xff).toByte()

        // BlockAlign
        header[32] = blockAlign.toByte()
        header[33] = 0

        // BitsPerSample
        header[34] = bitDepth.toByte()
        header[35] = 0

        // data
        header[36] = 'd'.code.toByte()
        header[37] = 'a'.code.toByte()
        header[38] = 't'.code.toByte()
        header[39] = 'a'.code.toByte()

        // Subchunk2Size (placeholder)

        try {
            fos.write(header)
        } catch (e: IOException) {
            Log.e(TAG, "Failed to write WAV header: ${e.message}")
        }
    }

    private fun rewriteWavHeader(file: File, totalPcmBytes: Int, channels: Int, bitDepth: Int, sampleRate: Int) {
        try {
            val byteRate = sampleRate * channels * bitDepth / 8
            val blockAlign = channels * bitDepth / 8
            val totalDataLen = 36 + totalPcmBytes

            val raf = java.io.RandomAccessFile(file, "rw")
            raf.seek(4)
            raf.writeIntLE(totalDataLen)
            raf.seek(40)
            raf.writeIntLE(totalPcmBytes)
            raf.close()
        } catch (e: Exception) {
            Log.e(TAG, "Failed to rewrite WAV header: ${e.message}")
        }
    }

    // extension to write little-endian int
    private fun java.io.RandomAccessFile.writeIntLE(value: Int) {
        this.writeByte(value and 0xff)
        this.writeByte((value shr 8) and 0xff)
        this.writeByte((value shr 16) and 0xff)
        this.writeByte((value shr 24) and 0xff)
    }
}
