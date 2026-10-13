package com.naryzach.gastracker.ui

import android.os.Build
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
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
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.naryzach.gastracker.data.backup.BackupHealth
import com.naryzach.gastracker.domain.CurrencySetting
import com.naryzach.gastracker.domain.DistanceUnit
import com.naryzach.gastracker.domain.EfficiencyUnit
import com.naryzach.gastracker.domain.ElectricEfficiencyUnit
import com.naryzach.gastracker.domain.PaletteId
import com.naryzach.gastracker.domain.ThemeMode
import com.naryzach.gastracker.domain.UnitPreset
import com.naryzach.gastracker.domain.UnitSettings
import com.naryzach.gastracker.domain.VolumeUnit
import com.naryzach.gastracker.ui.theme.Gas
import com.naryzach.gastracker.ui.theme.GasType
import com.naryzach.gastracker.ui.theme.Palettes
import java.time.LocalDate

@Composable
internal fun SettingsHeader(title: String, onBack: () -> Unit) {
    ScreenHeader(title, leading = { SquareIconButton(GasIcons.Back, "Back", onBack); Spacer(Modifier.height(14.dp)) })
}

@Composable
internal fun SectionLabel(text: String) {
    Caps(text, Modifier.padding(start = ScreenPadding + 4.dp, end = ScreenPadding, top = 22.dp, bottom = 8.dp))
}

@Composable
internal fun SettingsRow(icon: IconDef?, title: String, value: String?, onClick: () -> Unit, danger: Boolean = false, valueWarn: Boolean = false) {
    val c = Gas.colors
    Row(
        Modifier.fillMaxWidth().clickable(role = Role.Button, onClick = onClick).padding(horizontal = ScreenPadding + 4.dp, vertical = 14.dp),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        if (icon != null) GasIcon(icon, if (danger) c.warn else c.ink, size = 20.dp)
        Text(title, Modifier.weight(1f), style = GasType.bodyStrong.copy(fontWeight = FontWeight.SemiBold), color = if (danger) c.warn else c.ink)
        if (value != null) Text(value, style = GasType.body, color = if (valueWarn) c.warn else c.sub, maxLines = 1)
        if (!danger) GasIcon(GasIcons.ChevronRight, c.sub, size = 18.dp)
    }
    Hairline(Modifier.padding(start = ScreenPadding + 4.dp))
}

@Composable
fun SettingsScreen(
    vm: MainViewModel, backup: BackupViewModel, onBack: () -> Unit, onUnits: () -> Unit, onAppearance: () -> Unit, onBackup: () -> Unit,
    onChoices: () -> Unit,
) {
    val prefs by vm.prefs.collectAsStateWithLifecycle()
    val backupConfig by backup.config.collectAsStateWithLifecycle()
    val backupStatus by backup.status.collectAsStateWithLifecycle()
    val backupHealth = BackupHealth.of(backupConfig, backupStatus, System.currentTimeMillis())
    val fillUps by vm.fillUps.collectAsStateWithLifecycle()
    var currencyDialog by remember { mutableStateOf(false) }
    var deleteAll by remember { mutableStateOf(false) }
    val importLauncher = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri -> uri?.let(vm::importFrom) }
    val exportLauncher = rememberLauncherForActivityResult(ActivityResultContracts.CreateDocument("text/csv")) { uri -> uri?.let(vm::exportTo) }

    Column(Modifier.fillMaxSize()) {
        SettingsHeader("Settings", onBack)
        Column(Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(bottom = 32.dp)) {
            SectionLabel("Units and currency")
            Hairline(Modifier.padding(start = ScreenPadding + 4.dp))
            SettingsRow(GasIcons.Ruler, "Units", UnitPreset.matching(prefs.units)?.label ?: "Custom", onUnits)
            SettingsRow(GasIcons.Coin, "Currency", prefs.currency.code + " · " + prefs.currency.symbol(), { currencyDialog = true })

            SectionLabel("Appearance")
            Hairline(Modifier.padding(start = ScreenPadding + 4.dp))
            SettingsRow(GasIcons.Theme, "Theme and colors", prefs.themeMode.label + " · " + Palettes.of(prefs.palette).id.label, onAppearance)

            SectionLabel("Adding fill-ups")
            ToggleRow("Open \"More details\" by default", "For people who log the station and notes every time", prefs.openDetailsByDefault, vm::setOpenDetailsByDefault)
            ToggleRow("Enter odometer instead of trip", "The default way to enter distance", prefs.odometerByDefault, vm::setOdometerByDefault)
            Hairline(Modifier.padding(start = ScreenPadding + 4.dp, top = 6.dp))
            SettingsRow(GasIcons.Pencil, "Grades, octane and charging", "Edit choices", onChoices)

            SectionLabel("Your data")
            Hairline(Modifier.padding(start = ScreenPadding + 4.dp))
            SettingsRow(
                GasIcons.Cloud, "Backup",
                when (backupHealth) {
                    BackupHealth.NOT_SET_UP -> "Not set up"
                    BackupHealth.WAITING -> "No backup yet"
                    BackupHealth.OK -> backupStatus.lastSuccessAt?.let { BackupText.whenText(it) } ?: "On"
                    BackupHealth.PROBLEM -> "Needs attention"
                    BackupHealth.OVERDUE -> "Overdue"
                },
                onBackup, valueWarn = backupHealth == BackupHealth.PROBLEM || backupHealth == BackupHealth.OVERDUE,
            )
            SettingsRow(GasIcons.Download, "Import from CSV", null, { importLauncher.launch(arrayOf("text/*", "application/csv", "application/vnd.ms-excel")) })
            SettingsRow(GasIcons.Upload, "Export to CSV", "${fillUps.size} fill-ups", { exportLauncher.launch("gas_tracker_${LocalDate.now()}.csv") })
            SettingsRow(GasIcons.Trash, "Delete all fill-ups", null, { deleteAll = true }, danger = true)
        }
    }

    if (currencyDialog) {
        CurrencyDialog(prefs.currency.code, { vm.setCurrency(it) }, { currencyDialog = false })
    }
    if (deleteAll) {
        ConfirmDialog("Delete all fill-ups?", "Your vehicles stay, but every fill-up is removed. Export a CSV first if you want a copy.", "Delete all",
            onConfirm = vm::deleteAllFillUps, onDismiss = { deleteAll = false })
    }
}

