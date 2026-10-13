package com.naryzach.gastracker.ui

import androidx.compose.material3.AlertDialog
import androidx.compose.material3.DatePicker
import androidx.compose.material3.DatePickerDialog
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.rememberDatePickerState
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.text.input.ImeAction
import com.naryzach.gastracker.domain.ChoiceLists
import com.naryzach.gastracker.ui.theme.Gas
import com.naryzach.gastracker.ui.theme.GasType
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneOffset

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun DatePickDialog(initial: LocalDate, onPick: (LocalDate) -> Unit, onDismiss: () -> Unit) {
    val state = rememberDatePickerState(initialSelectedDateMillis = initial.atStartOfDay(ZoneOffset.UTC).toInstant().toEpochMilli())
    DatePickerDialog(
        onDismissRequest = onDismiss,
        confirmButton = {
            TextButton(onClick = {
                state.selectedDateMillis?.let { onPick(Instant.ofEpochMilli(it).atZone(ZoneOffset.UTC).toLocalDate()) }
                onDismiss()
            }) { Text("OK", color = Gas.colors.accText) }
        },
        dismissButton = { TextButton(onClick = onDismiss) { Text("Cancel", color = Gas.colors.sub) } },
    ) { DatePicker(state) }
}

/** Asks for one short piece of text, such as the name of a new fuel grade. */
@Composable
fun TextInputDialog(
    title: String, label: String, placeholder: String, onConfirm: (String) -> Unit, onDismiss: () -> Unit, confirmLabel: String = "Add",
) {
    val c = Gas.colors
    var text by remember { mutableStateOf("") }
    val focus = remember { FocusRequester() }
    LaunchedEffect(Unit) { focus.requestFocus() }
    fun submit() { if (text.isNotBlank()) { onConfirm(text); onDismiss() } }
    AlertDialog(
        onDismissRequest = onDismiss,
        containerColor = c.bg,
        title = { Text(title, style = GasType.heading, color = c.ink) },
        text = {
            GasTextField(
                text, { text = it.take(ChoiceLists.MAX_LENGTH) }, label, placeholder = placeholder,
                imeAction = ImeAction.Done, keyboardActions = KeyboardActions(onDone = { submit() }), focusRequester = focus,
            )
        },
        confirmButton = { TextButton(enabled = text.isNotBlank(), onClick = { submit() }) { Text(confirmLabel, color = if (text.isNotBlank()) c.accText else c.sub) } },
        dismissButton = { TextButton(onClick = onDismiss) { Text("Cancel", color = c.sub) } },
    )
}

@Composable
fun ConfirmDialog(title: String, message: String, confirmLabel: String, onConfirm: () -> Unit, onDismiss: () -> Unit, danger: Boolean = true) {
    val c = Gas.colors
    AlertDialog(
        onDismissRequest = onDismiss,
        containerColor = c.card,
        title = { Text(title, style = GasType.heading, color = c.ink) },
        text = { Text(message, style = GasType.body, color = c.sub) },
        confirmButton = { TextButton(onClick = { onConfirm(); onDismiss() }) { Text(confirmLabel, color = if (danger) c.warn else c.accText) } },
        dismissButton = { TextButton(onClick = onDismiss) { Text("Cancel", color = c.sub) } },
    )
}
