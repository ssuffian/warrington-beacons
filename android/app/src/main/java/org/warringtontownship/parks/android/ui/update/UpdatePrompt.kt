package org.warringtontownship.parks.android.ui.update

import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.ui.platform.LocalUriHandler
import androidx.hilt.navigation.compose.hiltViewModel
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import dagger.hilt.android.lifecycle.HiltViewModel
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch
import org.warringtontownship.parks.android.data.network.ApiVersionsService
import org.warringtontownship.parks.android.data.network.TrailsApiContract
import org.warringtontownship.parks.android.data.network.shouldPromptUpdate
import org.warringtontownship.parks.android.data.prefs.AppPreferences
import javax.inject.Inject

const val PLAY_STORE_URL =
    "https://play.google.com/store/apps/details?id=org.warringtontownship.talkingtrails"

@HiltViewModel
class UpdatePromptViewModel @Inject constructor(
    private val versions: ApiVersionsService,
    private val preferences: AppPreferences,
) : ViewModel() {
    /** The newer data API version to prompt for, or null for no prompt. */
    private val _newerVersion = MutableStateFlow<Int?>(null)
    val newerVersion: StateFlow<Int?> = _newerVersion.asStateFlow()

    init {
        viewModelScope.launch {
            // A failed check (offline, server error) never prompts.
            val current = runCatching { versions.getVersions().currentVersion }.getOrNull() ?: return@launch
            if (shouldPromptUpdate(TrailsApiContract.MAJOR, current, preferences.dismissedUpdateVersion())) {
                _newerVersion.value = current
            }
        }
    }

    /** Asks once per newer version, whether the visitor updates or not. */
    fun dismiss() {
        _newerVersion.value?.let(preferences::setDismissedUpdateVersion)
        _newerVersion.value = null
    }
}

@Composable
fun UpdatePrompt(viewModel: UpdatePromptViewModel = hiltViewModel()) {
    val newerVersion by viewModel.newerVersion.collectAsState()
    if (newerVersion == null) return
    val uriHandler = LocalUriHandler.current
    AlertDialog(
        onDismissRequest = viewModel::dismiss,
        title = { Text("Update available") },
        text = { Text("A newer version of Warrington Talking Trails is available. Update to get the latest trails and places.") },
        confirmButton = {
            TextButton(onClick = {
                viewModel.dismiss()
                uriHandler.openUri(PLAY_STORE_URL)
            }) { Text("Update") }
        },
        dismissButton = { TextButton(onClick = viewModel::dismiss) { Text("Not Now") } },
    )
}
