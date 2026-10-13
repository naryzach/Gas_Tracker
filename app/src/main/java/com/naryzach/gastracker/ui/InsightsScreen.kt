package com.naryzach.gastracker.ui

import androidx.compose.foundation.background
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
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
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
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.naryzach.gastracker.domain.Analytics
import com.naryzach.gastracker.domain.Efficiency
import com.naryzach.gastracker.domain.InsightRange
import com.naryzach.gastracker.domain.Powertrain
import com.naryzach.gastracker.domain.Stats
import com.naryzach.gastracker.ui.theme.Gas
import com.naryzach.gastracker.ui.theme.GasType
import java.time.LocalDate
import java.time.YearMonth
import java.time.format.DateTimeFormatter
import java.time.format.TextStyle
import java.util.Locale
import kotlin.math.abs
import kotlin.math.roundToInt

private const val MINUS = "−"

@Composable
fun InsightsScreen(vm: MainViewModel, menu: @Composable () -> Unit) {
    val c = Gas.colors
    val vehicles by vm.vehicles.collectAsStateWithLifecycle()
    val fillUps by vm.fillUps.collectAsStateWithLifecycle()
    val fmt by vm.formatter.collectAsStateWithLifecycle()
    val prefs by vm.prefs.collectAsStateWithLifecycle()
    val units = prefs.units
    var rangeIndex by rememberSaveable { mutableIntStateOf(2) }
    var tab by rememberSaveable { mutableIntStateOf(0) }
    val range = InsightRange.entries[rangeIndex]
    val vehicle = vehicles.getOrNull(tab - 1)
    val locale = LocalConfiguration.current.locales[0]

    val end = remember { YearMonth.now() }
    val months = remember(range, fillUps) {
        if (range.months != null) Analytics.lastMonths(range.months, end) else Analytics.monthsCovering(fillUps, end, 36)
    }
    val scope = remember(fillUps, vehicle) { if (vehicle == null) fillUps else fillUps.filter { it.vehicleId == vehicle.id } }
    val inRange = remember(scope, months) { Analytics.inRange(scope, months) }
    val stats = remember(inRange) { Stats.of(inRange) }
    val electricIds = remember(vehicles) { vehicles.filter { it.isElectric }.map { it.id }.toSet() }
    // Gas and electricity are measured in different things, so anything that averages an amount or a price is done per kind.
    val kinds = remember(inRange, electricIds) {
        Powertrain.entries.filter { p -> inRange.any { (it.vehicleId in electricIds) == (p == Powertrain.ELECTRIC) } }
    }
    val power = vehicle?.powertrain ?: Powertrain.GAS
    val change = remember(scope, range, stats) {
        range.months?.let { n ->
            val prev = Analytics.inRange(scope, Analytics.lastMonths(n, end.minusMonths(n.toLong())))
            Analytics.percentChange(stats.totalSpend, prev.sumOf { it.cost })
        }
    }

    Column(Modifier.fillMaxSize()) {
        ScreenHeader(
            "Insights",
            subtitle = {
                if (fillUps.isNotEmpty()) {
                    val a = months.first(); val b = months.last()
                    fun label(m: YearMonth) = m.month.getDisplayName(TextStyle.SHORT, locale) + " " + m.year
                    Text(if (a == b) label(a) else label(a) + " to " + label(b), style = GasType.bodyStrong, color = c.ink)
                }
            },
            trailing = {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    RangeMenu(range) { rangeIndex = it }
                    menu()
                }
            },
        )
        if (fillUps.isEmpty()) {
            EmptyState("No fill-ups yet", "Add your first one and your charts appear here.", Modifier.padding(top = 32.dp))
            return@Column
        }
        TextTabs(listOf("All") + vehicles.map { it.name }, tab, { tab = it })

        Column(Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(horizontal = ScreenPadding).padding(top = 14.dp, bottom = 110.dp), verticalArrangement = Arrangement.spacedBy(20.dp)) {
            // ---- hero ----
            val statLine = if (vehicle == null) listOf(
                stats.fillUps.toString() to "fill-ups",
                (stats.costPerMile?.let { fmt.costPerDistance(it) } ?: "—") to "per ${units.distance.short}",
                when (kinds.singleOrNull()) {
                    Powertrain.GAS -> (stats.averagePricePerGallon?.let { fmt.unitPrice(it, Powertrain.GAS) } ?: "—") to "avg per ${units.volume.short}"
                    Powertrain.ELECTRIC -> (stats.averagePricePerGallon?.let { fmt.unitPrice(it, Powertrain.ELECTRIC) } ?: "—") to "avg per kWh"
                    // With both kinds there is no single price to quote, so show the distance covered instead.
                    else -> fmt.distance(stats.totalMiles, 0) to "${units.distance.short} driven"
                },
            ) else listOf(
                stats.fillUps.toString() to "fill-ups",
                fmt.efficiencyNumber(stats.averageMpg, power) to "avg ${fmt.efficiencyLabel(power)}",
                (stats.costPerMile?.let { fmt.costPerDistance(it) } ?: "—") to "per ${units.distance.short}",
            )
            HeroBlock(
                label = "Spent · " + range.label.lowercase(locale),
                value = fmt.money(stats.totalSpend),
                badge = change?.let { ch ->
                    val sign = if (ch < 0) MINUS else if (ch > 0) "+" else ""
                    sign + "%.1f".format(Locale.US, abs(ch)) + "% vs prior"
                },
                stats = statLine,
            )
            if (inRange.isEmpty()) {
                Text("No fill-ups in this period. Try a longer range.", style = GasType.body, color = c.sub)
                return@Column
            }

            // ---- price per gallon or per kWh, one chart for each kind of vehicle in view ----
            kinds.forEach { kind ->
                val ofKind = remember(inRange, electricIds, kind) { inRange.filter { (it.vehicleId in electricIds) == (kind == Powertrain.ELECTRIC) } }
                val monthlyPrice = remember(ofKind, months) { Analytics.monthlyAveragePrice(ofKind, months) }
                val priceValues = monthlyPrice.map { p -> p?.let { fmt.unitPriceValue(it, kind) } }
                val known = priceValues.withIndex().filter { it.value != null }
                val decimals = if (kind == Powertrain.ELECTRIC) 3 else 2
                val perUnit = fmt.energyUnit(kind)
                Section(
                    "Price per $perUnit",
                    badge = if (known.size >= 2) {
                        val first = known.first(); val last = known.last()
                        val ch = Analytics.percentChange(last.value!!, first.value!!)
                        if (ch != null && abs(ch) >= 1) {
                            (if (ch > 0) "▲ " else "▼ ") + abs(ch).roundToInt() + "% since " + months[first.index].month.getDisplayName(TextStyle.SHORT, locale)
                        } else null
                    } else null,
                    badgeWarn = (known.lastOrNull()?.value ?: 0.0) > (known.firstOrNull()?.value ?: 0.0),
                ) {
                    if (known.size >= 2) {
                        LineChart(
                            points = priceValues.mapIndexed { i, v -> LinePoint((i + 0.5f) / months.size, v) },
                            yLabel = { fmt.axisAmount(it, decimals) },
                            lastLabel = fmt.axisAmount(known.last().value!!, decimals),
                            tips = priceValues.mapIndexed { i, v ->
                                v?.let { ChartTip(months[i].month.getDisplayName(TextStyle.FULL, locale) + " " + months[i].year, fmt.axisAmount(it, if (kind == Powertrain.ELECTRIC) 3 else 2) + " per $perUnit") }
                            },
                        )
                        MonthLabels(months)
                    } else {
                        Text("Fill up in two different months to see how prices move.", style = GasType.body, color = c.sub)
                    }
                }
            }

            // ---- spend by month ----
            val spend = remember(inRange, months) { Analytics.monthlySpend(inRange, months) }
            val seriesVehicles = remember(spend, vehicles, vehicle) { (if (vehicle != null) listOf(vehicle) else vehicles).filter { spend.containsKey(it.id) } }
            val barSeries = remember(seriesVehicles, spend) { seriesVehicles.map { v -> BarSeries(v.color.asColor(), spend.getValue(v.id)) } }
            val barTips = remember(barSeries, seriesVehicles, months, fmt, locale) {
                months.indices.map { i ->
                    val total = barSeries.sumOf { it.values.getOrElse(i) { 0.0 } }
                    if (total <= 0) null else ChartTip(
                        months[i].month.getDisplayName(TextStyle.FULL, locale) + " " + months[i].year,
                        fmt.money(total),
                        lines = if (seriesVehicles.size > 1) seriesVehicles.mapIndexedNotNull { k, v ->
                            val share = barSeries[k].values.getOrElse(i) { 0.0 }
                            if (share > 0) TipLine(barSeries[k].color, v.name + "  " + fmt.money(share)) else null
                        } else emptyList(),
                    )
                }
            }
            Section("Spend by month", legend = if (vehicle == null) vehicles.filter { spend.containsKey(it.id) } else emptyList()) {
                StackedBarChart(barSeries, months.size, yLabel = { fmt.axisAmount(it) }, tips = barTips)
                MonthLabels(months)
            }

            // ---- efficiency over time (one vehicle) ----
            if (vehicle != null) {
                val intervals = remember(inRange) { Efficiency.intervals(inRange) }
                if (intervals.size >= 2) {
                    val startDay = months.first().atDay(1).toEpochDay()
                    val endDay = months.last().atEndOfMonth().toEpochDay()
                    val span = (endDay - startDay).coerceAtLeast(1)
                    val dated = intervals.mapNotNull { iv -> Analytics.parseDate(iv.date)?.let { d -> d to iv } }
                    val points = dated.map { (d, iv) -> LinePoint(((d.toEpochDay() - startDay).toFloat() / span), fmt.efficiencyOf(iv.mpg, power)) }
                    val dateFormat = DateTimeFormatter.ofPattern("MMM d, yyyy", locale)
                    Section("Efficiency · ${fmt.efficiencyLabel(power)}") {
                        LineChart(
                            points = points, yLabel = { fmt.efficiencyValue(it) },
                            referenceLine = fmt.efficiencyOf(stats.averageMpg, power),
                            lastLabel = points.lastOrNull()?.y?.let { fmt.efficiencyValue(it) },
                            tips = dated.map { (d, iv) -> ChartTip(d.format(dateFormat), fmt.efficiencyFull(iv.mpg, power)) },
                        )
                        MonthLabels(months)
                    }
                }
            }
        }
    }
}

