package org.warringtontownship.parks.android.hunt

/** A hunt of photo items i1..iN, with the last one an NFC item. */
fun hunt(location: String = "park", status: String = "Active", count: Int = 10, code: String = "AB2CD", id: String = location) = Hunt(
    id = id,
    badge = "Badge $id",
    location = location,
    name = "Park $location",
    status = status,
    items = (1..count).map {
        HuntItem("i$it", "Item $it", "Find $it", if (it == count) "nfc" else "photo",
            if (it == count) listOf(code) else emptyList())
    },
)

const val HUNTS_JSON = """{"hunts":[{"id":"park","badge":"Spotter","location":"park","name":"Park","status":"Active","items":[
{"id":"web","title":"Web","instructions":"Find it","type":"photo","codes":[],"lookFor":"spiderweb"},
{"id":"dot","title":"Dot","instructions":"Tag it","type":"nfc","codes":["AB2CD"]}]}]}"""
