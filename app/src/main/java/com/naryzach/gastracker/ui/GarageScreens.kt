package com.naryzach.gastracker.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.selection.selectable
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
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.naryzach.gastracker.InputRules
import com.naryzach.gastracker.domain.FillUp
import com.naryzach.gastracker.domain.Stats
import com.naryzach.gastracker.domain.Powertrain
import com.naryzach.gastracker.domain.Units
import com.naryzach.gastracker.domain.Vehicle
import com.naryzach.gastracker.domain.VehicleColors
import com.naryzach.gastracker.domain.VehicleType
import com.naryzach.gastracker.ui.theme.Gas
import com.naryzach.gastracker.ui.theme.GasType

@Composable
fun GarageScreen(vm: MainViewModel, onOpenVehicle: (Long) -> Unit, onAddVehicle: () -> Unit, menu: @Composable () -> Unit) {
    val c = Gas.colors
    val vehicles by vm.vehicles.collectAsStateWithLifecycle()
    val fillUps by vm.fillUps.collectAsStateWithLifecycle()
    val fmt by vm.formatter.collectAsStateWithLifecycle()
    val prefs by vm.prefs.collectAsStateWithLifecycle()

    Column(Modifier.fillMaxSize()) {
        ScreenHeader(
            "Garage",
            subtitle = { Text(if (vehicles.size == 1) "1 vehicle" else "${vehicles.size} vehicles", style = GasType.bodyStrong, color = c.ink) },
            trailing = menu,
        )
        Column(Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(horizontal = ScreenPadding).padding(bottom = 110.dp), verticalArrangement = Arrangement.spacedBy(14.dp)) {
            vehicles.forEach { v ->
                val stats = remember(fillUps, v.id) { Stats.of(fillUps.filter { it.vehicleId == v.id }) }
                Row(
                    Modifier.fillMaxWidth().clip(RoundedCornerShape(14.dp)).background(c.card).clickable(role = Role.Button) { onOpenVehicle(v.id) }.padding(10.dp),
                    verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp),
                ) {
                    Box(Modifier.width(128.dp).clip(RoundedCornerShape(10.dp)).background(c.bg).padding(horizontal = 6.dp, vertical = 10.dp)) {
                        VehicleArt(v.type, v.color.asColor(), Modifier.fillMaxWidth(), electric = v.isElectric)
                    }
                    Column(Modifier.weight(1f)) {
                        Text(v.name, style = GasType.heading.copy(fontSize = 20.sp), color = c.ink, maxLines = 1)
                        Text("${v.typeLabel} · ${stats.fillUps} fill-up" + if (stats.fillUps == 1) "" else "s", style = GasType.small, color = c.sub)
                        Spacer(Modifier.height(10.dp))
                        Row(horizontalArrangement = Arrangement.spacedBy(18.dp)) {
                            Stat(fmt.efficiencyNumber(stats.averageMpg, v.powertrain), "avg ${fmt.efficiencyLabel(v.powertrain)}")
                            Stat(stats.costPerMile?.let { fmt.costPerDistance(it) } ?: "—", "per ${prefs.units.distance.short}")
                        }
                    }
                }
            }
            Row(
                Modifier.fillMaxWidth().height(58.dp).clip(RoundedCornerShape(14.dp)).border(1.5.dp, c.line, RoundedCornerShape(14.dp))
                    .clickable(role = Role.Button, onClick = onAddVehicle),
                verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.Center,
            ) {
                GasIcon(GasIcons.Plus, c.ink, size = 18.dp)
                Spacer(Modifier.width(8.dp))
                Text("Add a vehicle", style = GasType.bodyStrong, color = c.ink)
            }
        }
    }
}

@Composable
private fun Stat(value: String, label: String) {
    Column {
        Text(value, style = GasType.numSmall, color = Gas.colors.ink, maxLines = 1)
        Text(label, style = GasType.tiny, color = Gas.colors.sub, maxLines = 1)
    }
}

