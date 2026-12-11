package org.warringtontownship.parks.android.data.network

import retrofit2.http.GET

/** The published index of data API versions (server/api/versions.json). */
data class ApiVersions(val currentVersion: Int)

interface ApiVersionsService {
    @GET("api/versions.json")
    suspend fun getVersions(): ApiVersions
}

/**
 * Whether to ask the visitor to update the app: the server has a newer data API
 * than this build reads, and they have not already dismissed that version.
 */
fun shouldPromptUpdate(appVersion: Int, currentVersion: Int, dismissedVersion: Int): Boolean =
    currentVersion > appVersion && currentVersion > dismissedVersion
