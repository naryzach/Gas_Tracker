package com.naryzach.gastracker.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.naryzach.gastracker.domain.OptionKind
import com.naryzach.gastracker.domain.Powertrain
import com.naryzach.gastracker.ui.theme.Gas
import com.naryzach.gastracker.ui.theme.GasType

/**
 * Edit the chips offered when logging a fill-up. Places differ in what they call things (91 or 95, 7 kW or 11 kW),
 * so each list can be added to, trimmed, or put back the way the app ships it.
 */
@Composable
fun ChoicesScreen(vm: MainViewModel, onBack: () -> Unit) {
    val c = Gas.colors
    val prefs by vm.prefs.collectAsStateWithLifecycle()
    var adding by remember { mutableStateOf<Pair<Powertrain, OptionKind>?>(null) }

    Column(Modifier.fillMaxSize()) {
        SettingsHeader("Fill-up choices", onBack)
        Column(Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(horizontal = ScreenPadding).padding(bottom = 32.dp), verticalArrangement = Arrangement.spacedBy(18.dp)) {
            Text(
                "These are the choices under More details when you log a fill-up. Add the wording your stations and chargers use, " +
                    "or remove ones you never need. Past fill-ups keep what they were saved with.",
                style = GasType.body, color = c.sub,
            )
            Powertrain.entries.forEach { power ->
                Caps(power.label + " vehicles", Modifier.padding(top = 6.dp))
                OptionKind.entries.forEach { kind ->
                    ChoiceEditor(
                        title = if (kind == OptionKind.GRADE) power.gradeLabel else power.ratingLabel,
                        items = prefs.choices.of(power, kind),
                        custom = prefs.choices.isCustom(power, kind),
                        onAdd = { adding = power to kind },
                        onRemove = { vm.removeChoice(power, kind, it) },
                        onReset = { vm.resetChoices(power, kind) },
                    )
                }
            }
        }
    }

    adding?.let { (power, kind) ->
        val grade = kind == OptionKind.GRADE
        TextInputDialog(
            title = "Add " + (if (grade) power.gradeLabel else power.ratingLabel).lowercase(),
            label = if (grade) power.gradeLabel else power.ratingLabel,
            placeholder = when {
                power == Powertrain.GAS && grade -> "e.g. E85, Super"
                power == Powertrain.GAS -> "e.g. 95, 98 RON"
                grade -> "e.g. Supercharger, CCS"
                else -> "e.g. 350 kW, 32 A"
            },
            onConfirm = { vm.addChoice(power, kind, it) },
            onDismiss = { adding = null },
        )
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun ChoiceEditor(
    title: String, items: List<String>, custom: Boolean, onAdd: () -> Unit, onRemove: (String) -> Unit, onReset: () -> Unit,
) {
    val c = Gas.colors
    GasCard {
        Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(title, Modifier.weight(1f), style = GasType.itemTitle, color = c.ink)
                if (custom) {
                    Text(
                        "Reset", Modifier.clip(RoundedCornerShape(8.dp)).clickable(role = Role.Button, onClick = onReset).padding(horizontal = 8.dp, vertical = 6.dp),
                        style = GasType.bodyStrong.copy(fontSize = 13.sp), color = c.accText,
                    )
                }
            }
            FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                items.forEach { item ->
                    Row(
                        Modifier.height(36.dp).clip(RoundedCornerShape(18.dp)).background(c.bg).padding(start = 14.dp, end = 4.dp),
                        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp),
                    ) {
                        Text(item, style = GasType.bodyStrong.copy(fontSize = 13.sp), color = c.ink, maxLines = 1)
                        Box(
                            Modifier.size(28.dp).clip(CircleShape).clickable(role = Role.Button) { onRemove(item) }.semantics { contentDescription = "Remove $item" },
                            contentAlignment = Alignment.Center,
                        ) { GasIcon(GasIcons.Close, c.sub, size = 14.dp) }
                    }
                }
                Box(
                    Modifier.height(36.dp).clip(RoundedCornerShape(18.dp)).background(c.soft).clickable(role = Role.Button, onClick = onAdd)
                        .padding(horizontal = 14.dp).semantics { contentDescription = "Add to $title" },
                    contentAlignment = Alignment.Center,
                ) {
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                        GasIcon(GasIcons.Plus, c.accText, size = 14.dp, strokeWidth = 2.4f)
                        Text("Add", style = GasType.bodyStrong.copy(fontSize = 13.sp), color = c.accText)
                    }
                }
            }
            if (items.isEmpty()) Text("Nothing here yet. Add what you use, or Reset for the usual ones.", style = GasType.small, color = c.sub)
        }
    }
}
