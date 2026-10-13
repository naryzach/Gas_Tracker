package com.naryzach.gastracker.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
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
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.naryzach.gastracker.domain.Analytics
import com.naryzach.gastracker.domain.Stats
import com.naryzach.gastracker.domain.Vehicle
import com.naryzach.gastracker.ui.theme.Gas
import com.naryzach.gastracker.ui.theme.GasType
import java.time.YearMonth

private class CompareRow(val vehicle: Vehicle, val stats: Stats, val year: Stats)

@Composable
fun CompareScreen(vm: MainViewModel, menu: @Composable () -> Unit) {
    val c = Gas.colors
    val vehicles by vm.vehicles.collectAsStateWithLifecycle()
    val fillUps by vm.fillUps.collectAsStateWithLifecycle()
    val fmt by vm.formatter.collectAsStateWithLifecycle()
    val prefs by vm.prefs.collectAsStateWithLifecycle()
    val units = prefs.units
    var metric by rememberSaveable { mutableIntStateOf(0) }
    var excluded by rememberSaveable { mutableStateOf(setOf<Long>()) }

    val yearMonths = remember { Analytics.lastMonths(12, YearMonth.now()) }
    val rows = remember(vehicles, fillUps, excluded) {
        vehicles.filter { it.id !in excluded }.map { v ->
            val mine = fillUps.filter { it.vehicleId == v.id }
            CompareRow(v, Stats.of(mine), Stats.of(Analytics.inRange(mine, yearMonths)))
        }
    }

    Column(Modifier.fillMaxSize()) {
        ScreenHeader("Compare", trailing = menu)
        if (vehicles.size < 2) {
            EmptyState("Add another vehicle", "Comparison needs at least two vehicles with fill-ups.", Modifier.padding(top = 24.dp))
            return@Column
        }
        Row(Modifier.horizontalScroll(rememberScrollState()).padding(horizontal = ScreenPadding), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            vehicles.forEach { v ->
                val on = v.id !in excluded
                Row(
                    Modifier.height(42.dp).clip(RoundedCornerShape(21.dp)).background(if (on) c.ink else c.card)
                        .toggleable(value = on, role = Role.Checkbox) { excluded = if (on) excluded + v.id else excluded - v.id }.padding(start = 8.dp, end = 14.dp),
                    verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    VehicleArt(v.type, v.color.asColor(), Modifier.width(38.dp), electric = v.isElectric)
                    Text(v.name, style = GasType.bodyStrong.copy(fontSize = 14.sp), color = if (on) c.bg else c.ink, maxLines = 1)
                }
            }
        }
        Column(Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(horizontal = ScreenPadding).padding(top = 14.dp, bottom = 110.dp), verticalArrangement = Arrangement.spacedBy(14.dp)) {
            Segmented(listOf("Cost per ${units.distance.short}", units.efficiency.label, "Per month"), metric, { metric = it })
            if (rows.size < 2) {
                Text("Turn on at least two vehicles to compare them.", style = GasType.body, color = c.sub)
                return@Column
            }

            // Value to rank by, how to show it, and whether a lower number wins.
            val lowerWins = if (metric == 1) !units.efficiency.higherIsBetter else true
            fun valueOf(r: CompareRow): Double? = when (metric) {
                0 -> r.stats.costPerMile?.let { com.naryzach.gastracker.domain.Units.costPerDistance(it, units.distance) }
                1 -> fmt.efficiencyEquivalentOf(r.stats.averageMpg, r.vehicle.powertrain)
                else -> r.year.totalSpend / 12.0
            }
            fun show(r: CompareRow): String = when (metric) {
                0 -> r.stats.costPerMile?.let { fmt.costPerDistance(it) } ?: "—"
                1 -> fmt.efficiencyValue(fmt.efficiencyEquivalentOf(r.stats.averageMpg, r.vehicle.powertrain))
                else -> fmt.money(r.year.totalSpend / 12.0)
            }
            val ranked = rows.filter { valueOf(it) != null }.sortedBy { if (lowerWins) valueOf(it) else -(valueOf(it) ?: 0.0) }
            val top = ranked.maxOfOrNull { valueOf(it) ?: 0.0 } ?: 1.0
            val winnerLabel = when (metric) { 0 -> "Cheapest"; 1 -> "Most efficient"; else -> "Spends least" }

            GasCard {
                Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Caps(listOf("Cost per ${units.distance.short}", "Average ${units.efficiency.label}", "Spend per month, 12 months")[metric], Modifier.weight(1f))
                        ranked.firstOrNull()?.let { Pill("$winnerLabel: ${it.vehicle.name}") }
                    }
                    ranked.forEach { r ->
                        val frac = ((valueOf(r) ?: 0.0) / top).toFloat().coerceIn(0.04f, 1f)
                        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                            VehicleArt(r.vehicle.type, r.vehicle.color.asColor(), Modifier.width(60.dp), electric = r.vehicle.isElectric)
                            Box(Modifier.weight(1f).height(28.dp).clip(RoundedCornerShape(14.dp)).background(c.bg)) {
                                Box(Modifier.fillMaxHeight().fillMaxWidth(frac).clip(RoundedCornerShape(14.dp)).background(r.vehicle.color.asColor()))
                            }
                            Text(show(r), Modifier.width(66.dp), style = GasType.numSmall, color = c.ink, textAlign = TextAlign.End, maxLines = 1)
                        }
                    }
                }
            }

            GasCard(padding = androidx.compose.foundation.layout.PaddingValues(horizontal = 14.dp, vertical = 6.dp)) {
                Column {
                    Row(Modifier.fillMaxWidth().padding(vertical = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                        Box(Modifier.weight(1.25f))
                        rows.forEach { r -> Box(Modifier.weight(1f), contentAlignment = Alignment.Center) { VehicleArt(r.vehicle.type, r.vehicle.color.asColor(), Modifier.width(38.dp), electric = r.vehicle.isElectric) } }
                    }
                    CompareTableRow("Avg ${units.efficiency.label}", rows.map { fmt.efficiencyValue(fmt.efficiencyEquivalentOf(it.stats.averageMpg, it.vehicle.powertrain)) })
                    CompareTableRow("Avg fill-up", rows.map { r -> if (r.stats.fillUps > 0) fmt.money(r.stats.totalSpend / r.stats.fillUps) else "—" })
                    CompareTableRow("Fill-ups", rows.map { it.stats.fillUps.toString() })
                    CompareTableRow("Spent, 12 mo", rows.map { fmt.money(it.year.totalSpend) }, last = true)
                }
            }
            if (rows.any { it.vehicle.isElectric }) {
                Text(
                    "Electric vehicles are compared as miles per gallon equivalent: 33.7 kWh counts as one gallon of gasoline.",
                    style = GasType.small, color = c.sub,
                )
            }
        }
    }
}

@Composable
private fun CompareTableRow(label: String, values: List<String>, last: Boolean = false) {
    val c = Gas.colors
    Column {
        Hairline()
        Row(Modifier.fillMaxWidth().padding(vertical = 11.dp), verticalAlignment = Alignment.CenterVertically) {
            Text(label, Modifier.weight(1.25f), style = GasType.tiny.copy(fontSize = 12.sp), color = c.sub)
            values.forEach { Text(it, Modifier.weight(1f), style = GasType.bodyStrong.copy(fontSize = 13.5.sp), color = c.ink, textAlign = TextAlign.Center, maxLines = 1) }
        }
    }
}