@Composable
fun VehicleDetailScreen(
    vm: MainViewModel, vehicleId: Long, onBack: () -> Unit, onEdit: (Long) -> Unit, onAddFillUp: (Long) -> Unit, onOpenEntry: (Long) -> Unit,
) {
    val c = Gas.colors
    val vehicles by vm.vehicles.collectAsStateWithLifecycle()
    val fillUps by vm.fillUps.collectAsStateWithLifecycle()
    val fmt by vm.formatter.collectAsStateWithLifecycle()
    val prefs by vm.prefs.collectAsStateWithLifecycle()
    val vehicle = vehicles.firstOrNull { it.id == vehicleId }
    if (vehicle == null) {
        Column(Modifier.fillMaxSize()) { ScreenHeader("Garage", leading = { SquareIconButton(GasIcons.Back, "Back", onBack) }) }
        return
    }
    val mine = remember(fillUps, vehicleId) { fillUps.filter { it.vehicleId == vehicleId } }
    val stats = remember(mine) { Stats.of(mine) }
    val year = remember(mine) { Stats.of(mine.filter { f -> java.time.LocalDate.now().minusMonths(12).toString() <= f.date }) }

    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(bottom = 32.dp)) {
        Row(Modifier.fillMaxWidth().padding(horizontal = ScreenPadding).padding(top = 18.dp), verticalAlignment = Alignment.CenterVertically) {
            SquareIconButton(GasIcons.Back, "Back", onBack)
            Spacer(Modifier.weight(1f))
            GhostButton("Edit", { onEdit(vehicle.id) })
        }
        Column(Modifier.padding(horizontal = ScreenPadding).padding(top = 14.dp), verticalArrangement = Arrangement.spacedBy(14.dp)) {
            Column(
                Modifier.fillMaxWidth().clip(RoundedCornerShape(14.dp)).background(c.card).padding(horizontal = 20.dp, vertical = 18.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
            ) {
                VehicleArt(vehicle.type, vehicle.color.asColor(), Modifier.width(250.dp), electric = vehicle.isElectric)
                Spacer(Modifier.height(8.dp))
                Text(vehicle.name, style = GasType.heading.copy(fontSize = 26.sp), color = c.ink)
                Text(listOfNotNull(vehicle.description.ifEmpty { null }, vehicle.typeLabel).joinToString(" · "), style = GasType.small, color = c.sub)
            }
            Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                StatTile("Avg ${fmt.efficiencyLabel(vehicle.powertrain)}", fmt.efficiencyNumber(stats.averageMpg, vehicle.powertrain), Modifier.weight(1f))
                StatTile("Per ${prefs.units.distance.short}", stats.costPerMile?.let { fmt.costPerDistance(it) } ?: "—", Modifier.weight(1f))
                StatTile("12 months", fmt.money(year.totalSpend), Modifier.weight(1f))
            }
            GasCard {
                Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Caps("Details", Modifier.weight(1f))
                        Text("Optional", style = GasType.small, color = c.sub)
                    }
                    val spec = if (vehicle.isElectric) listOf(
                        "Make" to vehicle.make,
                        "Model" to vehicle.model,
                        "Year" to vehicle.year?.toString(),
                        "Battery" to vehicle.tankGallons?.let { fmt.amountWithUnit(it, vehicle.powertrain) },
                        "Odometer" to vehicle.startOdometerMiles?.let { fmt.distanceWithUnit(it, 0) },
                    ) else listOf(
                        "Make" to vehicle.make,
                        "Model" to vehicle.model,
                        "Year" to vehicle.year?.toString(),
                        "Tank size" to vehicle.tankGallons?.let { fmt.volumeWithUnit(it) },
                        "Fuel" to vehicle.fuelType,
                        "Odometer" to vehicle.startOdometerMiles?.let { fmt.distanceWithUnit(it, 0) },
                    )
                    spec.chunked(2).forEach { pair ->
                        Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                            pair.forEach { (label, value) ->
                                Column(
                                    Modifier.weight(1f).clip(RoundedCornerShape(10.dp)).background(c.bg).clickable { onEdit(vehicle.id) }.padding(12.dp),
                                ) {
                                    Caps(label)
                                    Spacer(Modifier.height(3.dp))
                                    if (value != null) Text(value, style = GasType.bodyStrong.copy(fontSize = 16.sp), color = c.ink, maxLines = 1)
                                    else Text("Add", style = GasType.bodyStrong.copy(fontSize = 16.sp), color = c.accText)
                                }
                            }
                        }
                    }
                }
            }
            if (mine.isNotEmpty()) {
                Caps("Recent fill-ups")
                Column(Modifier.clip(RoundedCornerShape(14.dp)).background(c.card)) {
                    mine.sortedWith(compareByDescending<FillUp> { it.date }.thenByDescending { it.id }).take(5).forEachIndexed { i, f ->
                        if (i > 0) Hairline()
                        Row(Modifier.fillMaxWidth().clickable { onOpenEntry(f.id) }.padding(horizontal = 16.dp, vertical = 12.dp), verticalAlignment = Alignment.CenterVertically) {
                            Column(Modifier.weight(1f)) {
                                Text(com.naryzach.gastracker.domain.Analytics.parseDate(f.date)?.format(java.time.format.DateTimeFormatter.ofPattern("MMM d, yyyy", java.util.Locale.getDefault())) ?: f.date, style = GasType.bodyStrong, color = c.ink)
                                Text("${fmt.amountWithUnit(f.gallons, vehicle.powertrain)} @ ${fmt.unitPrice(f.pricePerGallon, vehicle.powertrain)}", style = GasType.small, color = c.sub)
                            }
                            Text(fmt.money(f.cost), style = GasType.numSmall, color = c.ink)
                        }
                    }
                }
            }
            PrimaryButton(if (vehicle.isElectric) "Log a charge for ${vehicle.name}" else "Add a fill-up for ${vehicle.name}", { onAddFillUp(vehicle.id) })
        }
    }
}

