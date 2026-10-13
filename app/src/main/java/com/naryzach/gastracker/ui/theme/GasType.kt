package com.naryzach.gastracker.ui.theme

import androidx.compose.material3.Typography
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.Font
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontVariation
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.sp
import com.naryzach.gastracker.R

/**
 * Text styles from the Sport look: heavy, tightly tracked headings and tabular numerals, set in Sora
 * (a variable font bundled with the app, licensed under the SIL Open Font License; see assets/licenses).
 */
object GasType {
    private fun sora(weight: FontWeight) =
        Font(R.font.sora, weight = weight, variationSettings = FontVariation.Settings(FontVariation.weight(weight.weight)))

    val family = FontFamily(
        sora(FontWeight.Normal), sora(FontWeight.Medium), sora(FontWeight.SemiBold), sora(FontWeight.Bold), sora(FontWeight.ExtraBold),
    )

    /** Material's own components (dialog buttons, menus, date picker) use the same font. */
    val materialTypography: Typography by lazy {
        Typography().run {
        copy(
            displayLarge = displayLarge.copy(fontFamily = family), displayMedium = displayMedium.copy(fontFamily = family),
            displaySmall = displaySmall.copy(fontFamily = family), headlineLarge = headlineLarge.copy(fontFamily = family),
            headlineMedium = headlineMedium.copy(fontFamily = family), headlineSmall = headlineSmall.copy(fontFamily = family),
            titleLarge = titleLarge.copy(fontFamily = family), titleMedium = titleMedium.copy(fontFamily = family),
            titleSmall = titleSmall.copy(fontFamily = family), bodyLarge = bodyLarge.copy(fontFamily = family),
            bodyMedium = bodyMedium.copy(fontFamily = family), bodySmall = bodySmall.copy(fontFamily = family),
            labelLarge = labelLarge.copy(fontFamily = family, fontWeight = FontWeight.Bold),
            labelMedium = labelMedium.copy(fontFamily = family), labelSmall = labelSmall.copy(fontFamily = family),
        )
        }
    }

    val title = TextStyle(fontFamily = family, fontSize = 38.sp, lineHeight = 42.sp, fontWeight = FontWeight.ExtraBold, letterSpacing = (-1.6).sp)
    val heading = TextStyle(fontFamily = family, fontSize = 21.sp, lineHeight = 26.sp, fontWeight = FontWeight.ExtraBold, letterSpacing = (-0.5).sp)
    val itemTitle = TextStyle(fontFamily = family, fontSize = 16.sp, lineHeight = 22.sp, fontWeight = FontWeight.Bold, letterSpacing = (-0.2).sp)
    val body = TextStyle(fontFamily = family, fontSize = 14.sp, lineHeight = 21.sp, fontWeight = FontWeight.Medium)
    val bodyStrong = TextStyle(fontFamily = family, fontSize = 14.sp, lineHeight = 21.sp, fontWeight = FontWeight.Bold)
    val small = TextStyle(fontFamily = family, fontSize = 12.sp, lineHeight = 18.sp, fontWeight = FontWeight.Medium)
    val tiny = TextStyle(fontFamily = family, fontSize = 11.sp, lineHeight = 15.sp, fontWeight = FontWeight.SemiBold)

    /** Small uppercase label; callers pass the text already uppercased. */
    val caps = TextStyle(fontFamily = family, fontSize = 11.sp, lineHeight = 16.sp, fontWeight = FontWeight.SemiBold, letterSpacing = 0.7.sp)

    private const val TNUM = "tnum"
    val numHero = TextStyle(fontFamily = family, fontSize = 44.sp, lineHeight = 48.sp, fontWeight = FontWeight.ExtraBold, letterSpacing = (-2).sp, fontFeatureSettings = TNUM)
    val numBig = TextStyle(fontFamily = family, fontSize = 36.sp, lineHeight = 40.sp, fontWeight = FontWeight.ExtraBold, letterSpacing = (-1.5).sp, fontFeatureSettings = TNUM)
    val numMid = TextStyle(fontFamily = family, fontSize = 26.sp, lineHeight = 30.sp, fontWeight = FontWeight.ExtraBold, letterSpacing = (-1).sp, fontFeatureSettings = TNUM)
    val numInput = TextStyle(fontFamily = family, fontSize = 26.sp, lineHeight = 32.sp, fontWeight = FontWeight.Bold, letterSpacing = (-0.8).sp, fontFeatureSettings = TNUM)
    val numSmall = TextStyle(fontFamily = family, fontSize = 16.sp, lineHeight = 22.sp, fontWeight = FontWeight.Bold, fontFeatureSettings = TNUM)
}
