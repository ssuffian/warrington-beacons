package org.warringtontownship.parks.android.ui.hunt

import android.content.ActivityNotFoundException
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts.PickVisualMedia
import androidx.activity.result.contract.ActivityResultContracts.TakePicture
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.outlined.Circle
import androidx.compose.material3.Button
import androidx.compose.material3.Card
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Scaffold
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import androidx.core.content.FileProvider
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import coil.compose.AsyncImage
import coil.request.ImageRequest
import org.warringtontownship.parks.android.hunt.HuntItem
import java.io.File

private const val HOLD_PHONE = "Hold your phone against the dot at each spot. If a notification appears, tap it."

@Composable
fun HuntScreen(
    huntId: String,
    onBack: () -> Unit,
    onOpenHunt: (String) -> Unit,
    onOpenBadge: (String) -> Unit,
    viewModel: HuntViewModel,
) {
    val context = LocalContext.current
    val data by viewModel.data.collectAsStateWithLifecycle()
    val progress by viewModel.progress.collectAsStateWithLifecycle()
    val photoVersion by viewModel.photoVersion.collectAsStateWithLifecycle()
    val unsurePhoto by viewModel.unsurePhoto.collectAsStateWithLifecycle()
    val otherHunt by viewModel.otherHunt.collectAsStateWithLifecycle()
    val messages = rememberHuntMessages(viewModel)
    val listState = rememberLazyListState()
    var enteringCode by rememberSaveable { mutableStateOf(false) }
    var startingOver by rememberSaveable { mutableStateOf(false) }

    // Saved, and registered before any data loads, because Android may close the app
    // while the camera is open and deliver the photo to a new copy of this screen.
    var photoItem by rememberSaveable { mutableStateOf<String?>(null) }
    val camera = rememberLauncherForActivityResult(TakePicture()) { taken ->
        val item = photoItem
        if (taken && item != null) viewModel.savePhoto(huntId, item, cameraUri(context), justTaken = true)
        photoItem = null
    }
    val picker = rememberLauncherForActivityResult(PickVisualMedia()) { picked ->
        val item = photoItem
        if (picked != null && item != null) viewModel.savePhoto(huntId, item, picked, justTaken = false)
        photoItem = null
    }

    val hunt = data?.hunts?.find { it.id == huntId }
    val badge = progress.badges.find { it.id == huntId && hunt?.isPreview != true }
    LaunchedEffect(hunt) { viewModel.opened(huntId) }
    LaunchedEffect(badge) { if (badge != null) listState.animateScrollToItem(0) }

    Scaffold(
        topBar = { HuntTopBar(hunt?.name ?: "Scavenger Hunt", onBack) },
        snackbarHost = { SnackbarHost(messages) },
    ) { padding ->
        LazyColumn(
            state = listState,
            modifier = Modifier
                .fillMaxSize()
                .padding(padding)
                .padding(horizontal = 16.dp),
        ) {
            if (hunt == null) {
                item {
                    if (data == null) HuntsLoading() else Text("This hunt has ended.", Modifier.padding(vertical = 16.dp))
                }
                return@LazyColumn
            }
            badge?.let { item(key = "badge") { HuntBadgeCard(it, onOpen = { onOpenBadge(it.id) }) } }
            item(key = "count") {
                Text(
                    text = (if (hunt.isPreview) "Preview: " else "") +
                        "${progress.foundCount(hunt)} of ${hunt.items.size} found",
                    style = MaterialTheme.typography.titleLarge,
                    color = MaterialTheme.colorScheme.primary,
                    modifier = Modifier.padding(vertical = 12.dp).semantics { heading() },
                )
            }
            val (photos, dots) = hunt.items.partition { it.isPhoto }
            if (photos.isNotEmpty()) item(key = "photos") { HuntSectionTitle("Take a photo") }
            items(photos, key = { it.id }) { item ->
                HuntItemCard(
                    item = item,
                    found = progress.isFound(hunt, item.id),
                    photo = remember(item.id, photoVersion, progress) { viewModel.photoFile(hunt, item.id) },
                    onTakePhoto = {
                        photoItem = item.id
                        try {
                            cameraFile(context).parentFile?.mkdirs()
                            camera.launch(cameraUri(context))
                        } catch (_: ActivityNotFoundException) {
                            photoItem = null
                            viewModel.show("No camera app was found. Choose a photo instead.")
                        }
                    },
                    onChoosePhoto = {
                        photoItem = item.id
                        picker.launch(PickVisualMediaRequest(PickVisualMedia.ImageOnly))
                    },
                    onRemovePhoto = { viewModel.removePhoto(hunt, item.id) },
                )
            }
            if (dots.isNotEmpty()) {
                item(key = "dots") {
                    HuntSectionTitle("Find the dot")
                    Text(HOLD_PHONE, style = MaterialTheme.typography.bodyMedium, modifier = Modifier.padding(bottom = 8.dp))
                }
            }
            items(dots, key = { it.id }) { item -> HuntItemCard(item, found = progress.isFound(hunt, item.id)) }
            if (dots.any { !progress.isFound(hunt, it.id) }) {
                item(key = "code") {
                    TextButton(onClick = { enteringCode = true }, modifier = Modifier.fillMaxWidth()) {
                        Text("Dot not scanning? Type its code.")
                    }
                }
            }
            item(key = "start-over") {
                TextButton(
                    onClick = { startingOver = true },
                    enabled = progress.foundCount(hunt) > 0,
                    modifier = Modifier.fillMaxWidth().padding(vertical = 8.dp),
                ) { Text("Start over") }
            }
        }
    }

    fun redeem(code: String, inHunt: String?) = viewModel.redeem(code, inHunt) { result ->
        result.message()?.let(viewModel::show)
        result.huntId()?.takeIf { it != huntId }?.let(onOpenHunt)
    }
    val other = otherHunt?.takeIf { it.current.id == huntId }
    if (unsurePhoto?.huntId == huntId) {
        UnsurePhotoDialog(unsurePhoto?.question.orEmpty(), viewModel::useUnsurePhoto, viewModel::discardUnsurePhoto)
    } else if (other != null) {
        OtherHuntDialog(
            other,
            onCount = {
                viewModel.otherHuntAnswered()
                redeem(other.code, inHunt = null)
            },
            onRetype = {
                viewModel.otherHuntAnswered()
                enteringCode = true
            },
            onDismiss = viewModel::otherHuntAnswered,
        )
    } else if (enteringCode) {
        CodeDialog(onEnter = { code ->
            enteringCode = false
            redeem(code, inHunt = huntId)
        }, onDismiss = { enteringCode = false })
    } else if (startingOver && hunt != null) {
        ConfirmDialog(
            title = "Start over?",
            text = "This clears your progress and photos for ${hunt.name}. You keep any badge you earned, with its photos.",
            confirm = "Start over",
            onConfirm = { viewModel.startOver(hunt) },
            onDismiss = { startingOver = false },
        )
    }
}