@Composable
private fun CurrencyDialog(selected: String, onPick: (String) -> Unit, onDismiss: () -> Unit) {
    val c = Gas.colors
    androidx.compose.material3.AlertDialog(
        onDismissRequest = onDismiss,
        containerColor = c.card,
        title = { Text("Currency", style = GasType.heading, color = c.ink) },
        text = {
            Column(Modifier.verticalScroll(rememberScrollState())) {
                CurrencySetting.choices.forEach { code ->
                    val label = code + " · " + CurrencySetting(code).symbol(LocalConfiguration.current.locales[0])
                    Row(
                        Modifier.fillMaxWidth().selectable(selected = code == selected, role = Role.RadioButton) { onPick(code); onDismiss() }.padding(vertical = 12.dp),
                        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp),
                    ) {
                        Box(Modifier.size(20.dp).border(if (code == selected) 6.dp else 2.dp, if (code == selected) c.acc else c.line, CircleShape))
                        Text(label, style = GasType.bodyStrong, color = c.ink)
                    }
                }
            }
        },
        confirmButton = {},
        dismissButton = { androidx.compose.material3.TextButton(onClick = onDismiss) { Text("Close", color = c.sub) } },
    )
}

@Composable
fun UnitsScreen(vm: MainViewModel, onBack: () -> Unit) {
    val c = Gas.colors
    val prefs by vm.prefs.collectAsStateWithLifecycle()
    val units = prefs.units
    var custom by remember { mutableStateOf(UnitPreset.matching(units) == null) }

    Column(Modifier.fillMaxSize()) {
        SettingsHeader("Units", onBack)
        Column(Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(horizontal = ScreenPadding).padding(bottom = 32.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Text("Everything you enter and see follows this. Your history is stored in gallons and miles, so you can switch any time.", style = GasType.body, color = c.sub)
            UnitPreset.entries.forEach { preset ->
                val on = !custom && preset.settings == units
                Row(
                    Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp)).background(if (on) c.soft else c.card)
                        .border(1.5.dp, if (on) c.acc else Color.Transparent, RoundedCornerShape(12.dp))
                        .selectable(selected = on, role = Role.RadioButton) { custom = false; vm.setUnits(preset.settings) }.padding(14.dp),
                    verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp),
                ) {
                    Box(Modifier.size(22.dp).border(if (on) 7.dp else 2.dp, if (on) c.acc else c.line, CircleShape))
                    Column {
                        Text(preset.label, style = GasType.itemTitle, color = c.ink)
                        Text(preset.detail, style = GasType.small, color = c.sub)
                    }
                }
            }
            Row(
                Modifier.fillMaxWidth().clickable(role = Role.Button) { custom = !custom }.padding(vertical = 10.dp),
                verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                GasIcon(if (custom) GasIcons.ChevronUp else GasIcons.Plus, c.acc, size = 18.dp)
                Text("Mix and match", style = GasType.bodyStrong.copy(fontSize = 14.sp), color = c.ink)
            }
            if (custom) {
                Column(verticalArrangement = Arrangement.spacedBy(14.dp)) {
                    Caps("Distance")
                    Segmented(DistanceUnit.entries.map { it.long.replaceFirstChar { ch -> ch.uppercase() } }, DistanceUnit.entries.indexOf(units.distance),
                        { vm.setUnits(units.copy(distance = DistanceUnit.entries[it])) })
                    Caps("Fuel")
                    Segmented(listOf("US gal", "Imp gal", "Liters"), VolumeUnit.entries.indexOf(units.volume),
                        { vm.setUnits(units.copy(volume = VolumeUnit.entries[it])) })
                    Caps("Efficiency")
                    val eff = EfficiencyUnit.entries
                    Segmented(eff.map { it.label }.take(2), eff.indexOf(units.efficiency).takeIf { it < 2 } ?: -1,
                        { vm.setUnits(units.copy(efficiency = eff[it])) })
                    Segmented(eff.map { it.label }.drop(2), (eff.indexOf(units.efficiency) - 2).takeIf { it >= 0 } ?: -1,
                        { vm.setUnits(units.copy(efficiency = eff[it + 2])) })
                    Caps("Electric efficiency")
                    val electric = ElectricEfficiencyUnit.entries
                    Segmented(electric.map { it.label }.take(2), electric.indexOf(units.electricEfficiency).takeIf { it < 2 } ?: -1,
                        { vm.setUnits(units.copy(electricEfficiency = electric[it])) })
                    Segmented(electric.map { it.label }.drop(2), (electric.indexOf(units.electricEfficiency) - 2).takeIf { it >= 0 } ?: -1,
                        { vm.setUnits(units.copy(electricEfficiency = electric[it + 2])) })
                }
            }
        }
    }
}

