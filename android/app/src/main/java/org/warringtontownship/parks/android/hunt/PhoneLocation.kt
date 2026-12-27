package org.warringtontownship.parks.android.hunt

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.location.Location
import android.location.LocationManager
import android.os.CancellationSignal
import androidx.core.content.ContextCompat
import dagger.hilt.android.qualifiers.ApplicationContext
import kotlinx.coroutines.suspendCancellableCoroutine
import javax.inject.Inject
import kotlin.coroutines.resume

class PhoneLocation @Inject constructor(@ApplicationContext private val context: Context) {
    /**
     * Where the phone is now, or null if that isn't known. Never asks for permission: the maps
     * already do, and a hunt works without it. An approximate location is too vague to use.
     */
    suspend fun current(): Location? {
        if (ContextCompat.checkSelfPermission(context, Manifest.permission.ACCESS_FINE_LOCATION) !=
            PackageManager.PERMISSION_GRANTED
        ) return null
        val manager = context.getSystemService(LocationManager::class.java)
        val provider = listOf(LocationManager.FUSED_PROVIDER, LocationManager.GPS_PROVIDER)
            .find { it in manager.allProviders } ?: return null
        return suspendCancellableCoroutine { result ->
            val signal = CancellationSignal()
            result.invokeOnCancellation { signal.cancel() }
            manager.getCurrentLocation(provider, signal, context.mainExecutor) { location ->
                if (result.isActive) result.resume(location?.takeIf { it.hasAccuracy() })
            }
        }
    }
}
