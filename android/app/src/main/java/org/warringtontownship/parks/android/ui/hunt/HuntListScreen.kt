package org.warringtontownship.parks.android.ui.hunt

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Scaffold
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import org.warringtontownship.parks.android.hunt.RedeemResult

private enum class ListDialog { NAME, CODE, DELETE }

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun HuntTopBar(title: String, onBack: () -> Unit) {
    TopAppBar(
        title = { Text(title) },
        navigationIcon = {
            IconButton(onClick = onBack) {
                Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = "Back")
            }
        },
        colors = TopAppBarDefaults.topAppBarColors(
            containerColor = MaterialTheme.colorScheme.primary,
            titleContentColor = MaterialTheme.colorScheme.onPrimary,
            navigationIconContentColor = MaterialTheme.colorScheme.onPrimary,
        ),
    )
}

/** Shown while hunts load, which on a weak trail signal can take several seconds. */
@Composable
fun HuntsLoading() {
    Box(Modifier.fillMaxWidth().padding(32.dp), contentAlignment = Alignment.Center) {
        CircularProgressIndicator(Modifier.semantics { contentDescription = "Loading hunts" })
    }
}

/** Shows each of the view model's messages once. */
@Composable
fun rememberHuntMessages(viewModel: HuntViewModel): SnackbarHostState {
    val host = remember { SnackbarHostState() }
    val message by viewModel.message.collectAsStateWithLifecycle()
    LaunchedEffect(message) {
        message?.let {
            host.showSnackbar(it)
            viewModel.messageShown()
        }
    }
    return host
}

@Composable
fun HuntListScreen(
    onBack: () -> Unit,
    onOpenHunt: (String) -> Unit,
    onOpenBadge: (String) -> Unit,
    viewModel: HuntViewModel,
) {
    val data by viewModel.data.collectAsStateWithLifecycle()
    val progress by viewModel.progress.collectAsStateWithLifecycle()
    val messages = rememberHuntMessages(viewModel)
    var dialog by rememberSaveable { mutableStateOf<ListDialog?>(null) }
    val hunts = data?.hunts.orEmpty().filterNot { it.isPreview }

    Scaffold(
        topBar = { HuntTopBar("Scavenger Hunt", onBack) },
        snackbarHost = { SnackbarHost(messages) },
    ) { padding ->
        LazyColumn(
            modifier = Modifier
                .fillMaxSize()
                .padding(padding)
                .padding(horizontal = 16.dp, vertical = 8.dp),
        ) {
            item {
                Text(
                    text = "Find all the items in a hunt to earn its badge.",
                    style = MaterialTheme.typography.bodyLarge,
                    modifier = Modifier.padding(vertical = 8.dp),
                )
            }
            items(progress.badges, key = { "badge-${it.id}" }) {
                HuntBadgeCard(it, progress.name, onOpen = { onOpenBadge(it.id) })
            }
            if (data == null) item { HuntsLoading() }
            if (data != null && hunts.isEmpty()) {
                item { Text("There are no hunts right now.", modifier = Modifier.padding(vertical = 16.dp)) }
            }
            items(hunts, key = { it.id }) { hunt ->
                Card(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(vertical = 4.dp)
                        .clickable { onOpenHunt(hunt.id) },
                    elevation = CardDefaults.cardElevation(defaultElevation = 2.dp),
                ) {
                    Column(modifier = Modifier.padding(16.dp)) {
                        Text(hunt.name, style = MaterialTheme.typography.titleLarge)
                        Text(hunt.badge, style = MaterialTheme.typography.bodyMedium)
                        Text(
                            "${progress.foundCount(hunt)} of ${hunt.items.size}",
                            style = MaterialTheme.typography.bodyMedium,
                            color = MaterialTheme.colorScheme.primary,
                        )
                    }
                }
            }
            item {
                OutlinedButton(
                    onClick = { dialog = ListDialog.CODE },
                    modifier = Modifier.fillMaxWidth().padding(top = 16.dp),
                ) { Text("Enter code") }
            }
            if (progress.name.isNotEmpty()) {
                item {
                    TextButton(onClick = { dialog = ListDialog.NAME }, modifier = Modifier.fillMaxWidth()) {
                        Text("Change name (${progress.name})")
                    }
                    TextButton(onClick = { dialog = ListDialog.DELETE }, modifier = Modifier.fillMaxWidth()) {
                        Text("Delete all hunt data", color = MaterialTheme.colorScheme.error)
                    }
                }
            }
        }
    }

    when (dialog) {
        ListDialog.NAME -> NameDialog(progress.name, onSave = {
            if (viewModel.setName(it)) dialog = null
        }, onDismiss = { dialog = null })
        ListDialog.CODE -> CodeDialog(onEnter = { code ->
            dialog = null
            viewModel.redeem(code) { result ->
                result.message()?.let(viewModel::show)
                result.huntId()?.let(onOpenHunt)
            }
        }, onDismiss = { dialog = null })
        ListDialog.DELETE -> ConfirmDialog(
            title = "Delete all hunt data?",
            text = "This deletes your name, photos, progress and badges from this phone. It can't be undone.",
            confirm = "Delete",
            onConfirm = viewModel::deleteEverything,
            onDismiss = { dialog = null },
        )
        null -> Unit
    }
}

fun RedeemResult.huntId(): String? = when (this) {
    is RedeemResult.Found -> hunt.id
    is RedeemResult.AlreadyFound -> hunt.id
    is RedeemResult.NeedsName -> hunt.id
    RedeemResult.Unknown, RedeemResult.NotSaved, RedeemResult.Offline -> null
}