private fun cameraUri(context: android.content.Context) =
    FileProvider.getUriForFile(context, "${context.packageName}.huntcamera", cameraFile(context))

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun HuntItemCard(
    item: HuntItem,
    found: Boolean,
    photo: File? = null,
    onTakePhoto: () -> Unit = {},
    onChoosePhoto: () -> Unit = {},
    onRemovePhoto: () -> Unit = {},
) {
    Card(modifier = Modifier.fillMaxWidth().padding(vertical = 4.dp)) {
        Column(modifier = Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Row(
                horizontalArrangement = Arrangement.spacedBy(12.dp),
                modifier = Modifier.semantics(mergeDescendants = true) { heading() },
            ) {
                Icon(
                    if (found) Icons.Default.CheckCircle else Icons.Outlined.Circle,
                    contentDescription = null,
                    tint = MaterialTheme.colorScheme.primary,
                )
                Column {
                    Text(item.title, style = MaterialTheme.typography.titleMedium)
                    Text(
                        if (found) "Found" else "Not found yet",
                        style = MaterialTheme.typography.bodySmall,
                    )
                }
            }
            Text(item.instructions, style = MaterialTheme.typography.bodyMedium)
            if (photo != null) {
                AsyncImage(
                    model = ImageRequest.Builder(LocalContext.current)
                        .data(photo)
                        .memoryCacheKey("${photo.path}-${photo.lastModified()}")
                        .build(),
                    contentDescription = "Your photo for ${item.title}",
                    modifier = Modifier.heightIn(max = 220.dp),
                )
            }
            if (item.isPhoto) {
                FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    if (found) {
                        OutlinedButton(onClick = onTakePhoto) { Text("Retake photo") }
                    } else {
                        Button(onClick = onTakePhoto) { Text("Take photo") }
                    }
                    OutlinedButton(onClick = onChoosePhoto) { Text("Choose photo") }
                    if (found) TextButton(onClick = onRemovePhoto) { Text("Remove photo") }
                }
            }
        }
    }
}
