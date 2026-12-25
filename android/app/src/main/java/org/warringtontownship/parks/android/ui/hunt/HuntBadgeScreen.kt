package org.warringtontownship.parks.android.ui.hunt

import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import coil.compose.AsyncImage

/** What a badge was earned with, so someone else can check it on this phone. */
@Composable
fun HuntBadgeScreen(badgeId: String, onBack: () -> Unit, viewModel: HuntViewModel) {
    val progress by viewModel.progress.collectAsStateWithLifecycle()
    val badge = progress.badges.find { it.id == badgeId }

    Scaffold(topBar = { HuntTopBar("Badge", onBack) }) { padding ->
        LazyColumn(
            modifier = Modifier
                .fillMaxSize()
                .padding(padding)
                .padding(horizontal = 16.dp),
        ) {
            if (badge == null) return@LazyColumn
            item { HuntBadgeCard(badge, progress.name) }
            items(badge.items, key = { it.id }) { item ->
                Text(
                    item.title,
                    style = MaterialTheme.typography.titleMedium,
                    modifier = Modifier.padding(top = 16.dp).semantics { heading() },
                )
                Text(
                    (if (item.isPhoto) "Photo taken " else "Dot found ") + badgeDate(item.foundAt),
                    style = MaterialTheme.typography.bodySmall,
                )
                viewModel.badgePhotoFile(badge, item.id)?.let { photo ->
                    AsyncImage(
                        model = photo,
                        contentDescription = "Photo for ${item.title}",
                        modifier = Modifier.fillMaxWidth().padding(vertical = 8.dp),
                    )
                }
            }
        }
    }
}
