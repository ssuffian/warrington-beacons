package org.warringtontownship.parks.android.data

import com.google.gson.Gson
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.warringtontownship.parks.android.beacon.BeaconRegion
import org.warringtontownship.parks.android.data.model.TrailsData
import org.warringtontownship.parks.android.data.network.TrailsApiService
import org.warringtontownship.parks.android.data.network.TrailsApiContract
import org.warringtontownship.parks.android.data.repository.TrailRepository
import java.io.File
import okhttp3.ResponseBody.Companion.toResponseBody

class TrailRepositoryTest {

    private companion object {
        const val V5_FILE = "../../server/api/v5/trails.json"
    }

    private class FakeApiService : TrailsApiService {
        override suspend fun getTrailKml(): okhttp3.ResponseBody = throw java.io.IOException("Offline KML")
        override suspend fun getTrailsData(): TrailsData =
            Gson().fromJson(
                File(TrailsDataParsingTest.DATA_FILE).readText(),
                TrailsData::class.java,
            )
    }

    private lateinit var repository: TrailRepository

    @Before
    fun setUp() = runBlocking {
        repository = TrailRepository(FakeApiService())
        repository.loadData()
    }

    @Test
    fun `exposes every landmark and trail as one flat set`() {
        assertEquals(34, repository.getLandmarks().size)
        assertEquals(14, repository.getTrails().size)
        assertEquals("Yellow Trail", repository.getTrailById("yellow-trail")?.name)
        assertEquals("202 Connector Trail", repository.getTrailById("route-202-connector-trail")?.name)
    }

    @Test
    fun `pins network data to API version five`() {
        assertEquals("v5", TrailsApiContract.VERSION)
        assertEquals("api/v5/trails.json", TrailsApiContract.DATA_PATH)
        assertEquals("api/v5/talking-trails.kml", TrailsApiContract.KML_PATH)
    }

    private suspend fun v5Repository(edit: (TrailsData) -> TrailsData = { it }): TrailRepository {
        val data = Gson().fromJson(File(V5_FILE).readText(), TrailsData::class.java)
        val repo = TrailRepository(object : TrailsApiService {
            override suspend fun getTrailKml(): okhttp3.ResponseBody = throw java.io.IOException("Offline KML")
            override suspend fun getTrailsData(): TrailsData = edit(data)
        })
        repo.loadData()
        return repo
    }

    @Test
    fun `every v5 beacon matches its own place by Major and Minor`() = runBlocking {
        val repo = v5Repository()
        val beacons = repo.getLandmarks().filter { it.beaconMinor != null }
        assertTrue(beacons.isNotEmpty())
        for (place in beacons) {
            assertEquals(place.id, repo.getLandmarkByBeacon(place.beaconMajor!!, place.beaconMinor!!)?.id)
        }
    }

    @Test
    fun `a beacon's Major must match too, whatever the place's location`() = runBlocking {
        val repo = v5Repository()
        val place = repo.getLandmarks().first { it.beaconMinor != null }
        val otherMajors = repo.getLandmarks().mapNotNull { it.beaconMajor }.toSet() - place.beaconMajor!!
        for (major in otherMajors + 65535) assertNull(repo.getLandmarkByBeacon(major, place.beaconMinor!!))
        assertNull(repo.getLandmarkByBeacon(place.beaconMajor!!, 65535))
    }

    @Test
    fun `places sharing a location can have different Majors`() = runBlocking {
        // Majors are per beacon: give two beacons at one location different Majors.
        val repo = v5Repository { data ->
            val (first, second) = data.landmarks.filter { it.beaconMinor != null }.take(2)
            data.copy(landmarks = data.landmarks.map {
                when (it.id) {
                    first.id -> it.copy(beaconMajor = 41)
                    second.id -> it.copy(beaconMajor = 42, location = first.location)
                    else -> it
                }
            })
        }
        val (first, second) = repo.getLandmarks().filter { it.beaconMinor != null }.take(2)
        assertEquals(first.id, repo.getLandmarkByBeacon(41, first.beaconMinor!!)?.id)
        assertEquals(second.id, repo.getLandmarkByBeacon(42, second.beaconMinor!!)?.id)
        assertNull(repo.getLandmarkByBeacon(41, second.beaconMinor!!))
    }

    @Test
    fun `ranges each v5 beacon under its own UUIDs, Major and Minor`() = runBlocking {
        val repo = v5Repository()
        val expected = repo.getLandmarks().filter { it.beaconMinor != null }.flatMap { place ->
            listOfNotNull(place.iBeaconUUID, place.altBeaconUUID).distinct()
                .map { BeaconRegion(it, place.beaconMajor!!, place.beaconMinor!!) }
        }
        assertEquals(expected.toSet(), repo.getBeaconRegions().toSet())
        assertTrue(repo.getBeaconRegions().isNotEmpty())
    }

