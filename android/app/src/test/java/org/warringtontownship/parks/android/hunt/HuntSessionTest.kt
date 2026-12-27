package org.warringtontownship.parks.android.hunt

import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.File

class HuntSessionTest {
    @get:Rule
    val folder = TemporaryFolder()
    private lateinit var store: HuntStore
    private lateinit var session: HuntSession
    private var served = HuntData(listOf(hunt(), hunt("draft", status = "Draft", code = "DRAFT")))
    private var loads = 0
    private var online = true
    private val link = "https://trails.warringtoneac.org/hunt/t/?c=AB2CD"

    @Before
    fun setUp() {
        store = HuntStore(File(folder.root, "hunt"))
        session = newSession()
    }

    private fun newSession() = HuntSession(store, load = { loads++; LoadedHunts(served, online) })

    @Test
    fun `a dot tapped before data loads is credited`() = runBlocking {
        session.setName("Sam")
        session.offer(link)
        assertEquals(link, session.pendingLink.value)
        val result = session.redeemPending()
        assertEquals(RedeemResult.Found(hunt(), hunt().items.last()), result)
        assertNull(session.pendingLink.value)
        assertTrue(store.progress.value.isFound(hunt(), "i10"))
        assertNull(session.redeemPending())
    }

    @Test
    fun `without a name the tap waits for one`() = runBlocking {
        val item = hunt().items.last()
        assertEquals(RedeemResult.NeedsName(hunt(), item), session.redeem("ab2cd"))
        assertEquals(0, store.progress.value.foundCount(hunt()))
        assertTrue(session.setName(" Sam "))
        assertEquals("Sam", store.progress.value.name)
        assertTrue(store.progress.value.isFound(hunt(), "i10"))
        assertEquals(1, store.progress.value.foundCount(hunt()))
    }

    @Test
    fun `cancelling the name forgets the tap`() = runBlocking {
        session.redeem("ab2cd")
        session.cancelName()
        session.setName("Sam")
        assertEquals(0, store.progress.value.foundCount(hunt()))
    }

    @Test
    fun `reports repeats and unknown codes`() = runBlocking {
        session.setName("Sam")
        session.redeem("AB2CD")
        assertEquals(RedeemResult.AlreadyFound(hunt(), hunt().items.last()), session.redeem("AB2CD"))
        assertEquals(RedeemResult.Unknown, session.redeem("ZZZZZ"))
        assertEquals(RedeemResult.Unknown, session.redeem("hello"))
    }

    @Test
    fun `an unknown code checks for newer hunts`() = runBlocking {
        session.setName("Sam")
        session.load()
        served = HuntData(listOf(hunt(code = "NEWXX")))
        assertTrue(session.redeem("NEWXX") is RedeemResult.Found)
        assertEquals(2, loads)
    }

    @Test
    fun `a find is never recorded as a preview from an old copy`() = runBlocking {
        // The copy in the app, or one saved before launch day, still says Draft.
        session.setName("Sam")
        served = HuntData(listOf(hunt(status = "Draft")))
        online = false
        assertEquals(RedeemResult.Offline, session.redeem("AB2CD"))
        assertEquals(0, store.progress.value.foundCount(hunt(status = "Draft")))
        served = HuntData(listOf(hunt()))
        online = true
        assertEquals(RedeemResult.Found(hunt(), hunt().items.last()), session.redeem("AB2CD"))
    }

    @Test
    fun `a draft is checked again in case it went live`() = runBlocking {
        session.setName("Sam")
        served = HuntData(listOf(hunt(status = "Draft")))
        session.load()
        served = HuntData(listOf(hunt()))
        assertEquals(RedeemResult.Found(hunt(), hunt().items.last()), session.redeem("AB2CD"))
    }

    @Test
    fun `offline, known dots count and unknown ones ask for a connection`() = runBlocking {
        session.setName("Sam")
        online = false
        assertTrue(session.redeem("AB2CD") is RedeemResult.Found)
        assertEquals(RedeemResult.Offline, session.redeem("ZZZZZ"))
        assertEquals(RedeemResult.Unknown, session.redeem("hello"))
    }

    @Test
    fun `refreshing never replaces downloaded hunts with an older copy`() = runBlocking {
        session.load()
        served = HuntData(emptyList())
        online = false
        session.refresh()
        assertEquals(2, session.data.value?.hunts?.size)
        online = true
        session.refresh()
        assertEquals(0, session.data.value?.hunts?.size)
    }

    @Test
    fun `loads once`() = runBlocking {
        session.load()
        session.load()
        assertEquals(1, loads)
    }

    @Test
    fun `drafts are never listed but open by code`() = runBlocking {
        session.setName("Sam")
        session.load()
        assertEquals(listOf("park"), session.activeHunts().map { it.location })
        assertTrue((session.redeem("DRAFT") as RedeemResult.Found).hunt.isPreview)
    }

    @Test
    fun `one dot counts for every badge at the park that uses it`() = runBlocking {
        val dotOnly = hunt(id = "dots").copy(items = hunt().items.takeLast(1))
        served = HuntData(listOf(hunt(), dotOnly))
        session.setName("Sam")
        session.redeem("AB2CD")
        assertEquals(listOf("dots"), store.progress.value.badges.map { it.id })
    }

    @Test
    fun `an active hunt is preferred over a draft that shares its dot`() = runBlocking {
        served = HuntData(listOf(hunt(id = "next", status = "Draft"), hunt()))
        session.setName("Sam")
        assertEquals("park", (session.redeem("AB2CD") as RedeemResult.Found).hunt.id)
    }

    @Test
    fun `names must be 1 to 40 characters`() = runBlocking {
        assertFalse(session.setName("   "))
        assertFalse(session.setName("x".repeat(41)))
        assertTrue(session.setName("x".repeat(40)))
    }

    @Test
    fun `a photo completes its item after a restart`() = runBlocking {
        // Android may close the app while the camera is open.
        assertTrue(newSession().savePhoto("park", "i1", byteArrayOf(1)))
        assertTrue(store.progress.value.isFound(hunt(), "i1"))
    }

    @Test
    fun `a photo that cannot be saved does not complete the item`() = runBlocking {
        File(folder.root, "hunt").writeText("not a folder")
        assertFalse(session.savePhoto("park", "i1", byteArrayOf(1)))
        assertFalse(store.progress.value.isFound(hunt(), "i1"))
    }

    @Test
    fun `removing a photo reopens the item`() = runBlocking {
        session.savePhoto("park", "i1", byteArrayOf(1))
        session.removePhoto(hunt(), "i1")
        assertFalse(store.progress.value.isFound(hunt(), "i1"))
        assertNull(store.photoFile(hunt(), "i1"))
    }

    @Test
    fun `opening a hunt finished by a Sheet edit awards its badge`() = runBlocking {
        (1..9).forEach { session.savePhoto("park", "i$it", byteArrayOf(1)) }
        served = HuntData(listOf(hunt().copy(items = hunt().items.dropLast(1))))
        val later = newSession()
        later.load()
        later.opened("park")
        assertEquals(1, store.progress.value.badges.size)
    }
}
