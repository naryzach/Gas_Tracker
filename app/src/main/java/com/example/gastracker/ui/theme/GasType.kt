package com.example.gastracker.ui.theme

import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.sp

/**
 * Text styles from the Sport look: heavy, tightly tracked headings and tabular numerals.
 * Uses the phone's own sans font; a bundled font can be swapped in here without touching any screen.
 */
object GasType {
    private val family = FontFamily.Default

    val title = TextStyle(fontFamily = family, fontSize = 40.sp, lineHeight = 42.sp, fontWeight = FontWeight.ExtraBold, letterSpacing = (-1.6).sp)
    val heading = TextStyle(fontFamily = family, fontSize = 22.sp, lineHeight = 26.sp, fontWeight = FontWeight.ExtraBold, letterSpacing = (-0.5).sp)
    val itemTitle = TextStyle(fontFamily = family, fontSize = 17.sp, lineHeight = 22.sp, fontWeight = FontWeight.Bold, letterSpacing = (-0.2).sp)
    val body = TextStyle(fontFamily = family, fontSize = 15.sp, lineHeight = 21.sp, fontWeight = FontWeight.Medium)
    val bodyStrong = TextStyle(fontFamily = family, fontSize = 15.sp, lineHeight = 21.sp, fontWeight = FontWeight.Bold)
    val small = TextStyle(fontFamily = family, fontSize = 13.sp, lineHeight = 18.sp, fontWeight = FontWeight.Medium)
    val tiny = TextStyle(fontFamily = family, fontSize = 11.5.sp, lineHeight = 15.sp, fontWeight = FontWeight.SemiBold)

    /** Small uppercase label; callers pass the text already uppercased. */
    val caps = TextStyle(fontFamily = family, fontSize = 12.sp, lineHeight = 16.sp, fontWeight = FontWeight.SemiBold, letterSpacing = 0.7.sp)

    private const val TNUM = "tnum"
    val numHero = TextStyle(fontFamily = family, fontSize = 46.sp, lineHeight = 48.sp, fontWeight = FontWeight.ExtraBold, letterSpacing = (-2).sp, fontFeatureSettings = TNUM)
    val numBig = TextStyle(fontFamily = family, fontSize = 38.sp, lineHeight = 40.sp, fontWeight = FontWeight.ExtraBold, letterSpacing = (-1.5).sp, fontFeatureSettings = TNUM)
    val numMid = TextStyle(fontFamily = family, fontSize = 28.sp, lineHeight = 30.sp, fontWeight = FontWeight.ExtraBold, letterSpacing = (-1).sp, fontFeatureSettings = TNUM)
    val numInput = TextStyle(fontFamily = family, fontSize = 28.sp, lineHeight = 32.sp, fontWeight = FontWeight.Bold, letterSpacing = (-0.8).sp, fontFeatureSettings = TNUM)
    val numSmall = TextStyle(fontFamily = family, fontSize = 17.sp, lineHeight = 22.sp, fontWeight = FontWeight.Bold, fontFeatureSettings = TNUM)
}