    @Test
    fun `a place without a beacon is never matched or ranged`() = runBlocking {
        val original = Gson().fromJson(File(V5_FILE).readText(), TrailsData::class.java)
            .landmarks.first { it.beaconMinor != null }
        val repo = v5Repository { data ->
            data.copy(landmarks = data.landmarks.map {
                if (it.id == original.id) it.copy(beaconMajor = null, beaconMinor = null,
                    iBeaconUUID = null, altBeaconUUID = null) else it
            })
        }
        assertEquals(original.id, repo.getLandmarkById(original.id)?.id)
        assertNull(repo.getLandmarkByBeacon(original.beaconMajor!!, original.beaconMinor!!))
        assertTrue(repo.getBeaconRegions().none { it.minorCode == original.beaconMinor && it.majorCode == original.beaconMajor })
    }

    @Test
    fun `KML replaces overview geometry without importing its point markers`() = runBlocking {
        val api = object : TrailsApiService {
            override suspend fun getTrailsData(): TrailsData = FakeApiService().getTrailsData()
            override suspend fun getTrailKml(): okhttp3.ResponseBody =
                File("../../server/api/v3/talking-trails.kml").readText().toResponseBody()
        }
        val repo = TrailRepository(api)
        repo.loadData()
        assertEquals(15, repo.getMapRoutes().size)
        assertEquals(34, repo.getLandmarks().size)
        assertEquals(14, repo.getTrails().size)
        assertEquals(34 + repo.getMapRoutes().sumOf { it.size }, repo.getCombinedBounds().size)
    }

    @Test
    fun `groups trails by location in locations order`() {
        val grouped = repository.getTrailsByLocation()
        assertEquals(listOf("lions-pride-park", "us-202", "upper-nike-park", "lower-nike-park",
            "weisel-preserve", "mill-creek-park", "ipw-park", "emerson-preserve"), grouped.map { it.first.id })
        assertEquals(listOf(4, 2, 1, 1, 1, 3, 1, 1), grouped.map { it.second.size })
        assertTrue(grouped[0].second.all { it.location == "lions-pride-park" })
    }

    @Test
    fun `builds image urls from the domain root`() {
        val landmark = repository.getLandmarkById("LP-2")!!
        assertEquals(
            "https://trails.warringtoneac.org/lions-pride-park/images/Yellow_trail.jpg",
            repository.imageUrlFor(landmark),
        )
    }

    @Test
    fun `combined bounds span both locations`() {
        val bounds = repository.getCombinedBounds()
        // KML-derived landmark coordinates plus generated tour route points.
        assertEquals(34 + repository.getTrails().sumOf { it.boundaryCoordinates.size }, bounds.size)
        val latitudes = bounds.map { it.latitude }
        val longitudes = bounds.map { it.longitude }
        assertTrue(latitudes.min() < 40.228 && latitudes.max() > 40.269)
        assertTrue(longitudes.min() < -75.191 && longitudes.max() > -75.159)
        // Both clusters are represented, not just the wider US202 corridor.
        assertTrue(bounds.any { it.latitude > 40.245 && it.latitude < 40.249 })
    }

    @Test
    fun `per-trail bounds cover only that trail`() {
        val bounds = repository.getBoundsForTrail("yellow-trail")
        assertEquals(repository.getTrailById("yellow-trail")!!.boundaryCoordinates.size, bounds.size)
        assertTrue(bounds.all { it.latitude > 40.246 && it.latitude < 40.248 })
        assertTrue(repository.getBoundsForTrail("missing-trail").isEmpty())
    }

    @Test
    fun `per-trail bounds include the trail start and end`() {
        val connector = repository.getTrailById("route-202-connector-trail")!!
        val bounds = repository.getBoundsForTrail(connector.id)
        assertEquals(connector.boundaryCoordinates.size + 1, bounds.size)
        assertEquals(connector.start!!.latitude, bounds.last().latitude, 0.0)
    }

    @Test
    fun `groups landmarks by location in locations order`() {
        val grouped = repository.getLandmarksByLocation()
        assertEquals(listOf("lions-pride-park", "us-202", "upper-nike-park", "lower-nike-park",
            "weisel-preserve", "mill-creek-park", "ipw-park", "emerson-preserve"),
            grouped.map { it.first.id })
        assertEquals(listOf(20, 0, 2, 9, 3, 0, 0, 0), grouped.map { it.second.size })
        assertEquals(34, grouped.sumOf { it.second.size })
    }

    @Test
    fun `a beacon whose frames carry different UUIDs is ranged under both`() = runBlocking {
        // Lions Pride hardware advertises its AltBeacon frame under 00112233-…,
        // so ranging only the iBeacon UUID would leave one frame invisible.
        val repo = v5Repository()
        val place = repo.getLandmarks().first {
            it.iBeaconUUID != null && it.altBeaconUUID != null && it.iBeaconUUID != it.altBeaconUUID
        }
        val regions = repo.getBeaconRegions().filter { it.majorCode == place.beaconMajor && it.minorCode == place.beaconMinor }
        assertEquals(setOf(place.iBeaconUUID, place.altBeaconUUID), regions.map { it.uuid }.toSet())
    }
}
