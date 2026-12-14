package com.crispvanelabs.rousegrid

import android.content.Context
import android.media.AudioAttributes
import android.media.MediaPlayer
import android.os.Bundle
import android.speech.tts.TextToSpeech
import android.speech.tts.Voice
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream
import java.util.Locale

class MainActivity : FlutterActivity() {
    private var mediaPlayer: MediaPlayer? = null
    private var tts: TextToSpeech? = null
    private var ttsReady: Boolean = false
    private var pendingUtterance: Pair<String, String>? = null

    private val alarmAudioAttributes: AudioAttributes by lazy {
        AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_ALARM)
            .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
            .build()
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        initTtsIfNeeded()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            CHANNEL_NAME,
        ).setMethodCallHandler { call, result ->
            handleCall(call, result)
        }
    }

    private fun initTtsIfNeeded() {
        if (tts != null) return
        tts = TextToSpeech(applicationContext) { status ->
            ttsReady = (status == TextToSpeech.SUCCESS)
            tts?.setAudioAttributes(alarmAudioAttributes)
            val pending = pendingUtterance
            if (ttsReady && pending != null) {
                pendingUtterance = null
                speakWithBestFemaleVoice(pending.first, pending.second)
            }
        }
    }

    private fun deviceProtectedContext(): Context {
        return applicationContext.createDeviceProtectedStorageContext() ?: applicationContext
    }

    private fun safeCacheFile(filename: String): File? {
        val baseName = File(filename).name
        if (baseName != filename || filename.contains("..") || !filename.endsWith(".wav")) {
            return null
        }
        val dir = File(deviceProtectedContext().filesDir, "voice_cache")
        if (!dir.exists()) {
            dir.mkdirs()
        }
        return File(dir, baseName)
    }

    private fun handleCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "loadString" -> {
                val key = call.argument<String>("key")
                if (key.isNullOrBlank()) {
                    result.success(null)
                    return
                }
                val prefs = deviceProtectedContext().getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                result.success(prefs.getString(key, null))
            }

            "saveString" -> {
                val key = call.argument<String>("key")
                val value = call.argument<String>("value")
                if (key.isNullOrBlank() || value == null) {
                    result.error("INVALID_ARGS", "Missing key or value", null)
                    return
                }
                val prefs = deviceProtectedContext().getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                prefs.edit().putString(key, value).apply()
                result.success(null)
            }

            "hasCachedWav" -> {
                val filename = call.argument<String>("filename") ?: ""
                val file = safeCacheFile(filename)
                result.success(file != null && file.exists() && file.length() > 44L)
            }

            "writeCachedWav" -> {
                val filename = call.argument<String>("filename") ?: ""
                val bytes = call.argument<ByteArray>("bytes")
                val file = safeCacheFile(filename)
                if (file == null || bytes == null) {
                    result.error("INVALID_ARGS", "Invalid WAV filename or bytes", null)
                    return
                }
                try {
                    FileOutputStream(file).use { out ->
                        out.write(bytes)
                        out.flush()
                    }
                    result.success(file.absolutePath)
                } catch (e: Exception) {
                    result.error("IO_ERROR", e.message, null)
                }
            }

            "playWavBytes" -> {
                val bytes = call.argument<ByteArray>("bytes")
                if (bytes == null) {
                    result.error("INVALID_ARGS", "Missing WAV bytes", null)
                    return
                }
                try {
                    val tempFile = File(applicationContext.cacheDir, "active_preview_kore.wav")
                    FileOutputStream(tempFile).use { it.write(bytes) }
                    playAudioFileOnSpeaker(tempFile)
                    result.success(null)
                } catch (e: Exception) {
                    result.error("AUDIO_ERROR", e.message, null)
                }
            }

            "playCachedWav" -> {
                val filename = call.argument<String>("filename") ?: ""
                val file = safeCacheFile(filename)
                if (file == null || !file.exists()) {
                    result.error("NOT_FOUND", "Cached WAV not found", null)
                    return
                }
                try {
                    playAudioFileOnSpeaker(file)
                    result.success(null)
                } catch (e: Exception) {
                    result.error("AUDIO_ERROR", e.message, null)
                }
            }

            "speakOnDeviceFemale" -> {
                val text = call.argument<String>("text")?.trim() ?: ""
                val bcp47Tag = call.argument<String>("bcp47Tag") ?: "en-AU"
                if (text.isEmpty()) {
                    result.error("INVALID_ARGS", "Missing spoken text", null)
                    return
                }
                stopAllOutput()
                initTtsIfNeeded()
                if (ttsReady) {
                    speakWithBestFemaleVoice(text, bcp47Tag)
                } else {
                    pendingUtterance = Pair(text, bcp47Tag)
                }
                result.success(null)
            }

            "stopPlayback" -> {
                stopAllOutput()
                result.success(null)
            }

            else -> result.notImplemented()
        }
    }

    private fun playAudioFileOnSpeaker(file: File) {
        stopAllOutput()
        val player = MediaPlayer()
        player.setAudioAttributes(alarmAudioAttributes)
        player.setDataSource(file.absolutePath)
        player.prepare()
        player.setOnCompletionListener { mp ->
            mp.release()
            if (mediaPlayer === mp) {
                mediaPlayer = null
            }
        }
        player.start()
        mediaPlayer = player
    }

    private fun speakWithBestFemaleVoice(text: String, bcp47Tag: String) {
        val engine = tts ?: return
        val targetLocale = Locale.forLanguageTag(bcp47Tag)
        engine.setAudioAttributes(alarmAudioAttributes)
        val bestVoice = selectBestFemaleVoice(engine, targetLocale)
        if (bestVoice != null) {
            engine.voice = bestVoice
        } else {
            engine.language = targetLocale
        }
        engine.setSpeechRate(0.96f)
        engine.setPitch(1.03f)
        engine.speak(text, TextToSpeech.QUEUE_FLUSH, null, "rousegrid_preview")
    }

    private fun selectBestFemaleVoice(engine: TextToSpeech, targetLocale: Locale): Voice? {
        val voices = engine.voices ?: return null
        val candidates = voices.filter { voice ->
            voice.locale.language.equals(targetLocale.language, ignoreCase = true)
        }
        if (candidates.isEmpty()) return null

        return candidates.maxByOrNull { voice ->
            var score = 0
            if (!voice.isNetworkConnectionRequired) score += 45
            if (voice.locale.country.equals(targetLocale.country, ignoreCase = true)) score += 25
            when (voice.quality) {
                Voice.QUALITY_VERY_HIGH -> score += 50
                Voice.QUALITY_HIGH -> score += 35
                Voice.QUALITY_NORMAL -> score += 15
            }
            val lower = voice.name.lowercase(Locale.ROOT)
            val featuresJoined = voice.features?.joinToString(" ")?.lowercase(Locale.ROOT) ?: ""
            if (lower.contains("female") || lower.contains("_f_") || lower.contains("-f-") ||
                lower.contains("sfg") || lower.contains("tpf") || featuresJoined.contains("female")
            ) {
                score += 80
            }
            if (lower.contains("#male") || lower.contains("_m_") || lower.contains("-m-") ||
                featuresJoined.contains("male") && !featuresJoined.contains("female")
            ) {
                score -= 80
            }
            score
        }
    }

    private fun stopAllOutput() {
        pendingUtterance = null
        mediaPlayer?.let { player ->
            try {
                if (player.isPlaying) {
                    player.stop()
                }
            } catch (_: Exception) {
            }
            player.release()
        }
        mediaPlayer = null
        tts?.stop()
    }

    override fun onDestroy() {
        stopAllOutput()
        tts?.shutdown()
        tts = null
        super.onDestroy()
    }

    companion object {
        private const val CHANNEL_NAME = "com.crispvanelabs.rousegrid/voice"
        private const val PREFS_NAME = "rousegrid_local_prefs"
    }
}
