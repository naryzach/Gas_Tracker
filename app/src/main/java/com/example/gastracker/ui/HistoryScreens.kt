package com.example.gastracker.ui

import androidx.compose.foundation.background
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
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.example.gastracker.domain.Analytics
import com.example.gastracker.domain.Efficiency
import com.example.gastracker.domain.FillUp
import com.example.gastracker.domain.Outliers
import com.example.gastracker.ui.theme.Gas
import com.example.gastracker.ui.theme.GasType
import java.time.YearMonth
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import java.time.format.TextStyle
import java.util.Locale

@Composable
fun HistoryScreen(vm: MainViewModel, onOpenEntry: (Long) -> Unit, menu: @Composable () -> Unit) {
    val c = Gas.colors
    val vehicles by vm.vehicles.collectAsStateWithLifecycle()
    val fillUps by vm.fillUps.collectAsStateWithLifecycle()
    val fmt by vm.formatter.collectAsStateWithLifecycle()
    var tab by rememberSaveable { mutableIntStateOf(0) }
    val vehicle = vehicles.getOrNull(tab - 1)
    val locale = LocalConfiguration.current.locales[0]

    val mpg = remember(fillUps) { Efficiency.mpgByFillUp(fillUps) }
    val hints = remember(fillUps) { Outliers.checkAll(fillUps) }
    val list = remember(fillUps, vehicle) {
        (if (vehicle == null) fillUps else fillUps.filter { it.vehicleId == vehicle.id })
            .sortedWith(compareByDescending<FillUp> { it.date }.thenByDescending { it.id })
    }
    val groups = remember(list) { list.groupBy { it.date.take(7) } }

    Column(Modifier.fillMaxSize()) {
        ScreenHeader(
            "History",
            subtitle = { Text(if (fillUps.size == 1) "1 fill-up" else "${fillUps.size} fill-ups", style = GasType.bodyStrong, color = c.ink) },
            trailing = menu,
        )
        if (fillUps.isEmpty()) {
            EmptyState("Nothing here yet", "Your fill-ups will be listed here, newest first.", Modifier.padding(top = 32.dp))
            return@Column
        }
        TextTabs(listOf("All") + vehicles.map { it.name }, tab, { tab = it })
        LazyColumn(Modifier.weight(1f), contentPadding = androidx.compose.foundation.layout.PaddingValues(bottom = 110.dp)) {
            groups.forEach { (ym, entries) ->
                item(key = "h$ym") {
                    val month = runCatching { YearMonth.parse(ym) }.getOrNull()
                    Row(Modifier.fillMaxWidth().padding(horizontal = ScreenPadding).padding(top = 18.dp, bottom = 6.dp), verticalAlignment = Alignment.Bottom) {
                        Text(
                            month?.let { it.month.getDisplayName(TextStyle.FULL, locale) + " " + it.year } ?: ym,
                            Modifier.weight(1f), style = GasType.itemTitle, color = c.ink,
                        )
                        Text(fmt.money(entries.sumOf { it.cost }) + " · " + entries.size + (if (entries.size == 1) " fill-up" else " fill-ups"), style = GasType.small, color = c.sub)
                    }
                }
                items(entries, key = { it.id }) { f ->
                    val v = vehicles.firstOrNull { it.id == f.vehicleId }
                    Hairline()
                    Row(
                        Modifier.fillMaxWidth().clickable(role = Role.Button) { onOpenEntry(f.id) }.padding(horizontal = ScreenPadding, vertical = 11.dp),
                        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp),
                    ) {
                        if (v != null) VehicleArt(v.type, v.color.asColor(), Modifier.width(48.dp))
                        Column(Modifier.weight(1f)) {
                            Text(v?.name ?: "Unknown", style = GasType.itemTitle, color = c.ink, maxLines = 1)
                            Text(shortDate(f.date, locale) + " · " + fmt.volumeWithUnit(f.gallons) + " @ " + fmt.price(f.pricePerGallon), style = GasType.small, color = c.sub, maxLines = 1)
                        }
                        Column(horizontalAlignment = Alignment.End, verticalArrangement = Arrangement.spacedBy(3.dp)) {
                            Text(fmt.money(f.cost), style = GasType.numSmall, color = c.ink)
                            val value = mpg[f.id]
                            when {
                                hints.containsKey(f.id) -> Pill((value?.let { fmt.efficiencyWithUnit(it, 1.0) } ?: "") + " · check", warn = true)
                                value != null -> Pill(fmt.efficiencyWithUnit(value, 1.0), neutral = true)
                                !f.fullTank -> Pill("Partial fill", neutral = true)
                            }
                        }
                    }
                }
            }
        }
    }
}

private fun shortDate(date: String, locale: Locale): String =
    Analytics.parseDate(date)?.format(DateTimeFormatter.ofPattern("MMM d", locale)) ?: date

