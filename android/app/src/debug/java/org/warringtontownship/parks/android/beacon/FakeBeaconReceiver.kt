package org.warringtontownship.parks.android.beacon

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.util.Log
import dagger.hilt.android.AndroidEntryPoint
import javax.inject.Inject

/**
 * Debug-build-only receiver that fakes beacon detections, so beacon-driven UI can be
 * exercised on the emulator (which has no usable Bluetooth radio).
 *
 * Fake a single beacon (the place's beaconMajor and beaconMinor; distance in
 * meters, default 1.0):
 *
 *   adb shell am broadcast \
 *     -n org.warringtontownship.parks.android/.beacon.FakeBeaconReceiver \
 *     -a org.warringtontownship.parks.FAKE_BEACON --ei major 17 --ei minor 1016 --ef distance 2.5
 *
 * Fake several beacons at once ("major/minor:distance" entries):
 *
 *   adb shell am broadcast \
 *     -n org.warringtontownship.parks.android/.beacon.FakeBeaconReceiver \
 *     -a org.warringtontownship.parks.FAKE_BEACON --es beacons "17/1016:2.5,6000/6001:10"
 *
 * Clear all fake beacons (as if you walked out of range):
 *
 *   adb shell am broadcast \
 *     -n org.warringtontownship.parks.android/.beacon.FakeBeaconReceiver \
 *     -a org.warringtontownship.parks.FAKE_BEACON_CLEAR
 *
 * Note: leaving a beacon-consuming screen calls stopScanning(), which clears these
 * values just like real detections, so re-send after navigating.
 */
@AndroidEntryPoint
class FakeBeaconReceiver : BroadcastReceiver() {

    @Inject
    lateinit var beaconScanner: BeaconScanner

    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            ACTION_FAKE_BEACON -> {
                val beacons = parseBeacons(intent)
                Log.i(TAG, "Faking beacons: $beacons")
                beaconScanner.injectSimulatedBeacons(beacons)
            }
            ACTION_FAKE_BEACON_CLEAR -> {
                Log.i(TAG, "Clearing fake beacons")
                beaconScanner.injectSimulatedBeacons(emptyList())
            }
            else -> Log.w(TAG, "Ignoring unknown action ${intent.action}")
        }
    }

    private fun parseBeacons(intent: Intent): List<DetectedBeacon> {
        intent.getStringExtra(EXTRA_BEACONS)?.let { spec ->
            return spec.split(",").mapNotNull { entry ->
                val parts = entry.trim().split(":")
                val ids = parts.getOrNull(0)?.split("/")
                val major = ids?.getOrNull(0)?.toIntOrNull()
                val minor = ids?.getOrNull(1)?.toIntOrNull()
                if (major == null || minor == null) {
                    Log.w(TAG, "Skipping malformed beacon spec '$entry' (expected major/minor:distance)")
                    return@mapNotNull null
                }
                val distance = parts.getOrNull(1)?.toDoubleOrNull() ?: DEFAULT_DISTANCE
                DetectedBeacon(majorCode = major, minorCode = minor, distance = distance)
            }
        }
        val major = intent.getIntExtra(EXTRA_MAJOR, -1)
        val minor = intent.getIntExtra(EXTRA_MINOR, -1)
        if (major < 0 || minor < 0) {
            Log.w(TAG, "Provide 'beacons', or both 'major' and 'minor'; nothing to fake")
            return emptyList()
        }
        val distance = intent.getFloatExtra(EXTRA_DISTANCE, DEFAULT_DISTANCE.toFloat())
        return listOf(DetectedBeacon(majorCode = major, minorCode = minor, distance = distance.toDouble()))
    }

    private companion object {
        const val TAG = "FakeBeaconReceiver"
        const val ACTION_FAKE_BEACON = "org.warringtontownship.parks.FAKE_BEACON"
        const val ACTION_FAKE_BEACON_CLEAR = "org.warringtontownship.parks.FAKE_BEACON_CLEAR"
        const val EXTRA_BEACONS = "beacons"
        const val EXTRA_MAJOR = "major"
        const val EXTRA_MINOR = "minor"
        const val EXTRA_DISTANCE = "distance"
        const val DEFAULT_DISTANCE = 1.0
    }
}