@Composable
private fun StatTile(label: String, value: String, modifier: Modifier = Modifier) {
    Column(modifier.clip(RoundedCornerShape(14.dp)).background(Gas.colors.card).padding(12.dp)) {
        Caps(label)
        Spacer(Modifier.height(4.dp))
        Text(value, style = GasType.numMid.copy(fontSize = 22.sp, lineHeight = 26.sp), color = Gas.colors.ink, maxLines = 1)
    }
}

private val FUEL_TYPES = listOf("Gasoline", "Diesel", "Hybrid")

/** Create a vehicle ([vehicleId] == 0) or edit one: type, name, color, and optional details. */
@Composable
fun VehicleEditScreen(vm: MainViewModel, vehicleId: Long, onClose: () -> Unit, onSaved: (Long) -> Unit, onDeleted: () -> Unit) {
    val c = Gas.colors
    val vehicles by vm.vehicles.collectAsStateWithLifecycle()
    val prefs by vm.prefs.collectAsStateWithLifecycle()
    val fillUps by vm.fillUps.collectAsStateWithLifecycle()
    val existing = vehicles.firstOrNull { it.id == vehicleId }
    val units = prefs.units

    var power by remember(existing?.id) { mutableStateOf(existing?.powertrain ?: Powertrain.GAS) }
    // What a number means depends on this, so it can't change once there are fill-ups recorded against the vehicle.
    val powerLocked = existing != null && fillUps.any { it.vehicleId == existing.id }
    var type by remember(existing?.id) { mutableStateOf(existing?.type ?: VehicleType.CAR) }
    var name by remember(existing?.id) { mutableStateOf(existing?.name.orEmpty()) }
    var color by remember(existing?.id) { mutableStateOf(existing?.color ?: VehicleColors.forIndex(vehicles.size)) }
    var make by remember(existing?.id) { mutableStateOf(existing?.make.orEmpty()) }
    var model by remember(existing?.id) { mutableStateOf(existing?.model.orEmpty()) }
    var year by remember(existing?.id) { mutableStateOf(existing?.year?.toString().orEmpty()) }
    var tank by remember(existing?.id) {
        mutableStateOf(
            existing?.tankGallons?.let { stored ->
                val shown = if (existing.isElectric) stored else Units.volumeOf(stored, units.volume)
                "%.1f".format(java.util.Locale.US, shown).trimEnd('0').trimEnd('.')
            }.orEmpty(),
        )
    }
    var fuel by remember(existing?.id) { mutableStateOf(existing?.fuelType) }
    var startOdo by remember(existing?.id) { mutableStateOf(existing?.startOdometerMiles?.let { Units.distanceOf(it, units.distance).toLong().toString() }.orEmpty()) }
    var more by remember(existing?.id) { mutableStateOf(existing?.let { it.make != null || it.model != null || it.year != null || it.tankGallons != null || it.fuelType != null || it.startOdometerMiles != null } ?: false) }
    var showErrors by remember { mutableStateOf(false) }
    var confirmDelete by remember { mutableStateOf(false) }

    val cleanName = InputRules.cleanVehicleName(name)
    val nameError = when {
        cleanName.isEmpty() -> "Give it a name"
        vehicles.any { it.id != vehicleId && it.name.equals(cleanName, ignoreCase = true) } -> "You already have one called that"
        else -> null
    }

    Column(Modifier.fillMaxSize()) {
        ScreenHeader(
            if (existing == null) "New vehicle" else "Edit vehicle",
            trailing = { SquareIconButton(GasIcons.Close, "Close", onClose) },
        )
        Column(Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(horizontal = ScreenPadding).padding(bottom = 24.dp), verticalArrangement = Arrangement.spacedBy(16.dp)) {
            Box(Modifier.fillMaxWidth().clip(RoundedCornerShape(14.dp)).background(c.soft).padding(vertical = 16.dp), contentAlignment = Alignment.Center) {
                VehicleArt(type, color.asColor(), Modifier.width(200.dp), electric = power == Powertrain.ELECTRIC)
            }
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Caps("Runs on")
                if (powerLocked) {
                    Text(power.label + " · can't be changed once a vehicle has fill-ups", style = GasType.body, color = c.sub)
                } else {
                    Segmented(
                        Powertrain.entries.map { it.label }, Powertrain.entries.indexOf(power),
                        { i -> val next = Powertrain.entries[i]; if (next != power) { power = next; tank = ""; if (next == Powertrain.ELECTRIC) fuel = null } },
                    )
                }
            }
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Caps("Type")
                VehicleType.entries.chunked(3).forEach { rowTypes ->
                    Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                        rowTypes.forEach { t ->
                            val on = t == type
                            Column(
                                Modifier.weight(1f).clip(RoundedCornerShape(10.dp)).background(if (on) c.soft else c.card)
                                    .border(1.5.dp, if (on) c.acc else Color.Transparent, RoundedCornerShape(10.dp))
                                    .selectable(selected = on, role = Role.RadioButton) { type = t }.padding(horizontal = 6.dp, vertical = 10.dp),
                                horizontalAlignment = Alignment.CenterHorizontally,
                            ) {
                                VehicleArt(t, if (on) color.asColor() else Color(0xFF8895A0), Modifier.width(70.dp))
                                Spacer(Modifier.height(2.dp))
                                Text(t.label, style = GasType.tiny, color = c.ink)
                            }
                        }
                    }
                }
            }
            GasTextField(name, { name = it }, "Name", placeholder = "e.g. Honda", error = if (showErrors) nameError else null)
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Caps("Color")
                Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    VehicleColors.choices.forEach { choice ->
                        val on = choice == color
                        Box(
                            Modifier.size(32.dp).clip(CircleShape).background(choice.asColor())
                                .border(if (on) 3.dp else 0.dp, if (on) c.ink else Color.Transparent, CircleShape)
                                .selectable(selected = on, role = Role.RadioButton) { color = choice }
                                .semantics { contentDescription = "Color" },
                        )
                    }
                }
            }
            Column {
                DisclosureRow("More details", if (power == Powertrain.ELECTRIC) "make, model, year, battery size" else "make, model, year, tank size", more, { more = !more }, sidePadding = 4.dp)
                if (more) {
                    Column(verticalArrangement = Arrangement.spacedBy(14.dp), modifier = Modifier.padding(top = 4.dp)) {
                        Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                            GasTextField(make, { make = it }, "Make", Modifier.weight(1f))
                            GasTextField(model, { model = it }, "Model", Modifier.weight(1f))
                        }
                        Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                            GasTextField(year, { v -> if (v.length <= 4 && v.all { it.isDigit() }) year = v }, "Year", Modifier.weight(1f), keyboardType = KeyboardType.Number)
                            GasTextField(
                                tank, { v -> if (v.all { it.isDigit() || it == '.' || it == ',' }) tank = v },
                                if (power == Powertrain.ELECTRIC) "Battery size (kWh)" else "Tank size (${units.volume.short})",
                                Modifier.weight(1f), keyboardType = KeyboardType.Decimal,
                            )
                        }
                        if (power == Powertrain.GAS) {
                            Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                                Caps("Fuel type")
                                ChipChoices(FUEL_TYPES, fuel, { fuel = it })
                            }
                        }
                        GasTextField(
                            startOdo, { v -> if (v.all { it.isDigit() || it == '.' || it == ',' }) startOdo = v }, "Starting odometer (${units.distance.short})",
                            keyboardType = KeyboardType.Decimal,
                        )
                    }
                }
            }
            if (existing != null) {
                GhostButton("Delete this vehicle", { confirmDelete = true }, danger = true)
            }
        }
        Column(Modifier.padding(horizontal = ScreenPadding).padding(bottom = 16.dp)) {
            PrimaryButton(if (existing == null) "Add to garage" else "Save changes", onClick = {
                if (nameError != null) { showErrors = true; return@PrimaryButton }
                val saved = Vehicle(
                    id = existing?.id ?: 0, name = cleanName, type = type, color = color,
                    make = make.trim().ifEmpty { null }, model = model.trim().ifEmpty { null },
                    year = year.toIntOrNull(), fuelType = if (power == Powertrain.GAS) fuel else null,
                    tankGallons = InputRules.parseNumber(tank)?.takeIf { it > 0 }?.let { if (power == Powertrain.ELECTRIC) it else Units.gallonsOf(it, units.volume) },
                    powertrain = power,
                    startOdometerMiles = InputRules.parseNumber(startOdo)?.takeIf { it > 0 }?.let { Units.milesOf(it, units.distance) },
                )
                vm.saveVehicle(saved, onDone = onSaved)
            })
        }
    }

    if (confirmDelete && existing != null) {
        ConfirmDialog(
            "Delete ${existing.name}?", "This also deletes all of its fill-ups. This can't be undone.", "Delete",
            onConfirm = { vm.deleteVehicle(existing.id, onDeleted) }, onDismiss = { confirmDelete = false },
        )
    }
}
