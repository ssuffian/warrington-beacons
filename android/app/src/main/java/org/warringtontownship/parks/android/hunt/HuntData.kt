package org.warringtontownship.parks.android.hunt

import com.google.gson.Gson
import com.google.gson.JsonParseException

/** One thing to find. A photo item is completed with any photo, an NFC item with one of its [codes]. */
data class HuntItem(
    val id: String,
    val title: String,
    val instructions: String,
    val type: String,
    val codes: List<String>,
    /** What the photo should show, if a phone can check it ([PhotoCheck]). */
    val lookFor: String? = null,
) {
    val isPhoto: Boolean get() = type == "photo"
}

/** The items that earn one badge at a park (server/api/hunt/v1/hunts.json, generated from the master Sheet). */
data class Hunt(
    val id: String,
    val badge: String,
    val location: String,
    val name: String,
    val status: String,
    val items: List<HuntItem>,
) {
    /** Draft hunts open only from a dot or code, so staff can test them before they go live. */
    val isPreview: Boolean get() = status != "Active"

    /**
     * Progress is kept per park, so an item shared by two of its badges is found once for both.
     * Preview progress is kept apart, so going live starts everyone clean.
     */
    val progressKey: String get() = if (isPreview) "preview.$location" else location
}

data class HuntData(val hunts: List<Hunt>) {
    /** Prefers the hunt with id [inHunt], then active hunts, since a draft badge may share their dots. */
    fun find(code: String, inHunt: String? = null): Pair<Hunt, HuntItem>? =
        hunts.sortedWith(compareBy({ it.id != inHunt }, { it.isPreview })).firstNotNullOfOrNull { hunt -> hunt.items.find { code in it.codes }?.let { hunt to it } }

    companion object {
        /**
         * Null unless [json] is a complete hunt document. Gson leaves missing fields null
         * even when Kotlin declares them non-null, so check them all before use.
         */
        @Suppress("SENSELESS_COMPARISON", "USELESS_ELVIS")
        fun parse(json: String): HuntData? = try {
            Gson().fromJson(json, HuntData::class.java)?.takeIf { data ->
                data.hunts != null && data.hunts.all { hunt ->
                    hunt != null && hunt.id != null && hunt.badge != null && hunt.location != null && hunt.name != null && hunt.status != null &&
                        hunt.items != null && hunt.items.all { item ->
                            item != null && item.id != null && item.title != null && item.instructions != null &&
                                item.type != null && item.codes != null && item.codes.all { it != null }
                        }
                }
            }
        } catch (_: JsonParseException) {
            null
        }
    }
}
