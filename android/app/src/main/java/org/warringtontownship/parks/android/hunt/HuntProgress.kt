package org.warringtontownship.parks.android.hunt

import java.time.Instant

/** An earned certificate. It stays even if the hunt later changes or is retired. */
data class HuntBadge(val location: String, val parkName: String, val earnedAt: String)

/** Everything a visitor has done, kept only on this phone. Dates are ISO-8601. */
data class HuntProgress(
    val name: String = "",
    /** Hunt progress key -> item id -> when it was found. */
    val completed: Map<String, Map<String, String>> = emptyMap(),
    val badges: List<HuntBadge> = emptyList(),
) {
    fun isFound(hunt: Hunt, itemId: String): Boolean = completed[hunt.progressKey]?.containsKey(itemId) == true

    fun foundCount(hunt: Hunt): Int = hunt.items.count { isFound(hunt, it.id) }

    /** Marks an item found, keeping its first date, and awards the badge if that finishes the hunt. */
    fun complete(hunt: Hunt, itemId: String, now: Instant): HuntProgress {
        if (isFound(hunt, itemId)) return refreshBadge(hunt, now)
        val found = completed[hunt.progressKey].orEmpty() + (itemId to now.toString())
        return copy(completed = completed + (hunt.progressKey to found)).refreshBadge(hunt, now)
    }

    fun uncomplete(hunt: Hunt, itemId: String): HuntProgress =
        copy(completed = completed + (hunt.progressKey to (completed[hunt.progressKey].orEmpty() - itemId)))

    fun startOver(hunt: Hunt): HuntProgress = copy(completed = completed - hunt.progressKey)

    /** Awards a finished hunt's badge. Also used on opening, since a Sheet edit can finish a hunt. */
    fun refreshBadge(hunt: Hunt, now: Instant): HuntProgress {
        val finished = hunt.items.isNotEmpty() && foundCount(hunt) == hunt.items.size
        if (hunt.isPreview || !finished || badges.any { it.location == hunt.location }) return this
        return copy(badges = badges + HuntBadge(hunt.location, hunt.name, now.toString()))
    }
}