@Composable
private fun RangeMenu(range: InsightRange, onSelect: (Int) -> Unit) {
    val c = Gas.colors
    var open by remember { mutableStateOf(false) }
    Box {
        Row(
            Modifier.height(42.dp).clip(RoundedCornerShape(12.dp)).background(c.card).clickable(role = Role.Button) { open = true }.padding(horizontal = 12.dp),
            verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp),
        ) {
            Text(range.label, style = GasType.bodyStrong.copy(fontSize = 13.sp), color = c.ink, maxLines = 1)
            GasIcon(GasIcons.ChevronDown, c.ink, size = 14.dp)
        }
        DropdownMenu(open, { open = false }, containerColor = c.card, shape = RoundedCornerShape(14.dp), tonalElevation = 0.dp) {
            InsightRange.entries.forEachIndexed { i, r ->
                DropdownMenuItem(
                    text = { Text(r.label, style = GasType.bodyStrong, color = if (r == range) c.accText else c.ink) },
                    onClick = { open = false; onSelect(i) },
                )
            }
        }
    }
}

@Composable
fun HeroBlock(label: String, value: String, badge: String?, stats: List<Pair<String, String>>, modifier: Modifier = Modifier) {
    val c = Gas.colors
    Column(modifier.fillMaxWidth().clip(RoundedCornerShape(14.dp)).background(c.blk).padding(18.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Caps(label, Modifier.weight(1f), color = c.blkSub)
            if (badge != null) {
                Box(Modifier.clip(RoundedCornerShape(11.dp)).background(c.acc).padding(horizontal = 9.dp, vertical = 3.dp)) {
                    Text(badge, style = GasType.tiny.copy(fontSize = 12.sp), color = c.accInk, maxLines = 1)
                }
            }
        }
        Spacer(Modifier.height(8.dp))
        Text(value, style = GasType.numHero, color = c.blkInk, maxLines = 1)
        Spacer(Modifier.height(14.dp))
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            stats.forEach { (v, l) ->
                Column(Modifier.weight(1f)) {
                    Text(v, style = GasType.numSmall.copy(fontSize = 16.sp), color = c.blkInk, maxLines = 1)
                    Text(l, style = GasType.tiny, color = c.blkSub, maxLines = 1)
                }
            }
        }
    }
}

@Composable
private fun Section(
    title: String,
    modifier: Modifier = Modifier,
    badge: String? = null,
    badgeWarn: Boolean = false,
    legend: List<com.naryzach.gastracker.domain.Vehicle> = emptyList(),
    content: @Composable () -> Unit,
) {
    Column(modifier.fillMaxWidth()) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Caps(title, Modifier.weight(1f, fill = legend.isEmpty() && badge == null))
            if (badge != null) Pill(badge, warn = badgeWarn)
            if (legend.isNotEmpty()) {
                Row(horizontalArrangement = Arrangement.spacedBy(12.dp), verticalAlignment = Alignment.CenterVertically) {
                    legend.forEach { v ->
                        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(5.dp)) {
                            Box(Modifier.size(9.dp).clip(CircleShape).background(v.color.asColor()))
                            Text(v.name, style = GasType.tiny, color = Gas.colors.sub, maxLines = 1)
                        }
                    }
                }
            }
        }
        Spacer(Modifier.height(8.dp))
        content()
    }
}
