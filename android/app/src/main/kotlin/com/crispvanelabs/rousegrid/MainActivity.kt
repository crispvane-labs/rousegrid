package com.crispvanelabs.rousegrid

import android.Manifest
import android.app.Activity
import android.app.AlarmManager
import android.app.NotificationManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.media.AudioAttributes
import android.media.AudioManager
import android.media.MediaPlayer
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.VibrationAttributes
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.provider.Settings
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import android.speech.tts.Voice
import android.util.Base64
import android.view.KeyEvent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream
import java.security.KeyStore
import java.time.ZoneId
import java.util.Date
import java.util.Locale
import java.util.TimeZone
import java.util.UUID
import java.util.concurrent.Executors
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

class MainActivity : FlutterActivity() {
    private val mainHandler = Handler(Looper.getMainLooper())
    private var mediaPlayer: MediaPlayer? = null
    private var tts: TextToSpeech? = null
    private var ttsReady: Boolean = false
    @Volatile
    private var activeUtteranceId: String? = null
    @Volatile
    private var pendingNativeAlarmLaunch: Boolean = false
    private var requestedPostNotificationsInSession: Boolean = false
    private var voiceMethodChannel: MethodChannel? = null
    private var pendingUtterance: Triple<String, String, Boolean>? = null
    private var pendingPlaybackResult: MethodChannel.Result? = null
    private var pendingFolderPickResult: MethodChannel.Result? = null
    private var pendingFolderPickSeedMarkdown: String = ""
    private var pendingExportBackupResult: MethodChannel.Result? = null
    private var pendingExportBackupPayload: String = ""
    private var pendingImportBackupResult: MethodChannel.Result? = null
    private var volumeReceiverRegistered: Boolean = false
    private var clockReceiverRegistered: Boolean = false
    private val markdownCallExecutor = Executors.newSingleThreadExecutor { r ->
        Thread(r, "rousegrid-md-call").apply { isDaemon = true }
    }
    private val markdownSyncManager: RousegridMarkdownSyncManager by lazy {
        RousegridMarkdownSyncManager(applicationContext) { syncedPayload ->
            voiceMethodChannel?.invokeMethod("onMarkdownPresetSynced", syncedPayload)
        }
    }

