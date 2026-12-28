package org.warringtontownship.parks.android.hunt

import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import java.time.Instant

/** What happened when a visitor tapped a dot or entered its code. */
sealed interface RedeemResult {
    data class Found(val hunt: Hunt, val item: HuntItem) : RedeemResult
    data class AlreadyFound(val hunt: Hunt, val item: HuntItem) : RedeemResult
    data object Unknown : RedeemResult

    /** A code typed in [current] is for a hunt at another park. Nothing is counted until the visitor says so. */
    data class OtherHunt(val code: String, val hunt: Hunt, val item: HuntItem, val current: Hunt) : RedeemResult
    data object NotSaved : RedeemResult

    /** Only an older copy of the hunts was available, and it cannot tell whether this dot counts. */
    data object Offline : RedeemResult
}

/** The hunts and one visitor's progress through them, shared by every hunt screen and dot link. */
class HuntSession(
    val store: HuntStore,
    private val load: suspend () -> LoadedHunts,
) {
    private val _data = MutableStateFlow<HuntData?>(null)
    val data: StateFlow<HuntData?> = _data.asStateFlow()
    private val loading = Mutex()
    /** Whether the last load reached the network. */
    @Volatile private var online = false
    @Volatile private var loads = 0

    private val _pendingLink = MutableStateFlow<String?>(null)
    /** A tapped dot's link, held while the welcome screen shows or hunts load. */
    val pendingLink: StateFlow<String?> = _pendingLink.asStateFlow()
    private val _message = MutableStateFlow<String?>(null)
    /** A short result for whichever hunt screen is showing. */
    val message: StateFlow<String?> = _message.asStateFlow()

    /** Whether to offer the Hunt tab: a hunt is live, or something is saved here to see or delete. */
    val showTab: Flow<Boolean> = combine(_data, store.progress) { data, progress ->
        data?.hunts.orEmpty().any { !it.isPreview } || !progress.isEmpty
    }

    suspend fun load(): HuntData = _data.value ?: loading.withLock { _data.value ?: reload() }

    /** Call only while holding [loading]. */
    private suspend fun reload(): HuntData {
        val loaded = load.invoke()
        val hunts = _data.value.takeUnless { loaded.online } ?: loaded.data
        _data.value = hunts
        online = loaded.online
        loads++
        return hunts
    }

    /** Looks for newer hunts, for example one that went live since the app was last open. */
    suspend fun refresh() {
        loading.withLock { reload() }
    }

    fun show(message: String) {
        _message.value = message
    }

    fun messageShown() {
        _message.value = null
    }

    fun activeHunts(): List<Hunt> = _data.value?.hunts.orEmpty().filterNot { it.isPreview }

    fun offer(link: String?) {
        if (link != null) _pendingLink.value = link
    }

    /** Null when no dot is waiting. */
    suspend fun redeemPending(): RedeemResult? {
        val link = _pendingLink.value ?: return null
        val result = redeem(link)
        _pendingLink.compareAndSet(link, null)
        return result
    }

    /** [inHunt] is the id of the hunt a code was typed in. Leave it out for a tapped dot, which shows where the visitor is. */
    suspend fun redeem(input: String, inHunt: String? = null): RedeemResult {
        val code = HuntLink.parseCode(input) ?: return RedeemResult.Unknown
        val loadsBefore = loads
        var match = load().find(code, inHunt)
        // This copy may be from before the dot was added or its hunt went live, so look once more.
        if ((match == null || match.first.isPreview) && loads == loadsBefore) {
            loading.withLock { if (loads == loadsBefore) reload() }
            match = load().find(code, inHunt)
        }
        // Crediting a preview from an old copy would lose a visitor's find once the hunt is live.
        if ((match == null || match.first.isPreview) && !online) return RedeemResult.Offline
        if (match == null) return RedeemResult.Unknown
        val (hunt, item) = match
        // Other drafts are only for staff, who open them from their dots.
        if (inHunt != null && hunt.isPreview && hunt.id != inHunt) return RedeemResult.Unknown
        val current = load().hunts.find { it.id == inHunt }
        if (current != null && current.location != hunt.location) return RedeemResult.OtherHunt(code, hunt, item, current)
        if (store.progress.value.isFound(hunt, item.id)) return RedeemResult.AlreadyFound(hunt, item)
        return if (complete(hunt, item.id)) RedeemResult.Found(hunt, item) else RedeemResult.NotSaved
    }

    /** Takes an id rather than a [Hunt]: Android may restart the app while the camera is open. */
    suspend fun savePhoto(huntId: String, itemId: String, jpeg: ByteArray): Boolean {
        val hunt = load().hunts.find { it.id == huntId } ?: return false
        return store.savePhoto(hunt, itemId, jpeg) && complete(hunt, itemId)
    }

    fun removePhoto(hunt: Hunt, itemId: String): Boolean {
        if (!store.update { it.uncomplete(hunt, itemId) }) return false
        store.deletePhoto(hunt, itemId)
        return true
    }

    fun startOver(hunt: Hunt): Boolean {
        if (!store.update { it.startOver(hunt) }) return false
        store.deletePhotos(hunt)
        return true
    }

    /** Awards the badge if a Sheet edit removed the only items left to find. */
    fun opened(huntId: String) {
        val hunt = _data.value?.hunts?.find { it.id == huntId } ?: return
        store.update { it.refreshBadge(hunt, Instant.now()) }
    }

    private fun complete(hunt: Hunt, itemId: String) = store.update { it.found(hunt, itemId) }

    /** One item can finish several badges at its park. */
    private fun HuntProgress.found(hunt: Hunt, itemId: String): HuntProgress {
        val now = Instant.now()
        return _data.value?.hunts.orEmpty().filter { it.progressKey == hunt.progressKey }
            .fold(complete(hunt, itemId, now)) { progress, other -> progress.refreshBadge(other, now) }
    }
}
