package com.naryzach.gastracker.ui

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusDirection
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.naryzach.gastracker.domain.AddFormLogic
import com.naryzach.gastracker.domain.ChoiceLists
import com.naryzach.gastracker.domain.DistanceMode
import com.naryzach.gastracker.domain.FormField
import com.naryzach.gastracker.domain.OptionKind
import com.naryzach.gastracker.domain.Powertrain
import com.naryzach.gastracker.domain.Units
import com.naryzach.gastracker.ui.theme.Gas
import com.naryzach.gastracker.ui.theme.GasType
import java.time.format.DateTimeFormatter
import kotlin.math.roundToInt

@Composable
fun AddScreen(
    vm: MainViewModel, onAddVehicle: () -> Unit, menu: @Composable () -> Unit,
    editing: Boolean = false, onFinishEdit: () -> Unit = {},
) {
    val c = Gas.colors
    val vehicles by vm.vehicles.collectAsStateWithLifecycle()
    val fillUps by vm.fillUps.collectAsStateWithLifecycle()
    val prefs by vm.prefs.collectAsStateWithLifecycle()
    val fmt by vm.formatter.collectAsStateWithLifecycle()
    val ready by vm.ready.collectAsStateWithLifecycle()
    val focus = LocalFocusManager.current
    var showDate by remember { mutableStateOf(false) }
    var addingChoice by remember { mutableStateOf<OptionKind?>(null) }

    val form = vm.form
    val vehicle = vm.effectiveVehicle()
    val eval = remember(form, vehicle, fillUps, prefs) { vm.evaluate() }
    val units = prefs.units
    val power = vehicle?.powertrain ?: Powertrain.GAS
    val electric = power == Powertrain.ELECTRIC
    val mode = form.distanceMode ?: vm.defaultMode()
    val detailsOpen = form.detailsOpen ?: prefs.openDetailsByDefault
    // While editing, the entry itself must not count as the "last" one.
    val others = remember(fillUps, vm.editingId) { fillUps.filter { it.id != vm.editingId } }
    val last = vehicle?.let { AddFormLogic.lastFillUp(it.id, others) }
    val typical = vehicle?.let { AddFormLogic.typicalTrip(it.id, others) }
    val showErrors = vm.showFormErrors
    fun err(f: FormField) = if (showErrors) eval.errors[f] else null
    // Leaving the edit screen any way at all (including the back button) drops the half-edited form.
    if (editing) DisposableEffect(Unit) { onDispose { vm.cancelEdit() } }
    val next = KeyboardActions(onNext = { focus.moveFocus(FocusDirection.Down) })
    val done = KeyboardActions(onDone = { focus.clearFocus() })

    Column(Modifier.fillMaxSize()) {
        ScreenHeader(
            title = when {
                editing -> if (electric) "Edit charge" else "Edit fill-up"
                electric -> "Charge up"
                else -> "Fill up"
            },
            subtitle = {
                Row(
                    Modifier.clickable(role = Role.Button) { showDate = true },
                    verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp),
                ) {
                    Text(
                        form.date.format(DateTimeFormatter.ofPattern("EEE, MMM d", LocalConfiguration.current.locales[0])),
                        style = GasType.bodyStrong, color = c.ink,
                    )
                    GasIcon(GasIcons.ChevronDown, c.ink, size = 15.dp)
                }
            },
            trailing = if (editing) ({ SquareIconButton(GasIcons.Close, "Close", onFinishEdit) }) else menu,
        )

        if (ready && vehicles.isEmpty()) {
            EmptyState(
                title = "Add your first vehicle",
                body = "Pick a type and a color, then log a fill-up in a few seconds.",
                modifier = Modifier.padding(top = 40.dp),
                action = { PrimaryButton("Add a vehicle", onAddVehicle, icon = GasIcons.Plus) },
            )
            return@Column
        }

        VehicleTabs(vehicles, vehicle?.id, onSelect = vm::selectVehicle, onAdd = onAddVehicle)

        Column(Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(bottom = if (editing) 16.dp else 110.dp)) {
            ValueRow(
                label = if (electric) "kWh added" else units.volume.long.replaceFirstChar { it.uppercase() },
                value = form.volume,
                onValueChange = { v -> vm.updateForm { it.copy(volume = v) } },
                hint = last?.let { "Last: " + fmt.amountWithUnit(it.gallons, power) },
                error = err(FormField.VOLUME),
                keyboardActions = next,
            )
            ValueRow(
                label = "Price per ${fmt.energyUnit(power)}",
                value = form.price,
                onValueChange = { v -> vm.updateForm { it.copy(price = v) } },
                placeholder = "0.00",
                hint = last?.let { "Last: " + fmt.unitPrice(it.pricePerGallon, power) },
                error = err(FormField.PRICE),
                keyboardActions = next,
            )
            Row(Modifier.fillMaxWidth().padding(horizontal = ScreenPadding, vertical = 10.dp), verticalAlignment = Alignment.CenterVertically) {
                Column(Modifier.weight(1f)) {
                    Text("Distance", style = GasType.small.copy(fontWeight = androidx.compose.ui.text.font.FontWeight.SemiBold), color = c.sub)
                    Text("How you track it", style = GasType.tiny.copy(fontWeight = androidx.compose.ui.text.font.FontWeight.Medium), color = c.sub)
                }
                Segmented(
                    listOf("Trip", "Odometer"), if (mode == DistanceMode.TRIP) 0 else 1,
                    onSelect = { i -> vm.updateForm { it.copy(distanceMode = if (i == 0) DistanceMode.TRIP else DistanceMode.ODOMETER) } },
                    modifier = Modifier.width(188.dp),
                )
            }
            Hairline()
            val distanceWord = units.distance.long.replaceFirstChar { it.uppercase() }
            if (mode == DistanceMode.TRIP) {
                ValueRow(
                    label = "$distanceWord driven",
                    value = form.trip,
                    onValueChange = { v -> vm.updateForm { it.copy(trip = v) } },
                    hint = typical?.let { (lo, hi) ->
                        val a = (Units.distanceOf(lo, units.distance) / 10).roundToInt() * 10
                        val b = (Units.distanceOf(hi, units.distance) / 10).roundToInt() * 10
                        "Typical: $a to $b"
                    },
                    error = err(FormField.DISTANCE),
                    imeAction = ImeAction.Done,
                    keyboardActions = done,
                )
            } else {
                ValueRow(
                    label = "Odometer now",
                    value = form.odometer,
                    onValueChange = { v -> vm.updateForm { it.copy(odometer = v) } },
                    hint = eval.previousOdometerMiles?.let { "Last: " + fmt.distanceWithUnit(it, 0) } ?: "Your first reading is a starting point",
                    error = err(FormField.ODOMETER),
                    imeAction = ImeAction.Done,
                    keyboardActions = done,
                )
                eval.milesSinceLast?.let {
                    Row(Modifier.fillMaxWidth().padding(horizontal = ScreenPadding, vertical = 10.dp)) {
                        Pill(fmt.distanceWithUnit(it, 0) + " since your last fill-up")
                    }
                }
            }

            SummaryBlock(
                leftLabel = "Total", leftValue = eval.total?.let { fmt.money(it) } ?: Formatter_DASH,
                rightLabel = if (electric) "Efficiency" else "Mileage",
                rightValue = if (eval.mpg != null) fmt.efficiencyNumber(eval.mpg, power) else Formatter_DASH,
                rightUnit = if (eval.mpg != null) fmt.efficiencyLabel(power) else null,
                modifier = Modifier.padding(horizontal = ScreenPadding, vertical = 16.dp),
            )

            ToggleRow(
                if (electric) "Charged to full" else "Full tank", "Keeps ${fmt.efficiencyLabel(power)} accurate", form.fullTank,
                onChange = { on -> vm.updateForm { it.copy(fullTank = on) } },
            )
            DisclosureRow(
                "More details", if (electric) "charger, type, speed, notes" else "station, grade, octane, notes", detailsOpen,
                onToggle = { vm.updateForm { it.copy(detailsOpen = !detailsOpen) } },
            )
            if (detailsOpen) {
                Column(Modifier.padding(horizontal = ScreenPadding).padding(bottom = 8.dp), verticalArrangement = Arrangement.spacedBy(14.dp)) {
                    GasTextField(
                        form.station, { v -> vm.updateForm { it.copy(station = v) } }, power.stationLabel,
                        placeholder = if (electric) "Where did you charge?" else "Where did you fill up?",
                    )
                    Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                        Caps(power.gradeLabel)
                        ChipChoices(
                            ChoiceLists.withSelected(prefs.choices.of(power, OptionKind.GRADE), form.grade), form.grade,
                            { g -> vm.updateForm { it.copy(grade = g) } }, onAdd = { addingChoice = OptionKind.GRADE },
                        )
                    }
                    Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                        Caps(power.ratingLabel)
                        ChipChoices(
                            ChoiceLists.withSelected(prefs.choices.of(power, OptionKind.RATING), form.rating), form.rating,
                            { r -> vm.updateForm { it.copy(rating = r) } }, onAdd = { addingChoice = OptionKind.RATING },
                        )
                    }
                    GasTextField(
                        form.notes, { v -> vm.updateForm { it.copy(notes = v) } }, "Notes", placeholder = "Anything worth remembering",
                        singleLine = false, minHeight = 84.dp, imeAction = ImeAction.Default,
                    )
                }
                ToggleRow(
                    "I missed logging the last fill-up", "Skips efficiency for this one so it stays honest", form.missedPrevious,
                    onChange = { on -> vm.updateForm { it.copy(missedPrevious = on) } },
                )
            }
            Spacer(Modifier.height(8.dp))
        }
        if (editing) {
            Column(Modifier.padding(horizontal = ScreenPadding).padding(bottom = 16.dp)) {
                PrimaryButton("Save changes", onClick = { vm.saveFillUp(onFinishEdit) })
            }
        }
    }

    addingChoice?.let { kind ->
        val gradeKind = kind == OptionKind.GRADE
        TextInputDialog(
            title = "Add " + (if (gradeKind) power.gradeLabel else power.ratingLabel).lowercase(),
            label = if (gradeKind) power.gradeLabel else power.ratingLabel,
            placeholder = when {
                !electric && gradeKind -> "e.g. E85, Super"
                !electric -> "e.g. 95, 98 RON"
                gradeKind -> "e.g. Supercharger, CCS"
                else -> "e.g. 350 kW, 32 A"
            },
            onConfirm = { vm.addChoice(power, kind, it, select = true) },
            onDismiss = { addingChoice = null },
        )
    }
    if (showDate) {
        DatePickDialog(form.date, onPick = { d -> vm.updateForm { it.copy(date = d) } }, onDismiss = { showDate = false })
    }
}

private const val Formatter_DASH = "—"
