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
        if (!(next.badges - _progress.value.badges.toSet()).all(::keepPhotos)) return false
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
        hunt.items.forEach { deletePhoto(hunt, it.id) }
    }

    /** The photo as it was when the badge was earned. */
    fun badgePhotoFile(badge: HuntBadge, itemId: String): File? =
        File(badgeFolder(badge), "$itemId.jpg").takeIf { it.isFile }

    /** Copies a new badge's photos, so starting over or retaking one leaves the badge's proof alone. */
    private fun keepPhotos(badge: HuntBadge): Boolean = badge.items.filter { it.isPhoto }.all { item ->
        val photo = File(File(photos, badge.location), "${item.id}.jpg")
        try {
            !photo.isFile || write(File(badgeFolder(badge), photo.name), photo.readBytes())
        } catch (_: IOException) {
            false
        }
    }

    private fun badgeFolder(badge: HuntBadge) = File(photos, "badge.${badge.id}")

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
                    it != null && it.id != null && it.name != null && it.location != null && it.parkName != null &&
                        it.earnedAt != null && it.items != null && it.items.all { item ->
                            item != null && item.id != null && item.title != null && item.foundAt != null
                        }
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
