package com.autobunk.seventyfive

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.media.MediaPlayer
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    companion object {
        private const val AUDIO_CHANNEL = "com.autobunk.seventyfive/audio"
    }

    private var introPlayer: MediaPlayer? = null
    private var focusRequest: AudioFocusRequest? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, AUDIO_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "playIntroChime" -> {
                        playIntroChime()
                        result.success(null)
                    }
                    "stopIntroChime" -> {
                        stopIntroChime()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun playIntroChime() {
        stopIntroChime()
        val audioManager = getSystemService(Context.AUDIO_SERVICE) as? AudioManager ?: return
        if (audioManager.ringerMode != AudioManager.RINGER_MODE_NORMAL) return
        if (audioManager.getStreamVolume(AudioManager.STREAM_MUSIC) <= 0) return

        val attrs = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_MEDIA)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .build()

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val req = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK)
                .setAudioAttributes(attrs)
                .build()
            focusRequest = req
            audioManager.requestAudioFocus(req)
        } else {
            @Suppress("DEPRECATION")
            audioManager.requestAudioFocus(
                null,
                AudioManager.STREAM_MUSIC,
                AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK,
            )
        }

        val afd = resources.openRawResourceFd(R.raw.markd_intro_chime)
        if (afd == null) {
            stopIntroChime()
            return
        }
        val player = MediaPlayer()
        introPlayer = player
        try {
            player.setAudioAttributes(attrs)
            player.setDataSource(afd.fileDescriptor, afd.startOffset, afd.length)
            afd.close()
            player.isLooping = false
            player.setOnCompletionListener { mp ->
                if (introPlayer === mp) {
                    stopIntroChime()
                } else {
                    mp.release()
                }
            }
            player.setOnErrorListener { mp, _, _ ->
                if (introPlayer === mp) {
                    stopIntroChime()
                } else {
                    mp.release()
                }
                true
            }
            player.prepare()
            player.start()
        } catch (_: Exception) {
            stopIntroChime()
        }
    }

    private fun stopIntroChime() {
        introPlayer?.let { mp ->
            try {
                if (mp.isPlaying) {
                    mp.stop()
                }
            } catch (_: Exception) {
            }
            try {
                mp.release()
            } catch (_: Exception) {
            }
        }
        introPlayer = null

        val audioManager = getSystemService(Context.AUDIO_SERVICE) as? AudioManager
        if (audioManager != null) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                focusRequest?.let { audioManager.abandonAudioFocusRequest(it) }
                focusRequest = null
            } else {
                @Suppress("DEPRECATION")
                audioManager.abandonAudioFocus(null)
            }
        }
    }

    override fun onStop() {
        stopIntroChime()
        super.onStop()
    }

    override fun onDestroy() {
        stopIntroChime()
        super.onDestroy()
    }
}