    private val playbackAudioAttributes: AudioAttributes by lazy {
        val builder = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_MEDIA)
            .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            builder.setHapticChannelsMuted(false)
        }
        builder.build()
    }

    private val vibrationAudioAttributes: AudioAttributes by lazy {
        AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_ALARM)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .build()
    }

    private val volumeChangeReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context?, intent: Intent?) {
            pushCurrentDeviceVolumeToFlutter()
        }
    }

    private val clockAndTimezoneReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context?, intent: Intent?) {
            if (intent?.action == NotificationManager.ACTION_INTERRUPTION_FILTER_CHANGED) {
                if (RousegridAlarmScheduler.isFocusOrDoNotDisturbActive(applicationContext)) {
                    pendingNativeAlarmLaunch = false
                    stopAllOutput()
                }
                pushCurrentFocusOrDndToFlutter()
                return
            }
            RousegridAlarmScheduler.rescheduleStoredDailyAlarmIfEnabled(applicationContext)
            pushCurrentDeviceTimeZoneToFlutter()
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        volumeControlStream = AudioManager.STREAM_MUSIC
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
            setShowWhenLocked(true)
            setTurnScreenOn(true)
        }
        initTtsIfNeeded()
        registerClockAndTimezoneReceiverIfNeeded()
        captureAlarmTriggerFromIntent(intent)
    }

    override fun onStart() {
        super.onStart()
        registerVolumeChangeReceiverIfNeeded()
        markdownSyncManager.startLivePolling()
        pushCurrentDeviceVolumeToFlutter()
        pushCurrentDeviceTimeZoneToFlutter()
        pushCurrentFocusOrDndToFlutter()
    }

    override fun onResume() {
        super.onResume()
        markdownSyncManager.startLivePolling()
        pushCurrentDeviceVolumeToFlutter()
        pushCurrentDeviceTimeZoneToFlutter()
        pushCurrentFocusOrDndToFlutter()
    }

    override fun onStop() {
        unregisterVolumeChangeReceiverIfNeeded()
        markdownSyncManager.stopLivePolling()
        super.onStop()
    }

    override fun dispatchKeyEvent(event: KeyEvent): Boolean {
        when (event.keyCode) {
            KeyEvent.KEYCODE_VOLUME_UP,
            KeyEvent.KEYCODE_VOLUME_DOWN,
            KeyEvent.KEYCODE_VOLUME_MUTE -> {
                if (event.action == KeyEvent.ACTION_DOWN) {
                    val audioManager = getSystemService(Context.AUDIO_SERVICE) as? AudioManager
                    if (audioManager != null) {
                        val direction = when (event.keyCode) {
                            KeyEvent.KEYCODE_VOLUME_UP -> AudioManager.ADJUST_RAISE
                            KeyEvent.KEYCODE_VOLUME_DOWN -> AudioManager.ADJUST_LOWER
                            else -> AudioManager.ADJUST_TOGGLE_MUTE
                        }
                        audioManager.adjustStreamVolume(
                            AudioManager.STREAM_MUSIC,
                            direction,
                            AudioManager.FLAG_SHOW_UI,
                        )
                        pushCurrentDeviceVolumeToFlutter()
                        return true
                    }
                } else if (event.action == KeyEvent.ACTION_UP) {
                    return true
                }
            }
        }
        return super.dispatchKeyEvent(event)
    }

    private fun registerVolumeChangeReceiverIfNeeded() {
        if (volumeReceiverRegistered) return
        try {
            val filter = IntentFilter().apply {
                addAction(VOLUME_CHANGED_BROADCAST_ACTION)
                addAction(AudioManager.RINGER_MODE_CHANGED_ACTION)
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                registerReceiver(volumeChangeReceiver, filter, Context.RECEIVER_NOT_EXPORTED)
            } else {
                @Suppress("UnspecifiedRegisterReceiverFlag")
                registerReceiver(volumeChangeReceiver, filter)
            }
            volumeReceiverRegistered = true
        } catch (_: Exception) {
        }
    }

    private fun unregisterVolumeChangeReceiverIfNeeded() {
        if (!volumeReceiverRegistered) return
        try {
            unregisterReceiver(volumeChangeReceiver)
        } catch (_: Exception) {
        } finally {
            volumeReceiverRegistered = false
        }
    }

    private fun registerClockAndTimezoneReceiverIfNeeded() {
        if (clockReceiverRegistered) return
        try {
            val filter = IntentFilter().apply {
                addAction(Intent.ACTION_TIMEZONE_CHANGED)
                addAction(Intent.ACTION_TIME_CHANGED)
                addAction(Intent.ACTION_DATE_CHANGED)
                addAction(NotificationManager.ACTION_INTERRUPTION_FILTER_CHANGED)
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                    addAction(AlarmManager.ACTION_SCHEDULE_EXACT_ALARM_PERMISSION_STATE_CHANGED)
                }
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                registerReceiver(clockAndTimezoneReceiver, filter, Context.RECEIVER_NOT_EXPORTED)
            } else {
                @Suppress("UnspecifiedRegisterReceiverFlag")
                registerReceiver(clockAndTimezoneReceiver, filter)
            }
            clockReceiverRegistered = true
        } catch (_: Exception) {
        }
    }

    private fun unregisterClockAndTimezoneReceiverIfNeeded() {
        if (!clockReceiverRegistered) return
        try {
            unregisterReceiver(clockAndTimezoneReceiver)
        } catch (_: Exception) {
        } finally {
            clockReceiverRegistered = false
        }
    }

    private fun readNormalizedDeviceVolume(): Double {
        val audioManager = getSystemService(Context.AUDIO_SERVICE) as? AudioManager ?: return 1.0
        val maxVol = audioManager.getStreamMaxVolume(AudioManager.STREAM_MUSIC)
        if (maxVol <= 0) return 1.0
        val curVol = audioManager.getStreamVolume(AudioManager.STREAM_MUSIC).coerceIn(0, maxVol)
        return (curVol.toDouble() / maxVol.toDouble()).coerceIn(0.0, 1.0)
    }

    private fun readDeviceTimeZoneInfoMap(): Map<String, Any> {
        val tz = TimeZone.getDefault()
        val nowMillis = System.currentTimeMillis()
        val nowDate = Date(nowMillis)
        val isDst = tz.inDaylightTime(nowDate)
        val zoneId = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            runCatching { ZoneId.systemDefault().id }.getOrDefault(tz.id)
        } else {
            tz.id
        }
        val observesDst = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            runCatching { !ZoneId.systemDefault().rules.isFixedOffset }
                .getOrDefault(tz.observesDaylightTime())
        } else {
            tz.observesDaylightTime()
        }
        val shortAbbr = tz.getDisplayName(isDst, TimeZone.SHORT, Locale.getDefault()) ?: ""
        val offsetMinutes = tz.getOffset(nowMillis) / 60_000
        return mapOf(
            "zoneId" to zoneId,
            "abbreviation" to shortAbbr,
            "utcOffsetMinutes" to offsetMinutes,
            "isDaylightSaving" to isDst,
            "observesDaylightSaving" to observesDst,
        )
    }

    private fun pushCurrentDeviceTimeZoneToFlutter() {
        val snapshot = readDeviceTimeZoneInfoMap()
        mainHandler.post {
            voiceMethodChannel?.invokeMethod("onDeviceTimeZoneChanged", snapshot)
        }
    }

    private fun pushCurrentFocusOrDndToFlutter() {
        val status = RousegridAlarmScheduler.readFocusOrDoNotDisturbMap(applicationContext)
        mainHandler.post {
            voiceMethodChannel?.invokeMethod("onFocusOrDndChanged", status)
        }
    }

    private fun pushCurrentDeviceVolumeToFlutter() {
        val normalized = readNormalizedDeviceVolume()
        mainHandler.post {
            voiceMethodChannel?.invokeMethod("onDeviceVolumeChanged", normalized)
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        captureAlarmTriggerFromIntent(intent)
    }

    private fun captureAlarmTriggerFromIntent(incoming: Intent?) {
        if (incoming?.getBooleanExtra(RousegridAlarmReceiver.EXTRA_ALARM_TRIGGERED, false) == true) {
            incoming.removeExtra(RousegridAlarmReceiver.EXTRA_ALARM_TRIGGERED)
            if (RousegridAlarmScheduler.isFocusOrDoNotDisturbActive(applicationContext)) {
                pendingNativeAlarmLaunch = false
                stopAllOutput()
                return
            }
            pendingNativeAlarmLaunch = true
            mainHandler.post {
                voiceMethodChannel?.invokeMethod("onNativeAlarmTriggered", null)
            }
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val channel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            CHANNEL_NAME,
        )
        voiceMethodChannel = channel
        channel.setMethodCallHandler { call, result ->
            handleCall(call, result)
        }
    }

    private fun initTtsIfNeeded() {
        if (tts != null) return
        tts = TextToSpeech(applicationContext) { status ->
            ttsReady = (status == TextToSpeech.SUCCESS)
            tts?.setAudioAttributes(playbackAudioAttributes)
            tts?.setOnUtteranceProgressListener(
                object : UtteranceProgressListener() {
                    override fun onStart(utteranceId: String?) {}

                    override fun onDone(utteranceId: String?) {
                        if (utteranceId != null && utteranceId == activeUtteranceId) {
                            activeUtteranceId = null
                            completePendingPlayback()
                        }
                    }

                    @Deprecated("Deprecated in Java")
                    override fun onError(utteranceId: String?) {
                        if (utteranceId != null && utteranceId == activeUtteranceId) {
                            activeUtteranceId = null
                            completePendingPlayback()
                        }
                    }

                    override fun onError(utteranceId: String?, errorCode: Int) {
                        if (utteranceId != null && utteranceId == activeUtteranceId) {
                            activeUtteranceId = null
                            completePendingPlayback()
                        }
                    }

                    override fun onStop(utteranceId: String?, interrupted: Boolean) {
                        if (utteranceId != null && utteranceId == activeUtteranceId) {
                            activeUtteranceId = null
                            completePendingPlayback()
                        }
                    }
                },
            )
            val pending = pendingUtterance
            pendingUtterance = null
            if (ttsReady && pending != null) {
                speakWithBestFemaleVoice(pending.first, pending.second)
            } else if (!ttsReady) {
                completePendingPlayback()
            }
        }
    }

    @Synchronized
    private fun completePendingPlayback() {
        val callback = pendingPlaybackResult ?: return
        pendingPlaybackResult = null
        mainHandler.post {
            callback.success(null)
        }
    }

    private fun deviceProtectedContext(): Context {
        return applicationContext.createDeviceProtectedStorageContext() ?: applicationContext
    }

    private fun isAllowedStorageKey(key: String?): Boolean {
        return !key.isNullOrBlank() && key.startsWith("rousegrid.") && key.length <= 128
    }

    private fun safeCacheFile(filename: String): File? {
        val baseName = File(filename).name
        if (baseName != filename || !CACHE_FILENAME_REGEX.matches(filename)) {
            return null
        }
        val dir = File(deviceProtectedContext().filesDir, "voice_cache")
        if (!dir.exists()) {
            dir.mkdirs()
        }
        return File(dir, baseName)
    }

    private fun getOrCreateAesSecretKey(): SecretKey {
        val ks = KeyStore.getInstance(ANDROID_KEYSTORE).apply { load(null) }
        val existing = ks.getEntry(KEYSTORE_ALIAS, null) as? KeyStore.SecretKeyEntry
        if (existing != null) {
            return existing.secretKey
        }
        val keyGen = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, ANDROID_KEYSTORE)
        val spec = KeyGenParameterSpec.Builder(
            KEYSTORE_ALIAS,
            KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT,
        )
            .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
            .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
            .setKeySize(256)
            .build()
        keyGen.init(spec)
        return keyGen.generateKey()
    }

    private fun readKeystoreSecret(key: String): String? {
        return try {
            val prefs = applicationContext.getSharedPreferences(SECURE_PREFS_NAME, Context.MODE_PRIVATE)
            val blob = prefs.getString(key, null) ?: return null
            val parts = blob.split(":", limit = 2)
            if (parts.size != 2) return null
            val iv = Base64.decode(parts[0], Base64.NO_WRAP)
            val cipherBytes = Base64.decode(parts[1], Base64.NO_WRAP)
            val cipher = Cipher.getInstance("AES/GCM/NoPadding")
            cipher.init(Cipher.DECRYPT_MODE, getOrCreateAesSecretKey(), GCMParameterSpec(128, iv))
            String(cipher.doFinal(cipherBytes), Charsets.UTF_8)
        } catch (_: Exception) {
            null
        }
    }

    private fun writeKeystoreSecret(key: String, value: String) {
        val prefs = applicationContext.getSharedPreferences(SECURE_PREFS_NAME, Context.MODE_PRIVATE)
        deviceProtectedContext()
            .getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .edit()
            .remove(key)
            .apply()
        val trimmed = value.trim()
        if (trimmed.isEmpty()) {
            prefs.edit().remove(key).apply()
            return
        }
        try {
            val cipher = Cipher.getInstance("AES/GCM/NoPadding")
            cipher.init(Cipher.ENCRYPT_MODE, getOrCreateAesSecretKey())
            val encrypted = cipher.doFinal(trimmed.toByteArray(Charsets.UTF_8))
            val encoded = Base64.encodeToString(cipher.iv, Base64.NO_WRAP) +
                ":" +
                Base64.encodeToString(encrypted, Base64.NO_WRAP)
            prefs.edit().putString(key, encoded).apply()
        } catch (_: Exception) {
            prefs.edit().remove(key).apply()
        }
    }

    private fun clearAllLocalData() {
        stopAllOutput()
        cancelAndroidDailyAlarm()
        deviceProtectedContext()
            .getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .edit()
            .clear()
            .apply()
        applicationContext
            .getSharedPreferences(SECURE_PREFS_NAME, Context.MODE_PRIVATE)
            .edit()
            .clear()
            .apply()
        try {
            val ks = KeyStore.getInstance(ANDROID_KEYSTORE).apply { load(null) }
            if (ks.containsAlias(KEYSTORE_ALIAS)) {
                ks.deleteEntry(KEYSTORE_ALIAS)
            }
        } catch (_: Exception) {
        }
        val cacheDir = File(deviceProtectedContext().filesDir, "voice_cache")
        cacheDir.listFiles()?.forEach { file ->
            if (file.isFile && file.name.endsWith(".wav")) {
                file.delete()
            }
        }
        val tempPlayback = File(deviceProtectedContext().cacheDir, "active_playback.wav")
        if (tempPlayback.exists()) {
            tempPlayback.delete()
        }
    }

    private fun handleCall(call: MethodCall, result: MethodChannel.Result) {
        val waitForCompletion = call.argument<Boolean>("waitForCompletion") ?: false

        when (call.method) {
            "loadString" -> {
                val key = call.argument<String>("key")
                if (!isAllowedStorageKey(key)) {
                    result.success(null)
                    return
                }
                val prefs = deviceProtectedContext().getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                result.success(prefs.getString(key, null))
            }

            "saveString" -> {
                val key = call.argument<String>("key")
                val value = call.argument<String>("value")
                if (!isAllowedStorageKey(key) || value == null) {
                    result.error("INVALID_ARGS", "Invalid or disallowed storage key", null)
                    return
                }
                val prefs = deviceProtectedContext().getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                if (value.isEmpty()) {
                    prefs.edit().remove(key).apply()
                } else {
                    prefs.edit().putString(key, value).apply()
                }
                result.success(null)
            }

            "loadSecret" -> {
                val key = call.argument<String>("key")
                if (!isAllowedStorageKey(key)) {
                    result.success(null)
                    return
                }
                result.success(readKeystoreSecret(key!!))
            }

            "saveSecret" -> {
                val key = call.argument<String>("key")
                val value = call.argument<String>("value")
                if (!isAllowedStorageKey(key) || value == null) {
                    result.error("INVALID_ARGS", "Invalid or disallowed secret key", null)
                    return
                }
                writeKeystoreSecret(key!!, value)
                result.success(null)
            }

            "clearLocalData" -> {
                clearAllLocalData()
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
                if (file == null || bytes == null || bytes.size > MAX_WAV_BYTES) {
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
                if (bytes == null || bytes.size > MAX_WAV_BYTES) {
                    result.error("INVALID_ARGS", "Missing or oversized WAV bytes", null)
                    return
                }
                try {
                    stopAudioPlaybackOnly()
                    val tempFile = File(deviceProtectedContext().cacheDir, "active_playback.wav")
                    FileOutputStream(tempFile).use { it.write(bytes) }
                    playAudioFileOnSpeaker(tempFile, waitForCompletion, result)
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
                    playAudioFileOnSpeaker(file, waitForCompletion, result)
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
                stopAudioPlaybackOnly()
                initTtsIfNeeded()
                if (waitForCompletion) {
                    synchronized(this) {
                        pendingPlaybackResult = result
                    }
                }
                if (ttsReady) {
                    speakWithBestFemaleVoice(text, bcp47Tag)
                } else {
                    pendingUtterance = Triple(text, bcp47Tag, waitForCompletion)
                }
                if (!waitForCompletion) {
                    result.success(null)
                }
            }

            "triggerVibrationPulse" -> {
                val durationMs = (call.argument<Number>("durationMs")?.toLong() ?: 280L)
                triggerAlarmVibrationPulse(durationMs)
                result.success(null)
            }

            "stopVibration" -> {
                cancelVibration()
                result.success(null)
            }

            "stopPlayback" -> {
                stopAllOutput()
                result.success(null)
            }

            "scheduleNativeDailyAlarm" -> {
                val hour = call.argument<Int>("hour") ?: -1
                val minute = call.argument<Int>("minute") ?: -1
                val targetEpochMillis = (call.argument<Number>("targetEpochMillis"))?.toLong()
                if (hour !in 0..23 || minute !in 0..59) {
                    result.error("INVALID_ARGS", "Invalid hour or minute", null)
                    return
                }
                val notifGranted = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED
                } else {
                    true
                }
                if (!notifGranted && !requestedPostNotificationsInSession && Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    requestedPostNotificationsInSession = true
                    requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), REQ_POST_NOTIFICATIONS)
                }
                val scheduleRes = RousegridAlarmScheduler.scheduleNextDailyAlarm(
                    applicationContext,
                    hour,
                    minute,
                    targetEpochMillis,
                )
                val exactDenied = scheduleRes["permissionDenied"] == true
                result.success(
                    mapOf(
                        "osScheduled" to (scheduleRes["osScheduled"] == true),
                        "permissionDenied" to (exactDenied || !notifGranted),
                    ),
                )
            }

            "cancelNativeDailyAlarm" -> {
                RousegridAlarmScheduler.cancelDailyAlarm(applicationContext)
                result.success(null)
            }

            "openOsAlarmPermissionSettings" -> {
                openAndroidAlarmOrNotificationSettings()
                result.success(null)
            }

            "getDeviceVolumeLevel" -> {
                result.success(readNormalizedDeviceVolume())
            }

            "getDeviceTimeZoneInfo" -> {
                result.success(readDeviceTimeZoneInfoMap())
            }

            "getFocusOrDndStatus" -> {
                result.success(RousegridAlarmScheduler.readFocusOrDoNotDisturbMap(applicationContext))
            }

            "getMarkdownSyncStatus" -> {
                result.success(markdownSyncManager.currentStatusMap())
            }

            "writeMarkdownPresetMessages" -> {
                val markdown = call.argument<String>("markdown") ?: ""
                if (markdown.isBlank()) {
                    result.error("INVALID_ARGS", "Missing markdown content", null)
                    return
                }
                markdownCallExecutor.execute {
                    val status = markdownSyncManager.writeMarkdown(markdown)
                    mainHandler.post { result.success(status) }
                }
            }

            "syncMarkdownPresetNow" -> {
                val seed = call.argument<String>("seedMarkdown")
                markdownCallExecutor.execute {
                    val status = markdownSyncManager.syncNow(seed)
                    mainHandler.post { result.success(status) }
                }
            }

            "chooseMarkdownSyncFolder" -> {
                if (pendingFolderPickResult != null) {
                    result.error("BUSY", "Folder picker already open", null)
                    return
                }
                pendingFolderPickResult = result
                pendingFolderPickSeedMarkdown = call.argument<String>("seedMarkdown") ?: ""
                try {
                    val pickerIntent = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE).apply {
                        addFlags(
                            Intent.FLAG_GRANT_READ_URI_PERMISSION or
                                Intent.FLAG_GRANT_WRITE_URI_PERMISSION or
                                Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION or
                                Intent.FLAG_GRANT_PREFIX_URI_PERMISSION,
                        )
                    }
                    @Suppress("DEPRECATION")
                    startActivityForResult(pickerIntent, REQ_OPEN_MARKDOWN_FOLDER_TREE)
                } catch (e: Exception) {
                    pendingFolderPickResult = null
                    result.error("PICKER_ERROR", e.message, null)
                }
            }

            "resetMarkdownSyncFolderToDefault" -> {
                val markdown = call.argument<String>("markdown") ?: ""
                markdownCallExecutor.execute {
                    val status = markdownSyncManager.resetToDefaultDocumentsFolder(markdown)
                    mainHandler.post { result.success(status) }
                }
            }

            "exportOfflineBackup" -> {
                if (pendingExportBackupResult != null) {
                    result.error("BUSY", "Backup export dialog already open", null)
                    return
                }
                val jsonContent = call.argument<String>("jsonContent") ?: ""
                val suggestedFileName =
                    (call.argument<String>("suggestedFileName")?.trim()?.takeIf { it.isNotEmpty() })
                        ?: "rousegrid-backup.json"
                if (jsonContent.isBlank()) {
                    result.error("INVALID_ARGS", "Missing backup payload", null)
                    return
                }
                pendingExportBackupResult = result
                pendingExportBackupPayload = jsonContent
                try {
                    val exportIntent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                        addCategory(Intent.CATEGORY_OPENABLE)
                        type = "application/json"
                        putExtra(Intent.EXTRA_TITLE, suggestedFileName)
                    }
                    @Suppress("DEPRECATION")
                    startActivityForResult(exportIntent, REQ_EXPORT_OFFLINE_BACKUP)
                } catch (e: Exception) {
                    pendingExportBackupResult = null
                    pendingExportBackupPayload = ""
                    result.error("PICKER_ERROR", e.message, null)
                }
            }

            "importOfflineBackup" -> {
                if (pendingImportBackupResult != null) {
                    result.error("BUSY", "Backup import dialog already open", null)
                    return
                }
                pendingImportBackupResult = result
                try {
                    val importIntent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                        addCategory(Intent.CATEGORY_OPENABLE)
                        type = "*/*"
                        putExtra(
                            Intent.EXTRA_MIME_TYPES,
                            arrayOf("application/json", "text/markdown", "text/plain"),
                        )
                    }
                    @Suppress("DEPRECATION")
                    startActivityForResult(importIntent, REQ_IMPORT_OFFLINE_BACKUP)
                } catch (e: Exception) {
                    pendingImportBackupResult = null
                    result.error("PICKER_ERROR", e.message, null)
                }
            }

            "consumePendingAlarmTrigger" -> {
                if (RousegridAlarmScheduler.isFocusOrDoNotDisturbActive(applicationContext)) {
                    pendingNativeAlarmLaunch = false
                    result.success(false)
                    return
                }
                val wasPending = pendingNativeAlarmLaunch
                pendingNativeAlarmLaunch = false
                result.success(wasPending)
            }

            else -> result.notImplemented()
        }
    }

    private fun playAudioFileOnSpeaker(
        file: File,
        waitForCompletion: Boolean,
        result: MethodChannel.Result,
    ) {
        stopAudioPlaybackOnly()
        val player = MediaPlayer()
        player.setAudioAttributes(playbackAudioAttributes)
        player.setVolume(1.0f, 1.0f)
        player.setDataSource(file.absolutePath)
        player.prepare()
        if (waitForCompletion) {
            synchronized(this) {
                pendingPlaybackResult = result
            }
        }
        player.setOnCompletionListener { mp ->
            val wasActive = (mediaPlayer === mp)
            mp.release()
            if (wasActive) {
                mediaPlayer = null
                completePendingPlayback()
            }
        }
        player.setOnErrorListener { mp, _, _ ->
            val wasActive = (mediaPlayer === mp)
            mp.release()
            if (wasActive) {
                mediaPlayer = null
                completePendingPlayback()
            }
            true
        }
        player.start()
        mediaPlayer = player
        if (!waitForCompletion) {
            result.success(null)
        }
    }

    private fun speakWithBestFemaleVoice(text: String, bcp47Tag: String) {
        val engine = tts ?: run {
            completePendingPlayback()
            return
        }
        val targetLocale = Locale.forLanguageTag(bcp47Tag)
        engine.setAudioAttributes(playbackAudioAttributes)
        val bestVoice = selectBestFemaleVoice(engine, targetLocale)
        if (bestVoice != null) {
            engine.voice = bestVoice
        } else {
            engine.language = targetLocale
        }
        engine.setSpeechRate(0.96f)
        engine.setPitch(1.03f)
        val utteranceId = "rousegrid_" + UUID.randomUUID().toString()
        activeUtteranceId = utteranceId
        val params = Bundle().apply {
            putInt(TextToSpeech.Engine.KEY_PARAM_STREAM, AudioManager.STREAM_MUSIC)
            putFloat(TextToSpeech.Engine.KEY_PARAM_VOLUME, 1.0f)
        }
        val code = engine.speak(text, TextToSpeech.QUEUE_FLUSH, params, utteranceId)
        if (code == TextToSpeech.ERROR) {
            activeUtteranceId = null
            completePendingPlayback()
        }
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
                (featuresJoined.contains("male") && !featuresJoined.contains("female"))
            ) {
                score -= 80
            }
            score
        }
    }

    private fun cancelAndroidDailyAlarm() {
        RousegridAlarmScheduler.cancelDailyAlarm(applicationContext)
    }

    private fun resolveVibrator(): Vibrator? {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            val vm = getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as? VibratorManager
            vm?.defaultVibrator
        } else {
            @Suppress("DEPRECATION")
            getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
        }
    }

    private fun triggerAlarmVibrationPulse(durationMs: Long = 280L) {
        try {
            if (RousegridAlarmScheduler.isFocusOrDoNotDisturbActive(applicationContext)) return
            val vibrator = resolveVibrator() ?: return
            if (!vibrator.hasVibrator()) return
            val clampedMs = durationMs.coerceIn(80L, 1000L)
            // Emit strictly 1 single vibration per audible alarm tone (1 vibration per time).
            val effect = if (vibrator.hasAmplitudeControl()) {
                VibrationEffect.createOneShot(clampedMs, 255)
            } else {
                VibrationEffect.createOneShot(clampedMs, VibrationEffect.DEFAULT_AMPLITUDE)
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                val attrs = VibrationAttributes.createForUsage(VibrationAttributes.USAGE_ALARM)
                vibrator.vibrate(effect, attrs)
            } else {
                @Suppress("DEPRECATION")
                vibrator.vibrate(effect, vibrationAudioAttributes)
            }
        } catch (_: Exception) {
        }
    }

    private fun cancelVibration() {
        try {
            resolveVibrator()?.cancel()
        } catch (_: Exception) {
        }
    }

    /**
     * Stops active speaker playback (`MediaPlayer` / `TextToSpeech`) before starting the next
     * audio segment WITHOUT cancelling an active concurrent vibration pulse or dismissing the
     * ongoing alarm notification (`Audible + Vibration` mode).
     */
    private fun stopAudioPlaybackOnly() {
        pendingUtterance = null
        activeUtteranceId = null
        mediaPlayer?.let { player ->
            try {
                player.setOnCompletionListener(null)
                player.setOnErrorListener(null)
                if (player.isPlaying) {
                    player.stop()
                }
            } catch (_: Exception) {
            }
            player.release()
        }
        mediaPlayer = null
        tts?.stop()
        completePendingPlayback()
    }

    private fun stopAllOutput() {
        RousegridAlarmScheduler.dismissAlarmNotification(applicationContext)
        cancelVibration()
        stopAudioPlaybackOnly()
    }

    @Suppress("DEPRECATION")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == REQ_OPEN_MARKDOWN_FOLDER_TREE) {
            val callback = pendingFolderPickResult
            val seed = pendingFolderPickSeedMarkdown
            pendingFolderPickResult = null
            pendingFolderPickSeedMarkdown = ""
            if (callback == null) return
            val treeUri = if (resultCode == Activity.RESULT_OK) data?.data else null
            if (treeUri == null) {
                callback.success(null)
                return
            }
            markdownCallExecutor.execute {
                val status = markdownSyncManager.onSafFolderPicked(treeUri, seed)
                mainHandler.post { callback.success(status) }
            }
        } else if (requestCode == REQ_EXPORT_OFFLINE_BACKUP) {
            val callback = pendingExportBackupResult
            val payload = pendingExportBackupPayload
            pendingExportBackupResult = null
            pendingExportBackupPayload = ""
            if (callback == null) return
            val docUri = if (resultCode == Activity.RESULT_OK) data?.data else null
            if (docUri == null) {
                callback.success(null)
                return
            }
            markdownCallExecutor.execute {
                val ok = writeBackupToSafUri(docUri, payload)
                mainHandler.post { callback.success(ok) }
            }
        } else if (requestCode == REQ_IMPORT_OFFLINE_BACKUP) {
            val callback = pendingImportBackupResult
            pendingImportBackupResult = null
            if (callback == null) return
            val docUri = if (resultCode == Activity.RESULT_OK) data?.data else null
            if (docUri == null) {
                callback.success(null)
                return
            }
            markdownCallExecutor.execute {
                try {
                    val text = readBoundedUtf8FromSafUri(docUri, MAX_PORTABILITY_IMPORT_BYTES)
                    mainHandler.post { callback.success(text) }
                } catch (e: IllegalArgumentException) {
                    mainHandler.post { callback.error("PAYLOAD_TOO_LARGE", e.message, null) }
                } catch (e: Exception) {
                    mainHandler.post { callback.error("IO_ERROR", e.message, null) }
                }
            }
        }
    }

    private fun writeBackupToSafUri(uri: Uri, content: String): Boolean {
        val bytes = content.toByteArray(Charsets.UTF_8)
        val modes = listOf("wt", "rwt", "w")
        for (mode in modes) {
            try {
                contentResolver.openOutputStream(uri, mode)?.use { out ->
                    out.write(bytes)
                    out.flush()
                    return true
                }
            } catch (_: IllegalArgumentException) {
            } catch (_: Exception) {
                return false
            }
        }
        return try {
            contentResolver.openOutputStream(uri)?.use { out ->
                out.write(bytes)
                out.flush()
                true
            } ?: false
        } catch (_: Exception) {
            false
        }
    }

    private fun readBoundedUtf8FromSafUri(uri: Uri, maxBytes: Int): String {
        contentResolver.openInputStream(uri)?.use { input ->
            val buffer = ByteArray(8192)
            val out = java.io.ByteArrayOutputStream()
            var total = 0
            while (true) {
                val read = input.read(buffer)
                if (read < 0) break
                total += read
                if (total > maxBytes) {
                    throw IllegalArgumentException("Selected backup exceeds 2 MB limit.")
                }
                out.write(buffer, 0, read)
            }
            return String(out.toByteArray(), Charsets.UTF_8)
        }
        throw java.io.IOException("Unable to open selected backup document.")
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == REQ_POST_NOTIFICATIONS) {
            RousegridAlarmScheduler.rescheduleStoredDailyAlarmIfEnabled(applicationContext)
        }
    }

    private fun openAndroidAlarmOrNotificationSettings() {
        val am = getSystemService(Context.ALARM_SERVICE) as? AlarmManager
        val needsExactAlarm =
            Build.VERSION.SDK_INT >= Build.VERSION_CODES.S && am != null && !am.canScheduleExactAlarms()
        val needsNotifications =
            Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
                checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED

        if (needsExactAlarm && Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            try {
                val exactIntent = Intent(
                    Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM,
                    Uri.parse("package:$packageName"),
                ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                startActivity(exactIntent)
                return
            } catch (_: Exception) {
            }
        }

        if (needsNotifications) {
            try {
                val notifIntent = Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                    .putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                startActivity(notifIntent)
                return
            } catch (_: Exception) {
            }
        }

        try {
            val detailsIntent = Intent(
                Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                Uri.parse("package:$packageName"),
            ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            startActivity(detailsIntent)
        } catch (_: Exception) {
        }
    }

    override fun onDestroy() {
        unregisterVolumeChangeReceiverIfNeeded()
        unregisterClockAndTimezoneReceiverIfNeeded()
        markdownSyncManager.shutdown()
        markdownCallExecutor.shutdownNow()
        stopAllOutput()
        tts?.shutdown()
        tts = null
        super.onDestroy()
    }

    companion object {
        private const val CHANNEL_NAME = "com.crispvanelabs.rousegrid/voice"
        private const val VOLUME_CHANGED_BROADCAST_ACTION = "android.media.VOLUME_CHANGED_ACTION"
        private const val PREFS_NAME = "rousegrid_local_prefs"
        private const val SECURE_PREFS_NAME = "rousegrid_credential_encrypted_prefs"
        private const val ANDROID_KEYSTORE = "AndroidKeyStore"
        private const val KEYSTORE_ALIAS = "rousegrid_secret_aes_v1"
        private const val REQ_POST_NOTIFICATIONS = 8809
        private const val REQ_OPEN_MARKDOWN_FOLDER_TREE = 8810
        private const val REQ_EXPORT_OFFLINE_BACKUP = 8811
        private const val REQ_IMPORT_OFFLINE_BACKUP = 8812
        private const val MAX_PORTABILITY_IMPORT_BYTES = 2 * 1024 * 1024
        private const val MAX_WAV_BYTES = 10 * 1024 * 1024
        private val CACHE_FILENAME_REGEX = Regex("^kore_[A-Za-z0-9_-]+_[0-9a-f]{16}\\.wav$")
    }
}
