package com.naryzach.gastracker.domain

enum class ThemeMode(val label: String) {
    SYSTEM("System"),
    LIGHT("Light"),
    DARK("Dark"),
}

/** Accent palettes; the colors themselves live in the UI theme. */
enum class PaletteId(val label: String) {
    SPORT("Sport"),
    FRESH("Fresh"),
    OCEAN("Ocean"),
    LIME("Lime"),
    BERRY("Berry"),
    GRAPHITE("Graphite"),
}

/** Everything the user can change in Settings. */
data class AppPrefs(
    val themeMode: ThemeMode = ThemeMode.SYSTEM,
    val palette: PaletteId = PaletteId.SPORT,
    val wallpaperColors: Boolean = false,
    val units: UnitSettings = UnitSettings(),
    val currency: CurrencySetting = CurrencySetting(),
    val openDetailsByDefault: Boolean = false,
    val odometerByDefault: Boolean = false,
    val choices: ChoiceLists = ChoiceLists(),
    val lastVehicleId: Long = 0,
)
