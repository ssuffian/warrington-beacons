package org.warringtontownship.parks.android.hunt

import android.graphics.Bitmap
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.label.ImageLabeling
import com.google.mlkit.vision.label.defaults.ImageLabelerOptions
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlin.coroutines.resume

/** Gently checks a photo on the phone. It can only ask "use it anyway?", never refuse one. */
object PhotoCheck {
    /**
     * ML Kit label names for each `lookFor` value in the master Sheet
     * (https://developers.google.com/ml-kit/vision/image-labeling/label-map).
     * It has none for spider webs, so those photos are not checked here.
     */
    private val labels = mapOf(
        "flower" to setOf("Flower", "Petal"),
        "leaves" to setOf("Plant", "Flora", "Flower", "Petal", "Branch", "Twig", "Garden", "Forest", "Jungle"),
        "nature" to setOf("Rock", "Twig", "Branch", "Shell", "Plant", "Flora", "Flower", "Petal", "Fruit", "Soil", "Sand"),
    )
    private const val MIN_CONFIDENCE = 0.3f

    fun canCheck(lookFor: String?): Boolean = lookFor in labels

    /** [found] is null when recognition was unavailable. */
    fun isUnsure(lookFor: String?, found: List<String>?): Boolean {
        val expected = labels[lookFor] ?: return false
        return found != null && found.none { it in expected }
    }

    /** What to ask before using a photo, or null to use it without asking. [awayFrom] is the park the visitor isn't at. */
    fun question(itemTitle: String, unlikely: Boolean, awayFrom: String?): String? {
        val away = awayFrom?.let { "ou don't seem to be at $it" }
        val item = if (unlikely) "e're not sure it shows this item: $itemTitle" else null
        return when {
            away != null && item != null -> "Y$away, and w$item. You can use it anyway."
            away != null -> "Y$away. You can use it anyway."
            item != null -> "W$item. You can use it anyway."
            else -> null
        }
    }

    suspend fun labels(photo: Bitmap): List<String>? = suspendCancellableCoroutine { result ->
        val labeler = ImageLabeling.getClient(
            ImageLabelerOptions.Builder().setConfidenceThreshold(MIN_CONFIDENCE).build(),
        )
        labeler.process(InputImage.fromBitmap(photo, 0)).addOnCompleteListener { task ->
            labeler.close()
            result.resume(if (task.isSuccessful) task.result.map { it.text } else null)
        }
    }
}
