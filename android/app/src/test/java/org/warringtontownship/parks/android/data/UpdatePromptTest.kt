package org.warringtontownship.parks.android.data

import com.google.gson.Gson
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.warringtontownship.parks.android.data.network.ApiVersions
import org.warringtontownship.parks.android.data.network.TrailsApiContract
import org.warringtontownship.parks.android.data.network.shouldPromptUpdate
import java.io.File

class UpdatePromptTest {

    @Test
    fun `prompts only when the server has a newer, undismissed version`() {
        assertTrue(shouldPromptUpdate(appVersion = 5, currentVersion = 6, dismissedVersion = 0))
        assertFalse(shouldPromptUpdate(appVersion = 5, currentVersion = 5, dismissedVersion = 0))
        assertFalse(shouldPromptUpdate(appVersion = 5, currentVersion = 4, dismissedVersion = 0))
        assertFalse(shouldPromptUpdate(appVersion = 5, currentVersion = 6, dismissedVersion = 6))
        // A later version prompts again after an earlier one was dismissed.
        assertTrue(shouldPromptUpdate(appVersion = 5, currentVersion = 7, dismissedVersion = 6))
    }

    @Test
    fun `the API pin and its number agree`() {
        assertEquals("v${TrailsApiContract.MAJOR}", TrailsApiContract.VERSION)
    }

    @Test
    fun `reads the published version index and this build is current`() {
        val index = Gson().fromJson(File("../../server/api/versions.json").readText(), ApiVersions::class.java)
        assertEquals(TrailsApiContract.MAJOR, index.currentVersion)
        assertFalse(shouldPromptUpdate(TrailsApiContract.MAJOR, index.currentVersion, 0))
    }
}
