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

@Composable
fun CodeDialog(onEnter: (String) -> Unit, onDismiss: () -> Unit) {
    var code by rememberSaveable { mutableStateOf("") }
    val ready = code.isNotBlank()
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text("Enter code") },
        text = {
            OutlinedTextField(
                value = code,
                onValueChange = { code = it },
                label = { Text("Code") },
                supportingText = { Text("Type the 5-character code printed beside the NFC dot.") },
                singleLine = true,
                keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Characters, imeAction = ImeAction.Done),
                keyboardActions = KeyboardActions(onDone = { if (ready) onEnter(code) }),
            )
        },
        confirmButton = { TextButton(onClick = { onEnter(code) }, enabled = ready) { Text("Enter") } },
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
