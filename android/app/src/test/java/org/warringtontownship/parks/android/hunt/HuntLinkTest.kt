package org.warringtontownship.parks.android.hunt

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class HuntLinkTest {
    @Test
    fun `accepts typed codes and dot links`() {
        listOf("ab2cd", " AB2 CD ", "AB2-CD", "https://trails.warringtoneac.org/hunt/t/?c=ab2cd",
            " https://trails.warringtoneac.org/hunt/t/?c=AB2CD\n")
            .forEach { assertEquals(it, "AB2CD", HuntLink.parseCode(it)) }
    }

    @Test
    fun `rejects anything else`() {
        listOf("", "AB2C", "AB2CDE", "AB0CD", "https://example.com/hunt/t/?c=AB2CD",
            "https://trails.warringtoneac.org/x?c=AB2CD", "https://trails.warringtoneac.org/hunt/t/",
            "https://trails.warringtoneac.org/hunt/t/?d=AB2CD", "http://[bad")
            .forEach { assertNull(it, HuntLink.parseCode(it)) }
    }

    @Test
    fun `finds the hunt and item for a code`() {
        val data = HuntData(listOf(hunt("a", code = "AAAAA"), hunt("b", code = "BBBBB")))
        assertEquals("b" to "i10", data.find("BBBBB")?.let { (hunt, item) -> hunt.location to item.id })
        assertNull(data.find("CCCCC"))
    }
}
