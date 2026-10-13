package com.naryzach.gastracker.data

import android.content.Context
import androidx.datastore.preferences.core.Preferences
import androidx.datastore.preferences.core.booleanPreferencesKey
import androidx.datastore.preferences.core.edit
import androidx.datastore.preferences.core.longPreferencesKey
import androidx.datastore.preferences.core.stringPreferencesKey
import androidx.datastore.preferences.preferencesDataStore
import com.naryzach.gastracker.domain.AppPrefs
import com.naryzach.gastracker.domain.ChoiceLists
import com.naryzach.gastracker.domain.CurrencySetting
import com.naryzach.gastracker.domain.DistanceUnit
import com.naryzach.gastracker.domain.EfficiencyUnit
import com.naryzach.gastracker.domain.ElectricEfficiencyUnit
import com.naryzach.gastracker.domain.OptionKind
import com.naryzach.gastracker.domain.PaletteId
import com.naryzach.gastracker.domain.Powertrain
import com.naryzach.gastracker.domain.ThemeMode
import com.naryzach.gastracker.domain.UnitSettings
import com.naryzach.gastracker.domain.VolumeUnit
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.map

internal val Context.settingsDataStore by preferencesDataStore(name = "settings")

/** Settings stored on the device; every change is saved immediately and observed as a Flow. */
class AppSettings(private val context: Context) {
    private object Keys {
        val theme = stringPreferencesKey("theme_mode")
        val palette = stringPreferencesKey("palette")
        val wallpaper = booleanPreferencesKey("wallpaper_colors")
        val distance = stringPreferencesKey("unit_distance")
        val volume = stringPreferencesKey("unit_volume")
        val efficiency = stringPreferencesKey("unit_efficiency")
        val electric = stringPreferencesKey("unit_electric_efficiency")
        val currency = stringPreferencesKey("currency")
        val details = booleanPreferencesKey("open_details_default")
        val odometer = booleanPreferencesKey("odometer_default")
        val lastVehicle = longPreferencesKey("last_vehicle_id")
        fun choice(power: Powertrain, kind: OptionKind) = stringPreferencesKey("choices_" + ChoiceLists.key(power, kind))
    }

    private val unitSeparator = '\u001F'

    private fun readChoices(p: Preferences): ChoiceLists = ChoiceLists.fromSaved(
        buildMap {
            ChoiceLists.allKeys.forEach { (power, kind) ->
                p[Keys.choice(power, kind)]?.let { put(ChoiceLists.key(power, kind), it.split(unitSeparator).filter(String::isNotEmpty)) }
            }
        },
    )

    private fun writeChoices(p: androidx.datastore.preferences.core.MutablePreferences, choices: ChoiceLists) {
        ChoiceLists.allKeys.forEach { (power, kind) ->
            if (choices.isCustom(power, kind)) p[Keys.choice(power, kind)] = choices.of(power, kind).joinToString(unitSeparator.toString())
            else p.remove(Keys.choice(power, kind))
        }
    }

    private inline fun <reified E : Enum<E>> Preferences.enum(key: Preferences.Key<String>, default: E): E =
        this[key]?.let { name -> enumValues<E>().firstOrNull { it.name == name } } ?: default

    val prefs: Flow<AppPrefs> = context.settingsDataStore.data.map { p ->
        AppPrefs(
            themeMode = p.enum(Keys.theme, ThemeMode.SYSTEM),
            palette = p.enum(Keys.palette, PaletteId.SPORT),
            wallpaperColors = p[Keys.wallpaper] ?: false,
            units = p.enum(Keys.efficiency, EfficiencyUnit.MPG_US).let { efficiency ->
                UnitSettings(
                    distance = p.enum(Keys.distance, DistanceUnit.MILES),
                    volume = p.enum(Keys.volume, VolumeUnit.US_GALLON),
                    efficiency = efficiency,
                    electricEfficiency = p.enum(Keys.electric, ElectricEfficiencyUnit.defaultFor(efficiency)),
                )
            },
            currency = CurrencySetting(p[Keys.currency] ?: "USD"),
            openDetailsByDefault = p[Keys.details] ?: false,
            odometerByDefault = p[Keys.odometer] ?: false,
            choices = readChoices(p),
            lastVehicleId = p[Keys.lastVehicle] ?: 0L,
        )
    }

    suspend fun setThemeMode(mode: ThemeMode) { context.settingsDataStore.edit { it[Keys.theme] = mode.name } }
    suspend fun setPalette(palette: PaletteId) { context.settingsDataStore.edit { it[Keys.palette] = palette.name } }
    suspend fun setWallpaperColors(on: Boolean) { context.settingsDataStore.edit { it[Keys.wallpaper] = on } }
    suspend fun setCurrency(code: String) { context.settingsDataStore.edit { it[Keys.currency] = code } }
    suspend fun setOpenDetailsByDefault(on: Boolean) { context.settingsDataStore.edit { it[Keys.details] = on } }
    suspend fun setOdometerByDefault(on: Boolean) { context.settingsDataStore.edit { it[Keys.odometer] = on } }
    suspend fun setChoices(choices: ChoiceLists) { context.settingsDataStore.edit { writeChoices(it, choices) } }
    suspend fun setLastVehicle(id: Long) { context.settingsDataStore.edit { it[Keys.lastVehicle] = id } }

    suspend fun setUnits(units: UnitSettings) {
        context.settingsDataStore.edit {
            it[Keys.distance] = units.distance.name
            it[Keys.volume] = units.volume.name
            it[Keys.efficiency] = units.efficiency.name
            it[Keys.electric] = units.electricEfficiency.name
        }
    }

    /** Applies the display settings from a restored backup. Where backups go is deliberately not part of it. */
    suspend fun applyBackup(p: AppPrefs) {
        context.settingsDataStore.edit {
            it[Keys.theme] = p.themeMode.name
            it[Keys.palette] = p.palette.name
            it[Keys.wallpaper] = p.wallpaperColors
            it[Keys.distance] = p.units.distance.name
            it[Keys.volume] = p.units.volume.name
            it[Keys.efficiency] = p.units.efficiency.name
            it[Keys.electric] = p.units.electricEfficiency.name
            it[Keys.currency] = p.currency.code
            it[Keys.details] = p.openDetailsByDefault
            it[Keys.odometer] = p.odometerByDefault
            writeChoices(it, p.choices)
        }
    }
}
