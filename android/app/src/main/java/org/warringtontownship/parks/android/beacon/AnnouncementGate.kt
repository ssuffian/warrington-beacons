package org.warringtontownship.parks.android.beacon

// Distance, sighting count and cooldown match the iOS trail-derived rules.
// Android also requires sustained absence before rearming the same landmark.
internal const val MAX_ANNOUNCE_DISTANCE_METERS = 30.0
internal const val MIN_SEEN_COUNT = 3
internal const val COOLDOWN_MILLIS = 60_000L

/**
 * The rules that decide whether a ranged beacon is worth telling the user about:
 *
 *  - only beacons within [MAX_ANNOUNCE_DISTANCE_METERS] (a negative distance means
 *    altbeacon could not estimate one)
 *  - seen [MIN_SEEN_COUNT] times, so a single stray reading can't fire
 *  - never the landmark announced immediately before
 *  - at most once per [COOLDOWN_MILLIS] per landmark, with a full cooldown of continuous absence
 *    before the same landmark can be rearmed
 *
 * [clock] is injected so cooldown behaviour can be tested without sleeping.
 * Not thread-safe: callers serialise access (the announcer collects on a single
 * coroutine).
 */
internal class AnnouncementGate(private val clock: () -> Long) {

    private val seenCount = mutableMapOf<Int, Int>()
    private val lastAnnouncedAt = mutableMapOf<Int, Long>()
    private var lastAnnouncedMinor: Int? = null
    private var absenceStartedAt: Long? = null

    fun shouldAnnounce(minorCode: Int, distanceMeters: Double): Boolean {
        if (distanceMeters < 0.0 || distanceMeters >= MAX_ANNOUNCE_DISTANCE_METERS) return false

        val now = clock()
        // A single missed scan is not a departure. Rearm only after an entire
        // cooldown with no detections; a returning signal ends that absence.
        val absence = absenceStartedAt
        if (absence != null && now - absence >= COOLDOWN_MILLIS) {
            lastAnnouncedMinor = null
        }
        absenceStartedAt = null

        val count = (seenCount[minorCode] ?: 0) + 1
        seenCount[minorCode] = count
        if (count < MIN_SEEN_COUNT) return false

        if (lastAnnouncedMinor == minorCode) return false

        val previous = lastAnnouncedAt[minorCode]
        if (previous != null && now - previous < COOLDOWN_MILLIS) return false

        lastAnnouncedAt[minorCode] = now
        lastAnnouncedMinor = minorCode
        // Matches iOS clearing beaconSeenCount after a notification, so the next
        // announcement needs a fresh run of sightings.
        seenCount.clear()
        return true
    }

    /** Empty scan cycles break confirmation, but short radio gaps do not rearm arrival. */
    fun onNoBeaconsInRange() {
        seenCount.clear()
        if (absenceStartedAt == null) absenceStartedAt = clock()
    }
}
