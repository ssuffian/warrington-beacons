package org.warringtontownship.parks.android.ui.hunt

import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import org.warringtontownship.parks.android.hunt.HuntSession

@Composable
fun NameDialog(current: String, onSave: (String) -> Unit, onDismiss: () -> Unit) {
    var name by rememberSaveable { mutableStateOf(current) }
    EntryDialog(
        title = "What should we call you?",
        label = "Name",
        help = "Your name goes on your badge and stays on this phone.",
        value = name,
        onChange = { name = it.take(HuntSession.MAX_NAME) },
        capitalization = KeyboardCapitalization.Words,
        confirm = "Save",
        onConfirm = { onSave(name) },
        onDismiss = onDismiss,
    )
}

@Composable
fun CodeDialog(onEnter: (String) -> Unit, onDismiss: () -> Unit) {
    var code by rememberSaveable { mutableStateOf("") }
    EntryDialog(
        title = "Enter code",
        label = "Code",
        help = "Type the 5-character code printed beside the NFC dot.",
        value = code,
        onChange = { code = it },
        capitalization = KeyboardCapitalization.Characters,
        confirm = "Enter",
        onConfirm = { onEnter(code) },
        onDismiss = onDismiss,
    )
}

@Composable
private fun EntryDialog(
    title: String,
    label: String,
    help: String,
    value: String,
    onChange: (String) -> Unit,
    capitalization: KeyboardCapitalization,
    confirm: String,
    onConfirm: () -> Unit,
    onDismiss: () -> Unit,
) {
    val ready = value.isNotBlank()
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(title) },
        text = {
            OutlinedTextField(
                value = value,
                onValueChange = onChange,
                label = { Text(label) },
                supportingText = { Text(help) },
                singleLine = true,
                keyboardOptions = KeyboardOptions(capitalization = capitalization, imeAction = ImeAction.Done),
                keyboardActions = KeyboardActions(onDone = { if (ready) onConfirm() }),
            )
        },
        confirmButton = { TextButton(onClick = onConfirm, enabled = ready) { Text(confirm) } },
        dismissButton = { TextButton(onClick = onDismiss) { Text("Cancel") } },
    )
}

@Composable
fun ConfirmDialog(title: String, text: String, confirm: String, onConfirm: () -> Unit, onDismiss: () -> Unit) {
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(title) },
        text = { Text(text) },
        confirmButton = {
            TextButton(onClick = {
                onConfirm()
                onDismiss()
            }) { Text(confirm) }
        },
        dismissButton = { TextButton(onClick = onDismiss) { Text("Cancel") } },
    )
}

/** A nudge, never a refusal: recognition misses plenty of real finds. */
@Composable
fun UnsurePhotoDialog(itemTitle: String, onUse: () -> Unit, onDiscard: () -> Unit) {
    AlertDialog(
        onDismissRequest = onDiscard,
        title = { Text("Use this photo?") },
        text = { Text("We're not sure it shows this item: $itemTitle. You can use it anyway.") },
        confirmButton = { TextButton(onClick = onUse) { Text("Use photo") } },
        dismissButton = { TextButton(onClick = onDiscard) { Text("Try again") } },
    )
}
