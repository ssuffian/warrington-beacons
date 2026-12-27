package org.warringtontownship.parks.android.hunt

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.warringtontownship.parks.android.data.model.Coordinates

class ParkCheckTest {
    // Two points about 1.1 km apart, north to south. 0.001 degrees of latitude is 111 m.
    private val park = listOf(Coordinates(40.250, -75.17), Coordinates(40.240, -75.17))

    @Test
    fun `asks only when clearly away from every part of the park`() {
        assertFalse(ParkCheck.isAway(park, 40.250, -75.17, 5f))
        assertFalse(ParkCheck.isAway(park, 40.2533, -75.17, 5f))
        assertTrue(ParkCheck.isAway(park, 40.2545, -75.17, 5f))
        assertFalse(ParkCheck.isAway(park, 40.2368, -75.17, 5f))
        // 0.005 degrees of longitude is about 424 m here, not 556 m.
        assertFalse(ParkCheck.isAway(park, 40.250, -75.1655, 5f))
        assertTrue(ParkCheck.isAway(park, 40.250, -75.165, 5f))
    }

    @Test
    fun `gives an uncertain location the benefit of the doubt`() {
        assertFalse(ParkCheck.isAway(park, 40.2545, -75.17, 200f))
        assertFalse(ParkCheck.isAway(emptyList(), 0.0, 0.0, 5f))
    }
}
