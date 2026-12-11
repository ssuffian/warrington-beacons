package org.warringtontownship.parks.android.ui.trailtours

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import org.warringtontownship.parks.android.beacon.AnnouncementText
import org.warringtontownship.parks.android.beacon.BeaconRegion
import org.warringtontownship.parks.android.beacon.BeaconScanner
import org.warringtontownship.parks.android.beacon.LandmarkAnnouncer
import org.warringtontownship.parks.android.data.model.Trail
import org.warringtontownship.parks.android.data.model.Location
import org.warringtontownship.parks.android.data.repository.TrailRepository
import dagger.hilt.android.lifecycle.HiltViewModel
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharedFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asSharedFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch
import org.warringtontownship.parks.android.data.model.Coordinates
import org.warringtontownship.parks.android.data.model.Landmark
import javax.inject.Inject

data class TrailToursUiState(
    val trailsByLocation: List<Pair<Location, List<Trail>>> = emptyList(),
    val isLoading: Boolean = false,
    val error: String? = null,
)

@HiltViewModel
class TrailToursViewModel @Inject constructor(
    private val trailRepository: TrailRepository,
    private val beaconScanner: BeaconScanner,
    private val announcer: LandmarkAnnouncer,
) : ViewModel() {

    private val _uiState = MutableStateFlow(TrailToursUiState())
    val uiState: StateFlow<TrailToursUiState> = _uiState.asStateFlow()

    private val _beaconEvent = MutableSharedFlow<String>()
    val beaconEvent: SharedFlow<String> = _beaconEvent.asSharedFlow()

    private var beaconRegions: List<BeaconRegion> = emptyList()
    private var scanning = false

    init {
        loadTrails()
        observeBeacons()
    }

    private fun loadTrails() {
        viewModelScope.launch {
            _uiState.value = _uiState.value.copy(isLoading = true)
            try {
                trailRepository.loadData()
                _uiState.value = TrailToursUiState(
                    trailsByLocation = trailRepository.getTrailsByLocation(),
                )
                beaconRegions = trailRepository.getBeaconRegions()
                if (scanning) {
                    startScanningIfReady()
                }
            } catch (e: Exception) {
                _uiState.value = _uiState.value.copy(
                    isLoading = false,
                    error = e.message,
                )
            }
        }
    }

    private fun observeBeacons() {
        viewModelScope.launch {
            announcer.currentLandmark.collect { landmark ->
                _beaconEvent.emit(landmark.id)
            }
        }
    }

    fun onTourScreenActive() {
        scanning = true
        startScanningIfReady()
    }

    fun onTourScreenInactive() {
        scanning = false
        beaconScanner.stopScanning(SCAN_CONSUMER)
    }

    private fun startScanningIfReady() {
        if (beaconRegions.isEmpty()) return
        beaconScanner.startScanning(SCAN_CONSUMER, beaconRegions)
    }

    override fun onCleared() {
        super.onCleared()
        beaconScanner.stopScanning(SCAN_CONSUMER)
    }

    private companion object {
        const val SCAN_CONSUMER = "trail_tour"
    }

    /** The place broadcast by the closest beacon, matched by beaconMajor and beaconMinor; null if none. */
    fun getClosestBeaconLandmarkId(): String? =
        beaconScanner.detectedBeacons.value.firstOrNull()
            ?.let { trailRepository.getLandmarkByBeacon(it.majorCode, it.minorCode)?.id }
    fun getTrailById(id: String): Trail? = trailRepository.getTrailById(id)
    fun getLandmarkById(id: String): Landmark? = trailRepository.getLandmarkById(id)
    fun getBoundsForTrail(trailId: String): List<Coordinates> = trailRepository.getBoundsForTrail(trailId)
    fun imageUrlFor(landmark: Landmark): String = trailRepository.imageUrlFor(landmark)

    /**
     * The text to speak when a beacon opens the tour's sheet, or null when the user
     * has announcements off — a tour still auto-advances silently in that case,
     * because advancing is navigation the user asked for while speaking is not.
     */
    fun announcementTextFor(landmarkId: String): AnnouncementText? {
        if (!announcer.isAnnouncingEnabled()) return null
        return trailRepository.getLandmarkById(landmarkId)?.let { announcer.textFor(it) }
    }
}
