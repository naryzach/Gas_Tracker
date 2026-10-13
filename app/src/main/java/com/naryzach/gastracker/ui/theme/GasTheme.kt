package com.naryzach.gastracker.ui.theme

import android.os.Build
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.dynamicDarkColorScheme
import androidx.compose.material3.dynamicLightColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.ReadOnlyComposable
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import com.naryzach.gastracker.domain.PaletteId
import com.naryzach.gastracker.domain.ThemeMode

/** The colors every screen draws with. Names follow the mockups (Sport look). */
@Immutable
class GasColors(
    val isDark: Boolean,
    val bg: Color,
    val card: Color,
    val ink: Color,
    val sub: Color,
    val line: Color,
    /** Accent fill (buttons, highlights). */
    val acc: Color,
    /** Text or icons drawn on top of [acc]. */
    val accInk: Color,
    /** Soft tint of the accent, for pills and selected rows. */
    val soft: Color,
    /** Accent used as text on [bg]; darker than [acc] in light mode so it stays readable. */
    val accText: Color,
    /** The bold summary block. */
    val blk: Color,
    val blkInk: Color,
    val blkSub: Color,
    val warn: Color,
    val warnBg: Color,
)

/** One accent palette: a light-mode and a dark-mode shade for each role. */
class Palette(
    val id: PaletteId,
    val acc: Color, val accInk: Color, val soft: Color, val accText: Color,
    val accDark: Color, val accInkDark: Color, val softDark: Color, val accTextDark: Color,
)

object Palettes {
    val all: List<Palette> = listOf(
        Palette(PaletteId.SPORT, Color(0xFFFF5A1F), Color(0xFF0E0E0E), Color(0xFFFFE3D8), Color(0xFFA82F0A), Color(0xFFFF6A33), Color(0xFF0B0B0B), Color(0xFF3A1D12), Color(0xFFFF8A5C)),
        Palette(PaletteId.FRESH, Color(0xFF0F9D7A), Color.White, Color(0xFFD9F2E9), Color(0xFF0A6B54), Color(0xFF2FD3A5), Color(0xFF04221A), Color(0xFF123629), Color(0xFF2FD3A5)),
        Palette(PaletteId.OCEAN, Color(0xFF1F6FD1), Color.White, Color(0xFFDCEAFB), Color(0xFF1556A8), Color(0xFF5AA7FF), Color(0xFF07192F), Color(0xFF12294A), Color(0xFF8CC2FF)),
        Palette(PaletteId.LIME, Color(0xFF4D7C0F), Color.White, Color(0xFFE6F2C9), Color(0xFF3D6309), Color(0xFFC8F03C), Color(0xFF16200A), Color(0xFF28330F), Color(0xFFC8F03C)),
        Palette(PaletteId.BERRY, Color(0xFF7048C9), Color.White, Color(0xFFE9E0FA), Color(0xFF5B35A8), Color(0xFFB79BFF), Color(0xFF1B1033), Color(0xFF2E2150), Color(0xFFCDB8FF)),
        Palette(PaletteId.GRAPHITE, Color(0xFF0E0E0E), Color.White, Color(0xFFE9E9E5), Color(0xFF0E0E0E), Color(0xFFF5F5F2), Color(0xFF0B0B0B), Color(0xFF2A2A27), Color(0xFFF5F5F2)),
    )

    fun of(id: PaletteId): Palette = all.first { it.id == id }
}

fun gasColors(dark: Boolean, palette: Palette): GasColors =
    if (dark) {
        GasColors(
            isDark = true,
            bg = Color(0xFF0B0B0B), card = Color(0xFF171717), ink = Color(0xFFF5F5F2), sub = Color(0xFFA3A39B), line = Color(0xFF2A2A27),
            acc = palette.accDark, accInk = palette.accInkDark, soft = palette.softDark, accText = palette.accTextDark,
            blk = Color(0xFF1F1F1C), blkInk = Color.White, blkSub = Color(0xFFA3A39B),
            warn = Color(0xFFFFB86B), warnBg = Color(0xFF3A2A14),
        )
    } else {
        GasColors(
            isDark = false,
            bg = Color.White, card = Color(0xFFF4F4F1), ink = Color(0xFF0E0E0E), sub = Color(0xFF66665F), line = Color(0xFFE3E3DD),
            acc = palette.acc, accInk = palette.accInk, soft = palette.soft, accText = palette.accText,
            blk = Color(0xFF0E0E0E), blkInk = Color.White, blkSub = Color(0xFFB4B4AC),
            warn = Color(0xFF8A4B00), warnBg = Color(0xFFFFF0C9),
        )
    }

private val LocalGasColors = staticCompositionLocalOf { gasColors(false, Palettes.of(PaletteId.SPORT)) }

/** Access the current colors: `Gas.colors.acc`. */
object Gas {
    val colors: GasColors
        @Composable @ReadOnlyComposable get() = LocalGasColors.current
}

/**
 * Wraps the app in the chosen look. [wallpaperColors] swaps the accent for Android 12+ wallpaper colors.
 */
@Composable
fun GasTheme(
    mode: ThemeMode,
    palette: PaletteId,
    wallpaperColors: Boolean,
    content: @Composable () -> Unit,
) {
    val dark = when (mode) {
        ThemeMode.SYSTEM -> isSystemInDarkTheme()
        ThemeMode.LIGHT -> false
        ThemeMode.DARK -> true
    }
    val context = LocalContext.current
    var colors = gasColors(dark, Palettes.of(palette))
    if (wallpaperColors && Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
        val dyn = if (dark) dynamicDarkColorScheme(context) else dynamicLightColorScheme(context)
        colors = GasColors(
            isDark = dark, bg = colors.bg, card = colors.card, ink = colors.ink, sub = colors.sub, line = colors.line,
            acc = dyn.primary, accInk = dyn.onPrimary, soft = dyn.primaryContainer, accText = if (dark) dyn.primary else dyn.onPrimaryContainer,
            blk = colors.blk, blkInk = colors.blkInk, blkSub = colors.blkSub, warn = colors.warn, warnBg = colors.warnBg,
        )
    }
    val scheme = if (dark) {
        darkColorScheme(
            primary = colors.acc, onPrimary = colors.accInk, primaryContainer = colors.soft, onPrimaryContainer = colors.ink,
            background = colors.bg, onBackground = colors.ink, surface = colors.card, onSurface = colors.ink,
            surfaceVariant = colors.card, onSurfaceVariant = colors.sub, outline = colors.line, outlineVariant = colors.line,
            surfaceContainerHigh = colors.card, surfaceContainerHighest = colors.card, surfaceContainer = colors.card,
        )
    } else {
        lightColorScheme(
            primary = colors.acc, onPrimary = colors.accInk, primaryContainer = colors.soft, onPrimaryContainer = colors.ink,
            background = colors.bg, onBackground = colors.ink, surface = colors.bg, onSurface = colors.ink,
            surfaceVariant = colors.card, onSurfaceVariant = colors.sub, outline = colors.line, outlineVariant = colors.line,
            surfaceContainerHigh = colors.bg, surfaceContainerHighest = colors.card, surfaceContainer = colors.card,
        )
    }
    CompositionLocalProvider(LocalGasColors provides colors) {
        MaterialTheme(colorScheme = scheme, typography = GasType.materialTypography, content = content)
    }
}
