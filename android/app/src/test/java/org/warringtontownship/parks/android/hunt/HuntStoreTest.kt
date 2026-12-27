package org.warringtontownship.parks.android.hunt

import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.File
import java.time.Instant

class HuntStoreTest {
    @get:Rule
    val folder = TemporaryFolder()
    private val root get() = File(folder.root, "hunt")
    private val now = Instant.parse("2027-04-01T12:00:00Z")

    @Test
    fun `progress and photos survive a restart`() {
        val hunt = hunt()
        HuntStore(root).apply {
            assertTrue(update { it.copy(name = "Sam").complete(hunt, "i1", now) })
            assertTrue(savePhoto(hunt, "i1", byteArrayOf(1, 2)))
        }
        val reopened = HuntStore(root)
        assertEquals("Sam", reopened.progress.value.name)
        assertTrue(reopened.progress.value.isFound(hunt, "i1"))
        assertArrayEquals(byteArrayOf(1, 2), reopened.photoFile(hunt, "i1")?.readBytes())
    }

    @Test
    fun `damaged progress opens as empty`() {
        root.mkdirs()
        listOf("{not json", "", "[]", "null", """{"name":null,"completed":{"park":null},"badges":[{}]}""").forEach {
            File(root, "progress.json").writeText(it)
            assertEquals(it, HuntProgress(), HuntStore(root).progress.value)
        }
    }

    @Test
    fun `reports a photo that cannot be saved`() {
        root.writeText("a file where the folder should be")
        assertFalse(HuntStore(root).savePhoto(hunt(), "i1", byteArrayOf(1)))
        assertNull(HuntStore(root).photoFile(hunt(), "i1"))
    }

    @Test
    fun `reports progress that cannot be saved`() {
        root.writeText("a file where the folder should be")
        assertFalse(HuntStore(root).update { it.copy(name = "Sam") })
    }

    @Test
    fun `preview and active photos are separate`() {
        val store = HuntStore(root)
        store.savePhoto(hunt(status = "Draft"), "i1", byteArrayOf(1))
        assertNull(store.photoFile(hunt(), "i1"))
    }

    @Test
    fun `a badge keeps its photos after starting over`() {
        val hunt = hunt(count = 2)
        val store = HuntStore(root)
        store.savePhoto(hunt, "i1", byteArrayOf(7))
        assertTrue(store.update { it.complete(hunt, "i1", now).complete(hunt, "i2", now) })
        store.update { it.startOver(hunt) }
        store.deletePhotos(hunt)
        store.savePhoto(hunt, "i1", byteArrayOf(9))
        val reopened = HuntStore(root)
        val badge = reopened.progress.value.badges.single()
        assertArrayEquals(byteArrayOf(7), reopened.badgePhotoFile(badge, "i1")?.readBytes())
        assertNull(reopened.badgePhotoFile(badge, "i2"))
        reopened.deleteAll()
        assertNull(reopened.badgePhotoFile(badge, "i1"))
    }

    @Test
    fun `a badge whose photos cannot be copied is not awarded yet`() {
        val hunt = hunt(count = 2)
        val store = HuntStore(root)
        store.savePhoto(hunt, "i1", byteArrayOf(7))
        store.update { it.complete(hunt, "i1", now) }
        File(root, "photos/badge.park").writeText("in the way")
        assertFalse(store.update { it.complete(hunt, "i2", now) })
        assertTrue(store.progress.value.badges.isEmpty())
    }

    @Test
    fun `deletes one photo, one hunt or everything`() {
        val store = HuntStore(root)
        val (a, b) = hunt("a") to hunt("b")
        listOf(a to "i1", a to "i2", b to "i1").forEach { (hunt, id) -> store.savePhoto(hunt, id, byteArrayOf(1)) }
        store.deletePhoto(a, "i1")
        assertNull(store.photoFile(a, "i1"))
        store.deletePhotos(a)
        assertNull(store.photoFile(a, "i2"))
        assertTrue(store.photoFile(b, "i1") != null)
        store.update { it.copy(name = "Sam") }
        store.deleteAll()
        assertEquals(HuntProgress(), store.progress.value)
        assertEquals(0, root.walk().count { it.isFile })
    }
}
