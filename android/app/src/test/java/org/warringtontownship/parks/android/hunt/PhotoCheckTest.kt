package org.warringtontownship.parks.android.hunt

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class PhotoCheckTest {
    private fun unsure(lookFor: String?, labels: List<String>?) = PhotoCheck.isUnsure(lookFor, labels)

    @Test
    fun `accepts a photo with any expected label`() {
        assertFalse(unsure("flower", listOf("Sky", "Petal")))
        assertFalse(unsure("leaves", listOf("Plant")))
        assertFalse(unsure("nature", listOf("Rock")))
    }

    @Test
    fun `asks about a photo without one`() {
        assertTrue(unsure("flower", listOf("Room", "Television")))
        assertTrue(unsure("leaves", emptyList()))
    }

    @Test
    fun `asks one question, whatever the reasons`() {
        assertNull(PhotoCheck.question("Web", unlikely = false, awayFrom = null))
        assertEquals("We're not sure it shows this item: Web. You can use it anyway.",
            PhotoCheck.question("Web", unlikely = true, awayFrom = null))
        assertEquals("You don't seem to be at Mill Creek Park. You can use it anyway.",
            PhotoCheck.question("Web", unlikely = false, awayFrom = "Mill Creek Park"))
        assertEquals("You don't seem to be at Mill Creek Park, and we're not sure it shows this item: Web. You can use it anyway.",
            PhotoCheck.question("Web", unlikely = true, awayFrom = "Mill Creek Park"))
    }

    @Test
    fun `never asks when it cannot tell`() {
        assertFalse(unsure(null, listOf("Room")))
        assertFalse(unsure("flower", null))
        assertFalse(unsure("something-newer", listOf("Room")))
        // Android's recognizer has no label for spider webs.
        assertFalse(unsure("spiderweb", listOf("Room")))
    }
}
