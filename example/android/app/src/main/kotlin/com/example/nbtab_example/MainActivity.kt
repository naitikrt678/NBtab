package com.example.nbtab_example

import android.app.Activity
import android.content.Intent
import android.media.MediaPlayer
import android.net.Uri
import android.provider.OpenableColumns
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    private val audioChannelName = "nbtab_example/audio"
    private val pickerChannelName = "nbtab_example/file_picker"
    private val pickFileRequestCode = 4001

    private var mediaPlayer: MediaPlayer? = null
    private var audioTempFile: File? = null
    private var pendingPickerResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, audioChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "load" -> {
                        val wavBytes = call.argument<ByteArray>("wav")
                        if (wavBytes == null) {
                            result.error("INVALID_ARGS", "Missing wav bytes", null)
                            return@setMethodCallHandler
                        }
                        try {
                            releasePlayer()
                            val file = File(cacheDir, "nbtab_playback.wav")
                            file.writeBytes(wavBytes)
                            audioTempFile = file
                            val player = MediaPlayer()
                            player.setDataSource(file.absolutePath)
                            player.prepare()
                            mediaPlayer = player
                            result.success(null)
                        } catch (e: Exception) {
                            result.error("AUDIO_LOAD_ERROR", e.message, null)
                        }
                    }
                    "play" -> {
                        try {
                            mediaPlayer?.start()
                            result.success(null)
                        } catch (e: Exception) {
                            result.error("AUDIO_PLAY_ERROR", e.message, null)
                        }
                    }
                    "pause" -> {
                        try {
                            mediaPlayer?.let { if (it.isPlaying) it.pause() }
                            result.success(null)
                        } catch (e: Exception) {
                            result.error("AUDIO_PAUSE_ERROR", e.message, null)
                        }
                    }
                    "stop" -> {
                        try {
                            mediaPlayer?.let {
                                if (it.isPlaying) it.pause()
                                it.seekTo(0)
                            }
                            result.success(null)
                        } catch (e: Exception) {
                            result.error("AUDIO_STOP_ERROR", e.message, null)
                        }
                    }
                    "seek" -> {
                        val positionMs = call.argument<Int>("positionMs") ?: 0
                        try {
                            mediaPlayer?.seekTo(positionMs)
                            result.success(null)
                        } catch (e: Exception) {
                            result.error("AUDIO_SEEK_ERROR", e.message, null)
                        }
                    }
                    "dispose" -> {
                        releasePlayer()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, pickerChannelName)
            .setMethodCallHandler { call, result ->
                if (call.method == "pickGpFile") {
                    if (pendingPickerResult != null) {
                        result.error("PICKER_BUSY", "A file picker is already open", null)
                        return@setMethodCallHandler
                    }
                    pendingPickerResult = result
                    val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                        addCategory(Intent.CATEGORY_OPENABLE)
                        type = "*/*"
                    }
                    startActivityForResult(intent, pickFileRequestCode)
                } else {
                    result.notImplemented()
                }
            }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != pickFileRequestCode) return
        val callback = pendingPickerResult ?: return
        pendingPickerResult = null

        if (resultCode != Activity.RESULT_OK || data?.data == null) {
            callback.success(null)
            return
        }
        val uri: Uri = data.data!!
        try {
            val name = queryDisplayName(uri) ?: "imported.gp"
            val bytes = contentResolver.openInputStream(uri)?.use { it.readBytes() }
            if (bytes == null) {
                callback.error("READ_ERROR", "Could not read selected file", null)
            } else {
                callback.success(mapOf("name" to name, "bytes" to bytes))
            }
        } catch (e: Exception) {
            callback.error("READ_ERROR", e.message, null)
        }
    }

    private fun queryDisplayName(uri: Uri): String? {
        contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
            ?.use { cursor ->
                if (cursor.moveToFirst()) {
                    val idx = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                    if (idx >= 0) return cursor.getString(idx)
                }
            }
        return null
    }

    private fun releasePlayer() {
        mediaPlayer?.run {
            try {
                stop()
            } catch (_: Exception) {
            }
            release()
        }
        mediaPlayer = null
        audioTempFile?.delete()
        audioTempFile = null
    }

    override fun onDestroy() {
        releasePlayer()
        super.onDestroy()
    }
}
