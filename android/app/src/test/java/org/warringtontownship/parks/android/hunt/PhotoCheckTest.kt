package org.warringtontownship.parks.android.hunt

import org.junit.Assert.assertFalse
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
    fun `never asks when it cannot tell`() {
        assertFalse(unsure(null, listOf("Room")))
        assertFalse(unsure("flower", null))
        assertFalse(unsure("something-newer", listOf("Room")))
        // Android's recognizer has no label for spider webs.
        assertFalse(unsure("spiderweb", listOf("Room")))
    }
}
