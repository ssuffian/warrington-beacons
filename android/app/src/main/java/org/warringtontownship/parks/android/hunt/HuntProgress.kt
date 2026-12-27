package org.warringtontownship.parks.android.hunt

import java.time.Instant

/** An earned certificate. It stays even if the hunt later changes or is retired. */
data class HuntBadge(
    /** The id of the hunt that earned it. */
    val id: String,
    val name: String,
    val location: String,
    val parkName: String,
    val earnedAt: String,
    val items: List<HuntBadgeItem>,
)

/** What was found for a badge. [HuntStore] keeps the badge's own copy of each photo. */
data class HuntBadgeItem(val id: String, val title: String, val isPhoto: Boolean, val foundAt: String)

/** Everything a visitor has done, kept only on this phone. Dates are ISO-8601. */
data class HuntProgress(
    /** Hunt progress key -> item id -> when it was found. */
    val completed: Map<String, Map<String, String>> = emptyMap(),
    val badges: List<HuntBadge> = emptyList(),
) {
    val isEmpty: Boolean get() = badges.isEmpty() && completed.values.all { it.isEmpty() }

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

    fun startOver(hunt: Hunt): HuntProgress =
        copy(completed = completed + (hunt.progressKey to (completed[hunt.progressKey].orEmpty() - hunt.items.map { it.id })))

    /** Awards a finished hunt's badge. Also used on opening, since a Sheet edit can finish a hunt. */
    fun refreshBadge(hunt: Hunt, now: Instant): HuntProgress {
        val finished = hunt.items.isNotEmpty() && foundCount(hunt) == hunt.items.size
        if (hunt.isPreview || !finished || badges.any { it.id == hunt.id }) return this
        val found = completed.getValue(hunt.progressKey)
        val items = hunt.items.map { HuntBadgeItem(it.id, it.title, it.isPhoto, found.getValue(it.id)) }
        return copy(badges = badges + HuntBadge(hunt.id, hunt.badge, hunt.location, hunt.name, now.toString(), items))
    }
}
