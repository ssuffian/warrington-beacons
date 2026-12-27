package org.warringtontownship.parks.android.hunt

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.Instant

class HuntProgressTest {
    private val day1 = Instant.parse("2027-04-01T12:00:00Z")
    private val day2 = Instant.parse("2027-04-02T12:00:00Z")

    private fun HuntProgress.completeAll(hunt: Hunt, now: Instant = day1) =
        hunt.items.fold(this) { progress, item -> progress.complete(hunt, item.id, now) }

    @Test
    fun `completing every item awards one badge`() {
        val hunt = hunt()
        val nine = hunt.items.dropLast(1).fold(HuntProgress()) { p, i -> p.complete(hunt, i.id, day1) }
        assertTrue(nine.badges.isEmpty())
        val done = nine.complete(hunt, "i10", day2)
        val badge = done.badges.single()
        assertEquals(listOf("park", "Badge park", "Park park", day2.toString()),
            listOf(badge.id, badge.name, badge.parkName, badge.earnedAt))
        // Copied into the badge, so it still shows what was found after the hunt changes.
        assertEquals(10, badge.items.size)
        assertEquals(HuntBadgeItem("i1", "Item 1", isPhoto = true, foundAt = day1.toString()), badge.items.first())
        assertEquals(HuntBadgeItem("i10", "Item 10", isPhoto = false, foundAt = day2.toString()), badge.items.last())
    }

    @Test
    fun `completing again keeps the first date`() {
        val hunt = hunt()
        val progress = HuntProgress().complete(hunt, "i1", day1).complete(hunt, "i1", day2)
        assertEquals(day1.toString(), progress.completed["park"]?.get("i1"))
    }

    @Test
    fun `a second full run keeps the first badge`() {
        val hunt = hunt()
        val again = HuntProgress().completeAll(hunt).startOver(hunt).completeAll(hunt, day2)
        assertEquals(listOf(day1.toString()), again.badges.map { it.earnedAt })
    }

    @Test
    fun `a preview earns no badge and does not count toward the active hunt`() {
        val progress = HuntProgress().completeAll(hunt(status = "Draft"))
        assertTrue(progress.badges.isEmpty())
        assertEquals(0, progress.foundCount(hunt()))
        assertEquals(10, progress.foundCount(hunt(status = "Draft")))
    }

    @Test
    fun `removing items or starting over keeps the badge`() {
        val hunt = hunt()
        val done = HuntProgress().completeAll(hunt)
        assertEquals(1, done.uncomplete(hunt, "i1").badges.size)
        assertFalse(done.uncomplete(hunt, "i1").isFound(hunt, "i1"))
        assertEquals(1, done.startOver(hunt).badges.size)
        assertEquals(0, done.startOver(hunt).foundCount(hunt))
    }

    @Test
    fun `sheet changes never remove a badge and can complete a hunt`() {
        val done = HuntProgress().completeAll(hunt())
        assertEquals(1, done.refreshBadge(hunt(count = 11), day2).badges.size)
        val nine = (1..9).fold(HuntProgress()) { p, i -> p.complete(hunt(), "i$i", day1) }
        assertEquals(1, nine.refreshBadge(hunt(count = 9), day2).badges.size)
    }

    @Test
    fun `items no longer in the hunt are not counted`() {
        val progress = HuntProgress().completeAll(hunt(count = 10))
        assertEquals(5, progress.foundCount(hunt(count = 5)))
    }

    @Test
    fun `parks are independent`() {
        val progress = HuntProgress().complete(hunt("a"), "i1", day1)
        assertTrue(progress.isFound(hunt("a"), "i1"))
        assertFalse(progress.isFound(hunt("b"), "i1"))
    }

    @Test
    fun `an item shared by two badges at a park counts for both`() {
        val big = hunt()
        val small = hunt(id = "small").copy(items = big.items.take(2))
        val progress = HuntProgress().complete(big, "i1", day1).complete(big, "i2", day1).refreshBadge(small, day1)
        assertEquals(listOf("small"), progress.badges.map { it.id })
        val restarted = progress.startOver(small)
        assertEquals(0, restarted.foundCount(small))
        assertEquals(1, HuntProgress().completeAll(big).startOver(small.copy(items = small.items.take(1)))
            .completed.getValue("park").keys.count { it == "i2" })
    }

    @Test
    fun `an empty hunt is never complete`() {
        assertTrue(HuntProgress().refreshBadge(hunt(count = 0), day1).badges.isEmpty())
    }
}
