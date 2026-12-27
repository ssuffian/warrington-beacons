package org.warringtontownship.parks.android.hunt

import org.warringtontownship.parks.android.data.model.Coordinates
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.hypot

/** Gently checks where a photo was taken. Like [PhotoCheck], it can only ask, never refuse. */
object ParkCheck {
    /** Generous, because hunt items can be well off a trail and mapped trail points up to 420 m apart. */
    private const val MAX_METERS = 400
    private const val METERS_PER_DEGREE = 111_320

    /** Whether a phone is clearly away from every mapped point of [park], even if its location is off by [accuracyMeters]. */
    fun isAway(park: List<Coordinates>, latitude: Double, longitude: Double, accuracyMeters: Float): Boolean {
        val nearest = park.minOfOrNull {
            hypot(it.latitude - latitude, (it.longitude - longitude) * cos(latitude * PI / 180)) * METERS_PER_DEGREE
        } ?: return false
        return nearest - accuracyMeters > MAX_METERS
    }
}
