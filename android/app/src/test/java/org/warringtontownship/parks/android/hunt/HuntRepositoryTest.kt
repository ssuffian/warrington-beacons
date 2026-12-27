package org.warringtontownship.parks.android.hunt

import kotlinx.coroutines.runBlocking
import okhttp3.ResponseBody
import okhttp3.ResponseBody.Companion.toResponseBody
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import org.warringtontownship.parks.android.data.network.HuntApiService
import java.io.File
import java.io.IOException

class HuntRepositoryTest {
    @get:Rule
    val folder = TemporaryFolder()
    private val saved get() = File(folder.root, "hunts.json")
    private val bundled = HUNTS_JSON.replace("\"Park\"", "\"Bundled\"")

    private fun load(response: () -> String) = runBlocking {
        HuntRepository(object : HuntApiService {
            override suspend fun getHunts(): ResponseBody = response().toResponseBody()
        }, saved) { bundled }.load()
    }

    @Test
    fun `uses the network, then the last good copy, then the bundled copy`() {
        assertEquals("Bundled", load { throw IOException("offline") }.data.hunts[0].name)
        assertEquals("Park", load { HUNTS_JSON }.data.hunts[0].name)
        assertEquals("Park", load { throw IOException("offline") }.data.hunts[0].name)
        assertEquals(listOf(true, false), listOf(load { HUNTS_JSON }, load { throw IOException("offline") }).map { it.online })
    }

    @Test
    fun `an unusable response counts as a failure`() {
        load { HUNTS_JSON }
        listOf("<html>Sign in to Wi-Fi</html>", "{}", "null", """{"hunts":[{"location":"x"}]}""",
            """{"hunts":[null]}""").forEach { body ->
            assertEquals(body, "Park", load { body }.data.hunts[0].name)
        }
    }

    @Test
    fun `a damaged saved copy falls back to the bundled copy`() {
        saved.writeText("{oops")
        assertEquals("Bundled", load { throw IOException("offline") }.data.hunts[0].name)
    }

    @Test
    fun `the published and bundled files decode`() {
        // The publisher can change the server file, so only check that it is usable.
        val published = HuntData.parse(File("../../server/api/hunt/v1/hunts.json").readText())
        assertNotNull(published)
        assertEquals(4, HuntData.parse(File("src/main/assets/hunts.json").readText())?.hunts?.size)
    }
}
