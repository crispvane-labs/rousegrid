package com.crispvanelabs.rousegrid

import android.content.ContentUris
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.database.ContentObserver
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.provider.DocumentsContract
import android.provider.MediaStore
import java.io.File
import java.security.MessageDigest
import java.util.concurrent.Executors
import java.util.concurrent.ScheduledExecutorService
import java.util.concurrent.ScheduledFuture
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicBoolean

/**
 * Diemleaf-style `'Markdown Notes Folder & Live Sync'` engine for Rousegrid:
 * - Saves `'Preset Spoken Reminder Message'` entries as `Rousegrid_Alarm_Preset_Spoken_Reminder_Message.md`
 *   in the default device `Documents` folder (`Documents/Rousegrid_Alarm_Preset_Spoken_Reminder_Message.md`).
 * - Supports user-selected Cloud Drive or local folders via Android Storage Access Framework
 *   (`Intent.ACTION_OPEN_DOCUMENT_TREE` for Google Drive, OneDrive, Dropbox, Nextcloud, etc.)
 *   with strict single-file reuse (never duplicating files).
 * - Runs bidirectional live sync with `< 1 second` (`500 ms`) non-overlapping background polling
 *   plus `ContentObserver` change notifications.
 */
class RousegridMarkdownSyncManager(
    context: Context,
    private val onExternalMarkdownSynced: (Map<String, Any?>) -> Unit,
) {
    private val appContext: Context = context.applicationContext ?: context
    private val mainHandler = Handler(Looper.getMainLooper())
    private val ioLock = Any()
    private val pollInFlight = AtomicBoolean(false)

    private var scheduler: ScheduledExecutorService? = null
    private var pollFuture: ScheduledFuture<*>? = null
    private var contentObserver: ContentObserver? = null

    @Volatile
    private var lastKnownSha256: String = ""
    @Volatile
    private var lastObservedStamp: String = ""
    @Volatile
    private var lastPollMicros: Long = 0L
    @Volatile
    private var lastSyncedEpochMs: Long? = null
    @Volatile
    private var lastWarningMessage: String? = null

    private fun prefs() =
        RousegridAlarmScheduler.deviceProtectedContext(appContext)
            .getSharedPreferences(RousegridAlarmScheduler.PREFS_NAME, Context.MODE_PRIVATE)

    private fun storedSafTreeUri(): Uri? {
        val raw = prefs().getString(KEY_SAF_TREE_URI, null)?.trim()
        if (raw.isNullOrEmpty()) return null
        return runCatching { Uri.parse(raw) }.getOrNull()
    }

    private fun hasPersistedReadWriteGrant(treeUri: Uri): Boolean {
        return runCatching {
            appContext.contentResolver.persistedUriPermissions.any { perm ->
                perm.uri == treeUri && perm.isReadPermission && perm.isWritePermission
            }
        }.getOrDefault(false)
    }

    private fun describeSafTreeLabel(treeUri: Uri): String {
        val authority = treeUri.authority.orEmpty().lowercase()
        val providerPrefix = when {
            authority.contains("com.google.android.apps.docs") -> "Google Drive"
            authority.contains("onedrive") || authority.contains("microsoft") -> "OneDrive"
            authority.contains("dropbox") -> "Dropbox"
            authority.contains("nextcloud") -> "Nextcloud"
            authority.contains("externalstorage") -> "Device Storage"
            else -> "Cloud / Custom Folder"
        }
        val docId = runCatching { DocumentsContract.getTreeDocumentId(treeUri) }.getOrDefault("")
        val tail = docId.substringAfter(':', docId).trim('/').ifBlank { CANONICAL_TITLE }
        return "$providerPrefix: $tail"
    }

    fun startLivePolling() {
        synchronized(this) {
            if (pollFuture?.isCancelled == false) return
            val exec = scheduler ?: Executors.newSingleThreadScheduledExecutor { r ->
                Thread(r, "rousegrid-md-livesync").apply { isDaemon = true }
            }.also { scheduler = it }

            registerActiveContentObserver()
            pollFuture = exec.scheduleWithFixedDelay(
                { pollOnceIfIdle(forceRead = false) },
                LIVE_POLL_INTERVAL_MS,
                LIVE_POLL_INTERVAL_MS,
                TimeUnit.MILLISECONDS,
            )
        }
    }

    fun stopLivePolling() {
        synchronized(this) {
            pollFuture?.cancel(false)
            pollFuture = null
            unregisterContentObserver()
        }
    }

    fun shutdown() {
        stopLivePolling()
        synchronized(this) {
            scheduler?.shutdownNow()
            scheduler = null
        }
    }

    private fun registerActiveContentObserver() {
        unregisterContentObserver()
        val obs = object : ContentObserver(mainHandler) {
            override fun onChange(selfChange: Boolean) {
                scheduler?.execute { pollOnceIfIdle(forceRead = true) }
            }
        }
        contentObserver = obs
        runCatching {
            val safUri = storedSafTreeUri()
            if (safUri != null && hasPersistedReadWriteGrant(safUri)) {
                val treeDocId = DocumentsContract.getTreeDocumentId(safUri)
                val childrenUri = DocumentsContract.buildChildDocumentsUriUsingTree(safUri, treeDocId)
                appContext.contentResolver.registerContentObserver(childrenUri, true, obs)
            } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                appContext.contentResolver.registerContentObserver(
                    MediaStore.Files.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY),
                    true,
                    obs,
                )
            }
        }
    }

    private fun unregisterContentObserver() {
        val obs = contentObserver ?: return
        contentObserver = null
        runCatching {
            appContext.contentResolver.unregisterContentObserver(obs)
        }
    }

    /**
     * Called when the user selects a folder via `Intent.ACTION_OPEN_DOCUMENT_TREE`.
     * Persists URI permissions, switches live watching to that folder, and either
     * imports an existing `Rousegrid_Alarm_Preset_Spoken_Reminder_Message.md` from that
     * folder or seeds it with [currentMarkdownFallback].
     */
    fun onSafFolderPicked(treeUri: Uri, currentMarkdownFallback: String): Map<String, Any?> {
        val takeFlags = Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION
        runCatching {
            appContext.contentResolver.takePersistableUriPermission(treeUri, takeFlags)
        }
        val label = describeSafTreeLabel(treeUri)
        prefs().edit()
            .putString(KEY_SAF_TREE_URI, treeUri.toString())
            .putString(KEY_SAF_FOLDER_LABEL, label)
            .apply()
        lastWarningMessage = null
        registerActiveContentObserver()

        synchronized(ioLock) {
            val existing = readFromSafTreeLocked(treeUri)
            return if (!existing.isNullOrBlank()) {
                lastKnownSha256 = sha256Hex(existing)
                lastSyncedEpochMs = System.currentTimeMillis()
                buildStatusMap(markdownContent = existing)
            } else {
                writeToSafTreeLocked(treeUri, currentMarkdownFallback)
                lastKnownSha256 = sha256Hex(currentMarkdownFallback)
                lastSyncedEpochMs = System.currentTimeMillis()
                buildStatusMap(markdownContent = currentMarkdownFallback)
            }
        }
    }

    fun resetToDefaultDocumentsFolder(currentMarkdown: String): Map<String, Any?> {
        val oldUri = storedSafTreeUri()
        if (oldUri != null) {
            runCatching {
                appContext.contentResolver.releasePersistableUriPermission(
                    oldUri,
                    Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION,
                )
            }
        }
        prefs().edit()
            .remove(KEY_SAF_TREE_URI)
            .remove(KEY_SAF_FOLDER_LABEL)
            .apply()
        lastWarningMessage = null
        registerActiveContentObserver()
        return writeMarkdown(currentMarkdown)
    }

    fun writeMarkdown(markdown: String): Map<String, Any?> {
        synchronized(ioLock) {
            val safUri = storedSafTreeUri()
            if (safUri != null) {
                if (hasPersistedReadWriteGrant(safUri) && writeToSafTreeLocked(safUri, markdown)) {
                    lastWarningMessage = null
                    lastKnownSha256 = sha256Hex(markdown)
                    lastSyncedEpochMs = System.currentTimeMillis()
                    writeAppMirrorFile(markdown)
                    return buildStatusMap(markdownContent = markdown)
                } else {
                    lastWarningMessage =
                        "Cloud folder permission expired — switched back to default Documents folder."
                    prefs().edit().remove(KEY_SAF_TREE_URI).remove(KEY_SAF_FOLDER_LABEL).apply()
                }
            }
            writeDefaultDocumentsLocked(markdown)
            lastKnownSha256 = sha256Hex(markdown)
            lastSyncedEpochMs = System.currentTimeMillis()
            return buildStatusMap(markdownContent = markdown)
        }
    }

    fun syncNow(seedMarkdownIfMissing: String?): Map<String, Any?> {
        synchronized(ioLock) {
            val startNs = System.nanoTime()
            val content = readActiveMarkdownLocked()
            lastPollMicros = (System.nanoTime() - startNs) / 1_000L
            if (!content.isNullOrBlank()) {
                lastKnownSha256 = sha256Hex(content)
                lastSyncedEpochMs = System.currentTimeMillis()
                return buildStatusMap(markdownContent = content)
            }
            if (!seedMarkdownIfMissing.isNullOrBlank()) {
                return writeMarkdown(seedMarkdownIfMissing)
            }
            return buildStatusMap(markdownContent = null)
        }
    }

    fun currentStatusMap(): Map<String, Any?> = buildStatusMap(markdownContent = null)

    private fun pollOnceIfIdle(forceRead: Boolean) {
        if (!pollInFlight.compareAndSet(false, true)) return
        try {
            val startNs = System.nanoTime()
            var externalPayload: Map<String, Any?>? = null
            synchronized(ioLock) {
                val stamp = peekActiveMetadataStampLocked()
                val elapsedMicros = (System.nanoTime() - startNs) / 1_000L
                lastPollMicros = elapsedMicros

                if (forceRead || stamp.isEmpty() || stamp != lastObservedStamp) {
                    lastObservedStamp = stamp
                    val text = readActiveMarkdownLocked()
                    if (!text.isNullOrBlank()) {
                        val digest = sha256Hex(text)
                        if (digest != lastKnownSha256) {
                            lastKnownSha256 = digest
                            lastSyncedEpochMs = System.currentTimeMillis()
                            externalPayload = buildStatusMap(markdownContent = text)
                        }
                    }
                }
            }
            val payloadToEmit = externalPayload
            if (payloadToEmit != null) {
                mainHandler.post {
                    onExternalMarkdownSynced(payloadToEmit)
                }
            }
        } catch (_: Exception) {
        } finally {
            pollInFlight.set(false)
        }
    }

    private fun buildStatusMap(markdownContent: String?): Map<String, Any?> {
        val safUri = storedSafTreeUri()
        val isCustom = safUri != null && hasPersistedReadWriteGrant(safUri)
        val folderLabel = if (isCustom) {
            prefs().getString(KEY_SAF_FOLDER_LABEL, null)?.takeIf { it.isNotBlank() }
                ?: describeSafTreeLabel(safUri!!)
        } else {
            DEFAULT_DOCUMENTS_LABEL
        }
        return mapOf(
            "activeFolderLabel" to folderLabel,
            "fileName" to CANONICAL_FILENAME,
            "isCustomFolder" to isCustom,
            "isLiveSyncActive" to (pollFuture?.isCancelled == false),
            "pollIntervalMs" to LIVE_POLL_INTERVAL_MS.toInt(),
            "lastPollMicros" to lastPollMicros,
            "lastSyncedEpochMs" to lastSyncedEpochMs,
            "markdownContent" to markdownContent,
            "warningMessage" to lastWarningMessage,
        )
    }

    private fun readActiveMarkdownLocked(): String? {
        val safUri = storedSafTreeUri()
        if (safUri != null && hasPersistedReadWriteGrant(safUri)) {
            return readFromSafTreeLocked(safUri)
        }
        return readDefaultDocumentsLocked()
    }

    private fun peekActiveMetadataStampLocked(): String {
        val safUri = storedSafTreeUri()
        if (safUri != null && hasPersistedReadWriteGrant(safUri)) {
            val meta = findCanonicalSafDocumentLocked(safUri) ?: return "saf:none"
            return "saf:${meta.second}:${meta.third}"
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val mediaMeta = findMediaStoreDocumentsEntryLocked()
            if (mediaMeta != null) {
                return "ms:${mediaMeta.second}:${mediaMeta.third}"
            }
        }
        val mirror = appMirrorFile()
        return if (mirror.exists()) "file:${mirror.lastModified()}:${mirror.length()}" else "file:none"
    }

    // --- SAF Cloud Drive / Custom Folder Operations ---

    private fun findCanonicalSafDocumentLocked(treeUri: Uri): Triple<Uri, Long, Long>? {
        return try {
            val cr = appContext.contentResolver
            val treeDocId = DocumentsContract.getTreeDocumentId(treeUri)
            val childrenUri = DocumentsContract.buildChildDocumentsUriUsingTree(treeUri, treeDocId)
            val matches = mutableListOf<Triple<String, Long, Long>>()
            cr.query(
                childrenUri,
                arrayOf(
                    DocumentsContract.Document.COLUMN_DOCUMENT_ID,
                    DocumentsContract.Document.COLUMN_DISPLAY_NAME,
                    DocumentsContract.Document.COLUMN_MIME_TYPE,
                    DocumentsContract.Document.COLUMN_LAST_MODIFIED,
                    DocumentsContract.Document.COLUMN_SIZE,
                ),
                null,
                null,
                null,
            )?.use { cursor ->
                while (cursor.moveToNext()) {
                    val docId = cursor.getString(0) ?: continue
                    val name = cursor.getString(1) ?: continue
                    val mime = cursor.getString(2).orEmpty()
                    if (mime == DocumentsContract.Document.MIME_TYPE_DIR) continue
                    if (name.equals(CANONICAL_FILENAME, ignoreCase = true) ||
                        name.equals(CANONICAL_TITLE, ignoreCase = true) ||
                        name.equals("$CANONICAL_FILENAME.txt", ignoreCase = true)
                    ) {
                        val mod = if (cursor.isNull(3)) 0L else cursor.getLong(3)
                        val sz = if (cursor.isNull(4)) 0L else cursor.getLong(4)
                        matches.add(Triple(docId, mod, sz))
                    }
                }
            }
            if (matches.isEmpty()) return null
            // Keep most recently updated file as canonical; remove duplicates if cloud sync created extras.
            val primary = matches.maxByOrNull { it.second } ?: matches.first()
            if (matches.size > 1) {
                matches.filter { it.first != primary.first }.forEach { dup ->
                    val dupUri = DocumentsContract.buildDocumentUriUsingTree(treeUri, dup.first)
                    runCatching { DocumentsContract.deleteDocument(cr, dupUri) }
                }
            }
            val fileUri = DocumentsContract.buildDocumentUriUsingTree(treeUri, primary.first)
            Triple(fileUri, primary.second, primary.third)
        } catch (_: Exception) {
            null
        }
    }

    private fun readFromSafTreeLocked(treeUri: Uri): String? {
        val found = findCanonicalSafDocumentLocked(treeUri) ?: return null
        return runCatching {
            appContext.contentResolver.openInputStream(found.first)?.bufferedReader(Charsets.UTF_8)?.use {
                it.readText()
            }
        }.getOrNull()
    }

    private fun writeToSafTreeLocked(treeUri: Uri, content: String): Boolean {
        return try {
            val cr = appContext.contentResolver
            val existing = findCanonicalSafDocumentLocked(treeUri)?.first
            val targetUri = existing ?: run {
                val treeDocId = DocumentsContract.getTreeDocumentId(treeUri)
                val parentUri = DocumentsContract.buildDocumentUriUsingTree(treeUri, treeDocId)
                runCatching {
                    DocumentsContract.createDocument(cr, parentUri, "text/markdown", CANONICAL_FILENAME)
                }.getOrNull() ?: DocumentsContract.createDocument(
                    cr,
                    parentUri,
                    "text/plain",
                    CANONICAL_FILENAME,
                )
            } ?: return false

            writeTextToContentUri(targetUri, content)
            lastObservedStamp = peekActiveMetadataStampLocked()
            true
        } catch (_: Exception) {
            false
        }
    }

    // --- Default Device `Documents` Folder (`Documents/Rousegrid_Alarm_Preset_Spoken_Reminder_Message.md`) ---

    private fun findMediaStoreDocumentsEntryLocked(): Triple<Uri, Long, Long>? {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) return null
        return try {
            val collection = MediaStore.Files.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
            val projection = arrayOf(
                MediaStore.Files.FileColumns._ID,
                MediaStore.MediaColumns.DATE_MODIFIED,
                MediaStore.MediaColumns.SIZE,
                MediaStore.MediaColumns.DISPLAY_NAME,
            )
            val selection =
                "(${MediaStore.MediaColumns.DISPLAY_NAME} = ? OR ${MediaStore.MediaColumns.DISPLAY_NAME} = ?) AND " +
                    "${MediaStore.MediaColumns.RELATIVE_PATH} LIKE ?"
            val args = arrayOf(CANONICAL_FILENAME, CANONICAL_TITLE, "${Environment.DIRECTORY_DOCUMENTS}%")
            val matches = mutableListOf<Triple<Long, Long, Long>>()
            appContext.contentResolver.query(
                collection,
                projection,
                selection,
                args,
                "${MediaStore.MediaColumns.DATE_MODIFIED} DESC",
            )?.use { cursor ->
                while (cursor.moveToNext()) {
                    val id = cursor.getLong(0)
                    val dateModSec = if (cursor.isNull(1)) 0L else cursor.getLong(1)
                    val size = if (cursor.isNull(2)) 0L else cursor.getLong(2)
                    matches.add(Triple(id, dateModSec, size))
                }
            }
            if (matches.isEmpty()) return null
            val primary = matches.first()
            if (matches.size > 1) {
                matches.drop(1).forEach { dup ->
                    val dupUri = ContentUris.withAppendedId(collection, dup.first)
                    runCatching { appContext.contentResolver.delete(dupUri, null, null) }
                }
            }
            Triple(ContentUris.withAppendedId(collection, primary.first), primary.second, primary.third)
        } catch (_: Exception) {
            null
        }
    }

    private fun readDefaultDocumentsLocked(): String? {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val found = findMediaStoreDocumentsEntryLocked()
            if (found != null) {
                val text = runCatching {
                    appContext.contentResolver.openInputStream(found.first)?.bufferedReader(Charsets.UTF_8)?.use {
                        it.readText()
                    }
                }.getOrNull()
                if (!text.isNullOrBlank()) {
                    writeAppMirrorFile(text)
                    return text
                }
            }
        }
        val mirror = appMirrorFile()
        return if (mirror.exists()) {
            runCatching { mirror.readText(Charsets.UTF_8) }.getOrNull()
        } else {
            null
        }
    }

    private fun writeDefaultDocumentsLocked(content: String) {
        writeAppMirrorFile(content)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            runCatching {
                val cr = appContext.contentResolver
                val existingUri = findMediaStoreDocumentsEntryLocked()?.first
                val targetUri = existingUri ?: run {
                    val values = ContentValues().apply {
                        put(MediaStore.MediaColumns.DISPLAY_NAME, CANONICAL_FILENAME)
                        put(MediaStore.MediaColumns.MIME_TYPE, "text/markdown")
                        put(MediaStore.MediaColumns.RELATIVE_PATH, "${Environment.DIRECTORY_DOCUMENTS}/")
                    }
                    cr.insert(MediaStore.Files.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY), values)
                }
                if (targetUri != null) {
                    writeTextToContentUri(targetUri, content)
                }
            }
        }
        lastObservedStamp = peekActiveMetadataStampLocked()
    }

    private fun writeTextToContentUri(uri: Uri, content: String) {
        val bytes = content.toByteArray(Charsets.UTF_8)
        val cr = appContext.contentResolver
        // Try truncating mode ("wt" / "rwt") first; fall back to ("w") for Cloud Drive SAF providers
        // such as Google Drive that throw IllegalArgumentException on "wt".
        val stream = runCatching { cr.openOutputStream(uri, "wt") }.getOrNull()
            ?: runCatching { cr.openOutputStream(uri, "rwt") }.getOrNull()
            ?: cr.openOutputStream(uri, "w")
            ?: cr.openOutputStream(uri)
        stream?.use { out ->
            out.write(bytes)
            out.flush()
        }
    }

    private fun appMirrorFile(): File {
        val dir = appContext.getExternalFilesDir(Environment.DIRECTORY_DOCUMENTS)
            ?: File(appContext.filesDir, "Documents")
        if (!dir.exists()) {
            dir.mkdirs()
        }
        return File(dir, CANONICAL_FILENAME)
    }

    private fun writeAppMirrorFile(content: String) {
        runCatching {
            val target = appMirrorFile()
            val tmp = File(target.parentFile, ".${CANONICAL_FILENAME}.tmp")
            tmp.writeText(content, Charsets.UTF_8)
            if (!tmp.renameTo(target)) {
                target.writeText(content, Charsets.UTF_8)
                tmp.delete()
            }
        }
    }

    private fun sha256Hex(input: String): String {
        val digest = MessageDigest.getInstance("SHA-256").digest(input.toByteArray(Charsets.UTF_8))
        val sb = StringBuilder(digest.size * 2)
        for (b in digest) {
            sb.append(String.format("%02x", b))
        }
        return sb.toString()
    }

    companion object {
        const val CANONICAL_TITLE = "Rousegrid_Alarm_Preset_Spoken_Reminder_Message"
        const val CANONICAL_FILENAME = "Rousegrid_Alarm_Preset_Spoken_Reminder_Message.md"
        const val DEFAULT_DOCUMENTS_LABEL = "Documents (Default Device Documents Folder)"
        const val LIVE_POLL_INTERVAL_MS = 500L

        private const val KEY_SAF_TREE_URI = "rousegrid.markdown_tree_uri.v1"
        private const val KEY_SAF_FOLDER_LABEL = "rousegrid.markdown_folder_label.v1"
    }
}