@Composable
fun EntryDetailScreen(vm: MainViewModel, entryId: Long, onBack: () -> Unit, onEdit: (Long) -> Unit) {
    val c = Gas.colors
    val vehicles by vm.vehicles.collectAsStateWithLifecycle()
    val fillUps by vm.fillUps.collectAsStateWithLifecycle()
    val fmt by vm.formatter.collectAsStateWithLifecycle()
    val prefs by vm.prefs.collectAsStateWithLifecycle()
    val units = prefs.units
    val f = fillUps.firstOrNull { it.id == entryId }
    var confirmDelete by remember { mutableStateOf(false) }
    var dismissedHint by remember { mutableStateOf(false) }

    if (f == null) {
        LaunchedEffect(Unit) { onBack() }
        return
    }
    val vehicle = vehicles.firstOrNull { it.id == f.vehicleId }
    val mpgMap = remember(fillUps) { Efficiency.mpgByFillUp(fillUps) }
    val mpg = mpgMap[f.id]
    val hint = remember(fillUps, f) { Outliers.check(f, fillUps, mpgById = mpgMap) }
    val suggested = hint?.suggestedVehicleId?.let { id -> vehicles.firstOrNull { it.id == id } }
    val hasExtras = f.odometerMiles != null || f.station != null || f.grade != null || f.notes != null || !f.fullTank || f.skippedPrevious
    var extrasOpen by remember { mutableStateOf(hasExtras) }
    val longDate = Analytics.parseDate(f.date)?.format(DateTimeFormatter.ofLocalizedDate(FormatStyle.FULL)) ?: f.date

    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(bottom = 32.dp)) {
        Row(Modifier.fillMaxWidth().padding(horizontal = ScreenPadding).padding(top = 18.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            SquareIconButton(GasIcons.Back, "Back", onBack)
            Spacer(Modifier.weight(1f))
            SquareIconButton(GasIcons.Pencil, "Edit", { onEdit(f.id) })
            SquareIconButton(GasIcons.Trash, "Delete", { confirmDelete = true })
        }
        Column(Modifier.padding(horizontal = ScreenPadding).padding(top = 16.dp), verticalArrangement = Arrangement.spacedBy(14.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                if (vehicle != null) VehicleArt(vehicle.type, vehicle.color.asColor(), Modifier.width(88.dp))
                Column {
                    Text(vehicle?.name ?: "Unknown vehicle", style = GasType.heading.copy(fontSize = 26.sp), color = c.ink)
                    Text(longDate, style = GasType.small, color = c.sub)
                }
            }

            if (hint != null && !dismissedHint) {
                Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(14.dp)).background(c.warnBg).padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        GasIcon(GasIcons.Warning, c.warn, size = 18.dp)
                        Text("This looks different from usual", style = GasType.bodyStrong, color = c.warn)
                    }
                    Text(
                        (mpg?.let { fmt.efficiencyWithUnit(it, 1.0) } ?: "This fill-up") + " on " + fmt.volumeWithUnit(f.gallons) +
                            " is far from ${vehicle?.name ?: "this vehicle"}'s usual " + fmt.efficiencyWithUnit(hint.typicalMpg, 1.0) + " on " + fmt.volumeWithUnit(hint.typicalGallons) + "." +
                            (suggested?.let { " It matches your ${it.name} better." } ?: ""),
                        style = GasType.body, color = c.ink,
                    )
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        if (suggested != null) {
                            Box2("Move to ${suggested.name}", filled = true) {
                                vm.updateFillUp(f.copy(vehicleId = suggested.id)); vm.showMessage("Moved to ${suggested.name}")
                            }
                        }
                        Box2("Keep as ${vehicle?.name ?: "is"}", filled = false) { dismissedHint = true }
                    }
                }
            }

            Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(14.dp)).background(c.card).padding(horizontal = 16.dp)) {
                KeyValue("Total", fmt.money(f.cost))
                KeyValue(units.volume.long.replaceFirstChar { it.uppercase() }, fmt.volumeWithUnit(f.gallons))
                KeyValue("Price per ${units.volume.short}", fmt.price(f.pricePerGallon))
                KeyValue("Trip distance", if (f.tripMiles > 0) fmt.distanceWithUnit(f.tripMiles) else "—")
                KeyValue(
                    "Mileage",
                    mpg?.let { fmt.efficiencyWithUnit(it, 1.0) } ?: if (!f.fullTank) "Partial fill" else "—",
                    last = true,
                )
            }

            DisclosureRow("More details", "odometer, station, notes", extrasOpen, { extrasOpen = !extrasOpen }, sidePadding = 4.dp)
            if (extrasOpen) {
                Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(14.dp)).background(c.card).padding(horizontal = 16.dp)) {
                    KeyValue("Odometer", f.odometerMiles?.let { fmt.distanceWithUnit(it, 0) } ?: "Not recorded")
                    KeyValue("Full tank", if (f.fullTank) "Yes" else "No")
                    if (f.skippedPrevious) KeyValue("Previous fill-up", "Missed")
                    KeyValue("Station", f.station ?: "Not recorded")
                    KeyValue("Fuel grade", f.grade ?: "Not recorded")
                    KeyValue("Notes", f.notes ?: "None", last = true)
                }
            }
        }
    }

    if (confirmDelete) {
        ConfirmDialog("Delete this fill-up?", "$longDate for ${fmt.money(f.cost)} will be removed.", "Delete", onConfirm = { vm.deleteFillUp(f.id, onBack) }, onDismiss = { confirmDelete = false })
    }
}

@Composable
private fun Box2(text: String, filled: Boolean, onClick: () -> Unit) {
    val c = Gas.colors
    androidx.compose.foundation.layout.Box(
        Modifier.height(38.dp).clip(RoundedCornerShape(10.dp)).background(if (filled) c.ink else androidx.compose.ui.graphics.Color.Transparent)
            .clickable(role = Role.Button, onClick = onClick).padding(horizontal = 14.dp),
        contentAlignment = Alignment.Center,
    ) { Text(text, style = GasType.bodyStrong.copy(fontSize = 13.sp), color = if (filled) c.bg else c.ink) }
}

@Composable
private fun KeyValue(label: String, value: String, last: Boolean = false) {
    val c = Gas.colors
    Column {
        Row(Modifier.fillMaxWidth().padding(vertical = 13.dp), verticalAlignment = Alignment.Top) {
            Text(label, Modifier.weight(1f), style = GasType.body, color = c.sub)
            Text(value, Modifier.weight(1.4f), style = GasType.bodyStrong, color = c.ink, textAlign = androidx.compose.ui.text.style.TextAlign.End)
        }
        if (!last) Hairline()
    }
}
