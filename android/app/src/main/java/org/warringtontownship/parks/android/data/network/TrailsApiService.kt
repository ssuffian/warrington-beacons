package org.warringtontownship.parks.android.data.network

import org.warringtontownship.parks.android.data.model.TrailsData
import retrofit2.http.GET

object TrailsApiContract {
    // scripts/validate_app_builds.py reads VERSION as a literal; keep both in step.
    const val VERSION = "v5"
    const val MAJOR = 5
    const val DATA_PATH = "api/$VERSION/trails.json"
    const val KML_PATH = "api/$VERSION/talking-trails.kml"
}

interface TrailsApiService {
    @GET(TrailsApiContract.KML_PATH)
    suspend fun getTrailKml(): okhttp3.ResponseBody

    @GET(TrailsApiContract.DATA_PATH)
    suspend fun getTrailsData(): TrailsData
}
