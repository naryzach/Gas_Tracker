package com.naryzach.gastracker.ui

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Fill
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.withTransform
import androidx.compose.ui.graphics.vector.PathParser
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp

/**
 * Line icons on a 24-unit grid, defined as SVG path data (the same icons as the mockups).
 * [strokes] are drawn as outlines; [fills] as solid shapes (used for the ⋮ dots).
 */
class IconDef(val strokes: List<String>, val fills: List<String> = emptyList())

private fun circle(cx: Double, cy: Double, r: Double) = "M${cx - r} ${cy}a$r $r 0 1 0 ${2 * r} 0a$r $r 0 1 0 ${-2 * r} 0"

object GasIcons {
    val Plus = IconDef(listOf("M12 5v14M5 12h14"))
    val Check = IconDef(listOf("m5 12 5 5 9-10"))
    val Close = IconDef(listOf("M6 6l12 12M18 6 6 18"))
    val ChevronDown = IconDef(listOf("m6 9 6 6 6-6"))
    val ChevronUp = IconDef(listOf("m18 15-6-6-6 6"))
    val ChevronRight = IconDef(listOf("m9 6 6 6-6 6"))
    val Back = IconDef(listOf("m15 6-6 6 6 6"))
    val ArrowRight = IconDef(listOf("M5 12h14M13 6l6 6-6 6"))
    val Pump = IconDef(listOf(
        "M5 21V5a2 2 0 0 1 2-2h5a2 2 0 0 1 2 2v16", "M3 21h13", "M8 7h3",
        "M14 10h2.5a1.5 1.5 0 0 1 1.5 1.5V16a1.5 1.5 0 0 0 3 0V9l-2.5-2.5",
    ))
    val Insights = IconDef(listOf("M3 20h18", "M6 20v-7M12 20V5M18 20v-10"))
    val History = IconDef(listOf("M8 6h13M8 12h13M8 18h13", "M3.5 6h.01M3.5 12h.01M3.5 18h.01"))
    val Garage = IconDef(listOf(
        "M4 17v-5l2-5a2 2 0 0 1 1.9-1.3h8.2A2 2 0 0 1 18 7l2 5v5", "M3 17h18", "M6 17v2M18 17v2",
        "M7.5 13.3v1.4M16.5 13.3v1.4",
    ))
    val More = IconDef(emptyList(), listOf(circle(12.0, 5.0, 1.6), circle(12.0, 12.0, 1.6), circle(12.0, 19.0, 1.6)))
    val Swap = IconDef(listOf("M7 4 3 8l4 4M3 8h14M17 20l4-4-4-4M21 16H7"))
    val Download = IconDef(listOf("M12 4v11M7 10l5 5 5-5M5 20h14"))
    val Upload = IconDef(listOf("M12 15V4M7 9l5-5 5 5M5 20h14"))
    val Search = IconDef(listOf(circle(11.0, 11.0, 7.0), "m20 20-4-4"))
    val Trash = IconDef(listOf("M4 7h16M10 11v6M14 11v6M6 7l1 13h10l1-13M9 7V4h6v3"))
    val Pencil = IconDef(listOf("M4 20h4L19 9l-4-4L4 16z"))
    val Warning = IconDef(listOf("M12 4 2.5 20h19z", "M12 10v4M12 17h.01"))
    val Calendar = IconDef(listOf("M6 5h12a3 3 0 0 1 3 3v10a3 3 0 0 1-3 3H6a3 3 0 0 1-3-3V8a3 3 0 0 1 3-3z", "M3 10h18M8 3v4M16 3v4"))
    val Ruler = IconDef(listOf("M3 17 17 3l4 4L7 21z", "m8 12 2 2M11 9l2 2M14 6l2 2"))
    val Coin = IconDef(listOf(circle(12.0, 12.0, 9.0), "M14.5 9.2c-.5-.8-1.4-1.2-2.5-1.2-1.5 0-2.5.8-2.5 2 0 3 5 1.6 5 4.3 0 1.2-1.1 2-2.5 2-1.2 0-2.2-.5-2.7-1.4M12 6v2M12 16v2"))
    val Theme = IconDef(listOf(circle(12.0, 12.0, 9.0)), listOf("M12 3a9 9 0 0 1 0 18z"))
    val Database = IconDef(listOf("M4 6c0-1.7 3.6-3 8-3s8 1.3 8 3-3.6 3-8 3-8-1.3-8-3z", "M4 6v6c0 1.7 3.6 3 8 3s8-1.3 8-3V6M4 12v6c0 1.7 3.6 3 8 3s8-1.3 8-3v-6"))
    val Bolt = IconDef(listOf("M13 2 4 14h7l-1 8 9-12h-7z"))
    val Folder = IconDef(listOf("M3 7a2 2 0 0 1 2-2h4l2 2h8a2 2 0 0 1 2 2v8a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2z"))
    val Server = IconDef(listOf(
        "M5 4h14a2 2 0 0 1 2 2v3a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V6a2 2 0 0 1 2-2z",
        "M5 13h14a2 2 0 0 1 2 2v3a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2v-3a2 2 0 0 1 2-2z",
        "M7 7.5h.01M7 16.5h.01",
    ))
    val Cloud = IconDef(listOf("M7 18h10a4 4 0 0 0 .6-7.95A5.5 5.5 0 0 0 7 9a4.5 4.5 0 0 0 0 9z"))
    val Restore = IconDef(listOf("M3 12a9 9 0 1 0 3-6.7L3 8", "M3 3v5h5", "M12 7v5l3 2"))
    val Lock = IconDef(listOf("M6 11h12a1 1 0 0 1 1 1v7a1 1 0 0 1-1 1H6a1 1 0 0 1-1-1v-7a1 1 0 0 1 1-1z", "M8 11V8a4 4 0 0 1 8 0v3"))
    val Gear = IconDef(listOf(
        circle(12.0, 12.0, 3.0),
        "M19.4 15a1.65 1.65 0 0 0 .33 1.82l.06.06a2 2 0 1 1-2.83 2.83l-.06-.06a1.65 1.65 0 0 0-1.82-.33 1.65 1.65 0 0 0-1 1.51V21a2 2 0 1 1-4 0v-.09A1.65 1.65 0 0 0 9 19.4a1.65 1.65 0 0 0-1.82.33l-.06.06a2 2 0 1 1-2.83-2.83l.06-.06a1.65 1.65 0 0 0 .33-1.82 1.65 1.65 0 0 0-1.51-1H3a2 2 0 1 1 0-4h.09A1.65 1.65 0 0 0 4.6 9a1.65 1.65 0 0 0-.33-1.82l-.06-.06a2 2 0 1 1 2.83-2.83l.06.06a1.65 1.65 0 0 0 1.82.33H9a1.65 1.65 0 0 0 1-1.51V3a2 2 0 1 1 4 0v.09a1.65 1.65 0 0 0 1 1.51 1.65 1.65 0 0 0 1.82-.33l.06-.06a2 2 0 1 1 2.83 2.83l-.06.06a1.65 1.65 0 0 0-.33 1.82V9a1.65 1.65 0 0 0 1.51 1H21a2 2 0 1 1 0 4h-.09a1.65 1.65 0 0 0-1.51 1z",
    ))
}

@Composable
fun GasIcon(icon: IconDef, tint: Color, modifier: Modifier = Modifier, size: Dp = 22.dp, strokeWidth: Float = 2f) {
    val strokePaths = remember(icon) { icon.strokes.map { PathParser().parsePathString(it).toPath() } }
    val fillPaths = remember(icon) { icon.fills.map { PathParser().parsePathString(it).toPath() } }
    Canvas(modifier.size(size)) {
        val s = this.size.width / 24f
        withTransform({ scale(s, s, Offset.Zero) }) {
            val stroke = Stroke(width = strokeWidth, cap = StrokeCap.Round, join = StrokeJoin.Round)
            strokePaths.forEach { drawPath(it, tint, style = stroke) }
            fillPaths.forEach { drawPath(it, tint, style = Fill) }
        }
    }
}
