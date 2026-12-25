package org.warringtontownship.parks.android.ui.hunt

import android.content.Context
import android.graphics.Bitmap
import android.graphics.ImageDecoder
import android.net.Uri
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import dagger.hilt.android.lifecycle.HiltViewModel
import dagger.hilt.android.qualifiers.ApplicationContext
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull
import org.warringtontownship.parks.android.hunt.Hunt
import org.warringtontownship.parks.android.hunt.HuntBadge
import org.warringtontownship.parks.android.hunt.HuntItem
import org.warringtontownship.parks.android.hunt.HuntSession
import org.warringtontownship.parks.android.hunt.PhotoCheck
import org.warringtontownship.parks.android.hunt.RedeemResult
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.IOException
import javax.inject.Inject

const val PHOTO_FAILED = "We couldn't save that photo. Please try again."
private const val NOT_SAVED = "We couldn't save that. Please try again."

fun RedeemResult.message(): String? = when (this) {
    is RedeemResult.Found -> "Found: ${item.title}"
    is RedeemResult.AlreadyFound -> "Already found"
    is RedeemResult.NeedsName -> null
    RedeemResult.Unknown -> "This dot isn't part of a current hunt."
    RedeemResult.NotSaved -> NOT_SAVED
    RedeemResult.Offline -> "Connect to the internet, then try this dot again."
}

@HiltViewModel
class HuntViewModel @Inject constructor(
    private val session: HuntSession,
    @ApplicationContext private val context: Context,
) : ViewModel() {
    val data = session.data
    val progress = session.store.progress
    val message = session.message

    /** Changes when any photo does, since a retaken photo keeps its file name. */
    private val _photoVersion = MutableStateFlow(0)
    val photoVersion: StateFlow<Int> = _photoVersion.asStateFlow()

    private val _unsurePhoto = MutableStateFlow<UnsurePhoto?>(null)
    val unsurePhoto: StateFlow<UnsurePhoto?> = _unsurePhoto.asStateFlow()

    init {
        viewModelScope.launch { session.load() }
    }

    fun show(message: String) = session.show(message)

    fun messageShown() = session.messageShown()

    fun opened(huntId: String) = session.opened(huntId)

    fun setName(name: String): Boolean = session.setName(name)

    fun cancelName() = session.cancelName()

    fun redeem(input: String, onResult: (RedeemResult) -> Unit) {
        viewModelScope.launch { onResult(session.redeem(input)) }
    }

    fun photoFile(hunt: Hunt, itemId: String): File? = session.store.photoFile(hunt, itemId)

    fun savePhoto(huntId: String, itemId: String, photo: Uri) {
        viewModelScope.launch {
            val item = session.load().hunts.find { it.id == huntId }?.items?.find { it.id == itemId }
            val bitmap = withContext(Dispatchers.IO) { shrink(photo).also { cameraFile(context).delete() } }
            if (item == null || bitmap == null) return@launch show(PHOTO_FAILED)
            val jpeg = withContext(Dispatchers.Default) {
                ByteArrayOutputStream().also { bitmap.compress(Bitmap.CompressFormat.JPEG, 80, it) }.toByteArray()
            }
            val labels = if (PhotoCheck.canCheck(item.lookFor)) withTimeoutOrNull(CHECK_MILLIS) { PhotoCheck.labels(bitmap) } else null
            if (PhotoCheck.isUnsure(item.lookFor, labels)) {
                _unsurePhoto.value = UnsurePhoto(huntId, item, jpeg)
            } else {
                save(huntId, itemId, jpeg)
            }
        }
    }

    fun useUnsurePhoto() {
        val photo = _unsurePhoto.value ?: return
        _unsurePhoto.value = null
        viewModelScope.launch { save(photo.huntId, photo.item.id, photo.jpeg) }
    }

    fun discardUnsurePhoto() {
        _unsurePhoto.value = null
    }

    private suspend fun save(huntId: String, itemId: String, jpeg: ByteArray) {
        val saved = withContext(Dispatchers.IO) { session.savePhoto(huntId, itemId, jpeg) }
        if (saved) _photoVersion.value++ else show(PHOTO_FAILED)
    }

    fun badgePhotoFile(badge: HuntBadge, itemId: String): File? = session.store.badgePhotoFile(badge, itemId)

    fun removePhoto(hunt: Hunt, itemId: String) {
        if (session.removePhoto(hunt, itemId)) _photoVersion.value++ else show(NOT_SAVED)
    }

    fun startOver(hunt: Hunt) {
        if (!session.startOver(hunt)) show(NOT_SAVED)
    }

    fun deleteEverything() {
        session.store.deleteAll()
        // Left behind if Android closed the app before the photo was copied.
        cameraFile(context).delete()
    }

    /** Re-encoding also drops the photo's location and other embedded details. */
    private fun shrink(photo: Uri): Bitmap? = try {
        val source = ImageDecoder.createSource(context.contentResolver, photo)
        ImageDecoder.decodeBitmap(source) { decoder, info, _ ->
            decoder.allocator = ImageDecoder.ALLOCATOR_SOFTWARE
            val scale = MAX_SIDE.toFloat() / maxOf(info.size.width, info.size.height)
            if (scale < 1) {
                decoder.setTargetSize(
                    (info.size.width * scale).toInt().coerceAtLeast(1),
                    (info.size.height * scale).toInt().coerceAtLeast(1),
                )
            }
        }
    } catch (_: IOException) {
        null
    } catch (_: SecurityException) {
        null
    }

    private companion object {
        const val MAX_SIDE = 1600
        /** The photo is accepted if recognition takes longer. */
        const val CHECK_MILLIS = 5_000L
    }
}

/** A photo waiting for the visitor to say whether to use it. */
class UnsurePhoto(val huntId: String, val item: HuntItem, val jpeg: ByteArray)

/** Where the camera app writes; deleted once the photo is copied into hunt storage. */
fun cameraFile(context: Context): File = File(context.cacheDir, "hunt_camera/photo.jpg")
