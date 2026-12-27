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
import org.warringtontownship.parks.android.hunt.RedeemResult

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

/** Shown when a typed code is for another park, which is often just a typing mistake. */
@Composable
fun OtherHuntDialog(other: RedeemResult.OtherHunt, onCount: () -> Unit, onRetype: () -> Unit, onDismiss: () -> Unit) {
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text("That code is for another hunt") },
        text = {
            Text("${other.code} is for ${other.item.title} at ${other.hunt.name}, not ${other.current.name}. " +
                "Count it for ${other.hunt.name}, or type the code again?")
        },
        confirmButton = { TextButton(onClick = onCount) { Text("Count it") } },
        dismissButton = { TextButton(onClick = onRetype) { Text("Type it again") } },
    )
}

/** A nudge, never a refusal: the checks get plenty of real finds wrong. */
@Composable
fun UnsurePhotoDialog(question: String, onUse: () -> Unit, onDiscard: () -> Unit) {
    AlertDialog(
        onDismissRequest = onDiscard,
        title = { Text("Use this photo?") },
        text = { Text(question) },
        confirmButton = { TextButton(onClick = onUse) { Text("Use photo") } },
        dismissButton = { TextButton(onClick = onDiscard) { Text("Try again") } },
    )
}