@Composable
fun AppearanceScreen(vm: MainViewModel, onBack: () -> Unit) {
    val c = Gas.colors
    val prefs by vm.prefs.collectAsStateWithLifecycle()

    Column(Modifier.fillMaxSize()) {
        SettingsHeader("Appearance", onBack)
        Column(Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(horizontal = ScreenPadding).padding(bottom = 32.dp), verticalArrangement = Arrangement.spacedBy(18.dp)) {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Caps("Theme")
                Segmented(ThemeMode.entries.map { it.label }, ThemeMode.entries.indexOf(prefs.themeMode), { vm.setThemeMode(ThemeMode.entries[it]) })
            }
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                Caps("Color palette")
                Palettes.all.chunked(3).forEach { rowPalettes ->
                    Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                        rowPalettes.forEach { p ->
                            val on = !prefs.wallpaperColors && prefs.palette == p.id
                            Column(
                                Modifier.weight(1f).clip(RoundedCornerShape(10.dp)).background(if (on) c.bg else c.card)
                                    .border(1.5.dp, if (on) c.ink else Color.Transparent, RoundedCornerShape(10.dp))
                                    .selectable(selected = on, role = Role.RadioButton) { vm.setPalette(p.id) }.padding(horizontal = 6.dp, vertical = 12.dp),
                                horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(8.dp),
                            ) {
                                Row(Modifier.size(46.dp).clip(CircleShape).border(1.dp, c.line, CircleShape)) {
                                    Box(Modifier.weight(1f).fillMaxSize().background(p.acc))
                                    Box(Modifier.weight(1f).fillMaxSize().background(p.accDark))
                                }
                                Text(p.id.label, style = GasType.bodyStrong.copy(fontSize = 13.sp), color = c.ink)
                            }
                        }
                    }
                }
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                ToggleRowFlush("Match my wallpaper", "Android 12 and newer. Replaces the palette above.", prefs.wallpaperColors, vm::setWallpaperColors)
            }
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Caps("Preview")
                Row(
                    Modifier.fillMaxWidth().clip(RoundedCornerShape(14.dp)).background(c.card).padding(14.dp),
                    verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp),
                ) {
                    Box(Modifier.clip(RoundedCornerShape(18.dp)).background(c.ink).padding(horizontal = 14.dp, vertical = 8.dp)) { Text("Honda", style = GasType.bodyStrong.copy(fontSize = 13.sp), color = c.bg) }
                    Pill("+2.1 MPG")
                    Spacer(Modifier.weight(1f))
                    Text("31.7", style = GasType.numMid.copy(fontSize = 24.sp), color = c.acc)
                    Box(Modifier.size(40.dp).clip(CircleShape).background(c.acc), contentAlignment = Alignment.Center) { GasIcon(GasIcons.Check, c.accInk, size = 20.dp, strokeWidth = 2.4f) }
                }
            }
        }
    }
}

@Composable
internal fun ToggleRowFlush(title: String, subtitle: String, checked: Boolean, onChange: (Boolean) -> Unit) {
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        Column(Modifier.weight(1f)) {
            Text(title, style = GasType.bodyStrong.copy(fontWeight = FontWeight.SemiBold), color = Gas.colors.ink)
            Text(subtitle, style = GasType.tiny.copy(fontWeight = FontWeight.Medium), color = Gas.colors.sub)
        }
        Spacer(Modifier.width(12.dp))
        GasSwitch(checked, onChange, title)
    }
}
