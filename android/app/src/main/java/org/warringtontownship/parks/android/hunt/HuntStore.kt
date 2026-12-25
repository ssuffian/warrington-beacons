package org.warringtontownship.parks.android.hunt

import com.google.gson.Gson
import com.google.gson.JsonParseException
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import java.io.File
import java.io.IOException

/**
 * Saves hunt progress and photos under [root], which must be a folder that is
 * never backed up: the app promises these stay on this phone.
 */
class HuntStore(private val root: File) {
    private val progressFile = File(root, "progress.json")
    private val photos = File(root, "photos")
    private val _progress = MutableStateFlow(read())
    val progress: StateFlow<HuntProgress> = _progress.asStateFlow()

    /** Applies and saves a change. Returns false, changing nothing, if it cannot be saved. */
    @Synchronized
    fun update(change: (HuntProgress) -> HuntProgress): Boolean {
        val next = change(_progress.value)
        if (next == _progress.value) return true
        if (!write(progressFile, Gson().toJson(next).toByteArray())) return false
        _progress.value = next
        return true
    }

    fun savePhoto(hunt: Hunt, itemId: String, jpeg: ByteArray): Boolean = write(path(hunt, itemId), jpeg)

    fun photoFile(hunt: Hunt, itemId: String): File? = path(hunt, itemId).takeIf { it.isFile }

    fun deletePhoto(hunt: Hunt, itemId: String) {
        path(hunt, itemId).delete()
    }

    fun deletePhotos(hunt: Hunt) {
        File(photos, hunt.progressKey).deleteRecursively()
    }

    @Synchronized
    fun deleteAll() {
        root.deleteRecursively()
        _progress.value = HuntProgress()
    }

    private fun path(hunt: Hunt, itemId: String) = File(File(photos, hunt.progressKey), "$itemId.jpg")

    // Null checks: Gson can leave non-null Kotlin fields null when the file is damaged.
    @Suppress("SENSELESS_COMPARISON")
    private fun read(): HuntProgress = try {
        Gson().fromJson(progressFile.readText(), HuntProgress::class.java)?.takeIf { saved ->
            saved.name != null && saved.completed != null && saved.completed.values.all { it != null } &&
                saved.badges != null && saved.badges.all {
                    it != null && it.location != null && it.parkName != null && it.earnedAt != null
                }
        } ?: HuntProgress()
    } catch (_: IOException) {
        HuntProgress()
    } catch (_: JsonParseException) {
        HuntProgress()
    }
}

/** Writes through a temporary file, so an interrupted save never damages the old copy. */
internal fun write(target: File, bytes: ByteArray): Boolean {
    val temporary = File(target.path + ".tmp")
    return try {
        target.parentFile?.mkdirs()
        temporary.writeBytes(bytes)
        temporary.renameTo(target)
    } catch (_: IOException) {
        false
    } finally {
        temporary.delete()
    }
}
