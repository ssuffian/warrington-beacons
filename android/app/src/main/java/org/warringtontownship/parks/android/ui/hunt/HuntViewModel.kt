package org.warringtontownship.parks.android.ui.hunt

import android.content.Context
import android.graphics.Bitmap
import android.graphics.ImageDecoder
import android.net.Uri
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import dagger.hilt.android.lifecycle.HiltViewModel
import dagger.hilt.android.qualifiers.ApplicationContext
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull
import org.warringtontownship.parks.android.data.repository.TrailRepository
import org.warringtontownship.parks.android.hunt.Hunt
import org.warringtontownship.parks.android.hunt.HuntBadge
import org.warringtontownship.parks.android.hunt.HuntSession
import org.warringtontownship.parks.android.hunt.ParkCheck
import org.warringtontownship.parks.android.hunt.PhoneLocation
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
    RedeemResult.Unknown -> "This dot isn't part of a current hunt."
    is RedeemResult.OtherHunt -> null
    RedeemResult.NotSaved -> NOT_SAVED
    RedeemResult.Offline -> "Connect to the internet, then try this dot again."
}

@HiltViewModel
class HuntViewModel @Inject constructor(
    private val session: HuntSession,
    private val trails: TrailRepository,
    private val phone: PhoneLocation,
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

    private val _otherHunt = MutableStateFlow<RedeemResult.OtherHunt?>(null)
    /** A typed code that belongs to another park's hunt, until the visitor says what to do with it. */
    val otherHunt: StateFlow<RedeemResult.OtherHunt?> = _otherHunt.asStateFlow()

    init {
        viewModelScope.launch { session.load() }
    }

    fun show(message: String) = session.show(message)

    fun messageShown() = session.messageShown()

    fun opened(huntId: String) = session.opened(huntId)

    /** Counts a typed code, unless [inHunt] is given and the code is for another park: then it asks, through [otherHunt]. */
    fun redeem(input: String, inHunt: String?, onResult: (RedeemResult) -> Unit) {
        viewModelScope.launch {
            val result = session.redeem(input, inHunt)
            if (result is RedeemResult.OtherHunt) _otherHunt.value = result else onResult(result)
        }
    }

    fun otherHuntAnswered() {
        _otherHunt.value = null
    }

    fun photoFile(hunt: Hunt, itemId: String): File? = session.store.photoFile(hunt, itemId)

    /** [justTaken] is false for a photo from the library, which may be from an earlier visit. */
    fun savePhoto(huntId: String, itemId: String, photo: Uri, justTaken: Boolean) {
        viewModelScope.launch {
            val hunt = session.load().hunts.find { it.id == huntId }
            val item = hunt?.items?.find { it.id == itemId }
            val away = async { justTaken && hunt != null && isAwayFrom(hunt) }
            val bitmap = withContext(Dispatchers.IO) { shrink(photo).also { cameraFile(context).delete() } }
            if (item == null || bitmap == null) {
                away.cancel()
                return@launch show(PHOTO_FAILED)
            }
            val jpeg = withContext(Dispatchers.Default) {
                ByteArrayOutputStream().also { bitmap.compress(Bitmap.CompressFormat.JPEG, 80, it) }.toByteArray()
            }
            val labels = if (PhotoCheck.canCheck(item.lookFor)) withTimeoutOrNull(CHECK_MILLIS) { PhotoCheck.labels(bitmap) } else null
            val question = PhotoCheck.question(
                item.title,
                unlikely = PhotoCheck.isUnsure(item.lookFor, labels),
                awayFrom = hunt.name.takeIf { away.await() },
            )
            if (question != null) {
                _unsurePhoto.value = UnsurePhoto(huntId, itemId, question, jpeg)
            } else {
                save(huntId, itemId, jpeg)
            }
        }
    }

    /** False whenever it can't tell: no permission, no signal, or a park without a map. */
    private suspend fun isAwayFrom(hunt: Hunt): Boolean = try {
        withTimeoutOrNull(CHECK_MILLIS) {
            trails.loadData()
            phone.current()?.let {
                ParkCheck.isAway(trails.getPointsAt(hunt.location), it.latitude, it.longitude, it.accuracy)
            }
        } ?: false
    } catch (cancelled: CancellationException) {
        throw cancelled
    } catch (_: Exception) {
        false
    }

    fun useUnsurePhoto() {
        val photo = _unsurePhoto.value ?: return
        _unsurePhoto.value = null
        viewModelScope.launch { save(photo.huntId, photo.itemId, photo.jpeg) }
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
        /** The photo is accepted if a check takes longer. */
        const val CHECK_MILLIS = 5_000L
    }
}

/** A photo waiting for the visitor to say whether to use it. */
class UnsurePhoto(val huntId: String, val itemId: String, val question: String, val jpeg: ByteArray)

/** Where the camera app writes; deleted once the photo is copied into hunt storage. */
fun cameraFile(context: Context): File = File(context.cacheDir, "hunt_camera/photo.jpg")
