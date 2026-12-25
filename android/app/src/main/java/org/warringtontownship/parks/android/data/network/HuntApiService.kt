package org.warringtontownship.parks.android.data.network

import okhttp3.ResponseBody
import retrofit2.http.GET

interface HuntApiService {
    /** Hunts have their own contract, separate from [TrailsApiContract]. */
    @GET("api/hunt/v1/hunts.json")
    suspend fun getHunts(): ResponseBody
}
