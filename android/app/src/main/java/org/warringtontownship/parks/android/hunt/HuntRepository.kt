package org.warringtontownship.parks.android.hunt

import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.warringtontownship.parks.android.data.network.HuntApiService
import java.io.File
import java.io.IOException

/** Loads hunts from the network, else the last good copy, else the copy shipped in the app. */
class HuntRepository(
    private val api: HuntApiService,
    private val savedCopy: File,
    private val bundledCopy: () -> String,
) {
    suspend fun load(): HuntData = withContext(Dispatchers.IO) {
        fromNetwork() ?: fromSavedCopy() ?: HuntData.parse(bundledCopy()) ?: HuntData(emptyList())
    }

    private suspend fun fromNetwork(): HuntData? = try {
        val body = api.getHunts().use { it.string() }
        HuntData.parse(body)?.also { write(savedCopy, body.toByteArray()) }
    } catch (cancelled: CancellationException) {
        throw cancelled
    } catch (_: Exception) {
        null
    }

    private fun fromSavedCopy(): HuntData? = try {
        HuntData.parse(savedCopy.readText())
    } catch (_: IOException) {
        null
    }
}
