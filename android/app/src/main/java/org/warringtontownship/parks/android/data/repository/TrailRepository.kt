package org.warringtontownship.parks.android.data.repository

import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.warringtontownship.parks.android.data.model.KmlRoutes
import kotlinx.coroutines.sync.withLock
import org.warringtontownship.parks.android.beacon.BeaconRegion
import org.warringtontownship.parks.android.data.model.Coordinates
import org.warringtontownship.parks.android.data.model.Landmark
import org.warringtontownship.parks.android.data.model.Location
import org.warringtontownship.parks.android.data.model.Trail
import org.warringtontownship.parks.android.data.model.TrailsData
import org.warringtontownship.parks.android.data.network.TrailsApiService
import javax.inject.Inject
import javax.inject.Singleton

/**
 * The one class that knows the data covers more than one location. Screens see a
 * single flat set of landmarks and trails; only the Trail Tours list and beacon
 * scanning ask about locations.
 */
@Singleton
class TrailRepository @Inject constructor(
    private val apiService: TrailsApiService,
) {
    private var data: TrailsData? = null
    private var mapRoutes: List<List<Coordinates>>? = null
    private val loadMutex = Mutex()

    // Loads once per process; every ViewModel calls this in its init, so without the
    // guard the same JSON is fetched three times (and racing loads clobber each other).
    // A failed load stays null, so later screens retry.
    suspend fun loadData() {
        if (data != null) return
        loadMutex.withLock {
            if (data == null) {
                val loaded = apiService.getTrailsData()
                mapRoutes = try {
                    val xml = apiService.getTrailKml().use { it.string() }
                    withContext(Dispatchers.Default) { KmlRoutes.parse(xml) }
                } catch (cancelled: CancellationException) {
                    throw cancelled
                } catch (_: Exception) {
                    // Before the KML is deployed, or offline without a cache, keep
                    // the existing JSON routes available. Never lose landmark text.
                    null
                }
                data = loaded
            }
        }
    }

    fun getLandmarks(): List<Landmark> = data?.landmarks ?: emptyList()

    fun getMapRoutes(): List<List<Coordinates>> = mapRoutes ?: getTrails().map { trail ->
        trail.boundaryCoordinates.map { Coordinates(it.latitude, it.longitude) }
    }

    fun getLandmarkById(id: String): Landmark? = data?.landmarks?.find { it.id == id }

    /**
     * The place a detected beacon announces. Matching is by the place's optional
     * beaconMinor, never its ID: a place with no beaconMinor is never matched.
     */
    fun getLandmarkByBeaconMinor(minor: Int, major: Int? = null): Landmark? =
        data?.landmarks?.find { landmark ->
            landmark.beaconMinor == minor && (major == null ||
                (landmark.beaconMajor ?: getLocations().find { it.id == landmark.location }?.beaconMajorCode) == major)
        }

    fun getTrails(): List<Trail> = data?.trails ?: emptyList()

    fun getTrailById(id: String): Trail? = data?.trails?.find { it.id == id }

    fun getLocations(): List<Location> = data?.locations ?: emptyList()

    fun getTrailsByLocation(): List<Pair<Location, List<Trail>>> =
        getLocations().map { location ->
            location to getTrails().filter { it.location == location.id }
        }

    fun getLandmarksByLocation(): List<Pair<Location, List<Landmark>>> =
        getLocations().map { location ->
            location to getLandmarks().filter { it.location == location.id }
        }

    fun imageUrlFor(landmark: Landmark): String = IMAGE_BASE_URL + landmark.imagePath

    fun getCombinedBounds(): List<Coordinates> =
        getLandmarks().map { it.coordinates } +
            getMapRoutes().flatten()

    fun getBoundsForTrail(trailId: String): List<Coordinates> {
        val trail = getTrailById(trailId) ?: return emptyList()
        return trail.boundaryCoordinates.map { Coordinates(it.latitude, it.longitude) } +
            listOfNotNull(trail.start, trail.end).map { Coordinates(it.latitude, it.longitude) }
    }

    fun getBeaconRegions(): List<BeaconRegion> {
        val beacons = getLandmarks().filter { it.beaconMinor != null }
        val beaconRegions = beacons.flatMap { beacon ->
            val major = beacon.beaconMajor ?: return@flatMap emptyList()
            listOfNotNull(beacon.iBeaconUUID, beacon.altBeaconUUID).map { uuid ->
                BeaconRegion(uuid, major, beacon.beaconMinor)
            }
        }
        val legacyBeacons = beacons.filter { it.iBeaconUUID == null && it.altBeaconUUID == null }
        val legacyRegions = getLocations().flatMap { location ->
            val uuids = listOfNotNull(location.iBeaconUUID, location.altBeaconUUID)
            val majors = legacyBeacons.filter { it.location == location.id }.mapNotNull { it.beaconMajor }
            majors.ifEmpty { listOfNotNull(location.beaconMajorCode) }.flatMap { major ->
                uuids.map { uuid -> BeaconRegion(uuid, major) }
            }
        }
        return (beaconRegions + legacyRegions).distinct()
    }

    private companion object {
        const val IMAGE_BASE_URL = "https://trails.warringtoneac.org/"
    }
}
