package com.naryzach.gastracker.ui

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.withTransform
import androidx.compose.ui.graphics.vector.PathParser
import com.naryzach.gastracker.domain.VehicleType

/*
 * The cartoon vehicles, drawn on a 240 x 130 grid (side view, facing right). Colors are either the vehicle's
 * own color ("body"), a darker shade of it, or a fixed color for glass, tires and chrome.
 */

private enum class Role { BODY, DARK, FIXED }
private class Tone(val role: Role, val color: Color = Color.Unspecified)

private val BODY = Tone(Role.BODY)
private val DARK = Tone(Role.DARK)
private fun fx(argb: Long) = Tone(Role.FIXED, Color(argb))

private val GLASS = fx(0xFFCDE9F2)
private val TIRE = fx(0xFF1D2127)
private val ARCH = fx(0xFF14181D)
private val RIM = fx(0xFFC9D1D9)
private val RIM_LIGHT = fx(0xFFE7ECF0)
private val HUB = fx(0xFF6B7480)
private val HEADLIGHT = fx(0xFFFFE9A8)
private val TAILLIGHT = fx(0xFFFF6B5E)
private val SEAT = fx(0xFF2A2F36)
private val ENGINE = fx(0xFF3A4048)
private val ENGINE_LIGHT = fx(0xFF58606A)
private val CHROME = fx(0xFFB8C0C9)
private val CHROME_FORK = fx(0xFFAEB6BF)
private val FORK_SHADE = fx(0xFF8D97A3)
private val SPOKE = fx(0xFFB9C1CA)
private val LENS = fx(0xFFD9DEE3)
private val WHITE = fx(0xFFFFFFFF)
private val BLACK = fx(0xFF000000)

private sealed class Shape
private class FillPath(val d: String, val tone: Tone, val alpha: Float = 1f) : Shape()
private class StrokePath(val d: String, val tone: Tone, val width: Float, val round: Boolean, val alpha: Float = 1f) : Shape()
private class Dot(val cx: Float, val cy: Float, val r: Float, val tone: Tone) : Shape()
private class Oval(val cx: Float, val cy: Float, val rx: Float, val ry: Float, val tone: Tone, val alpha: Float) : Shape()
private class Box(val x: Float, val y: Float, val w: Float, val h: Float, val rx: Float, val tone: Tone, val alpha: Float) : Shape()
private class Seg(val x1: Float, val y1: Float, val x2: Float, val y2: Float, val tone: Tone, val width: Float) : Shape()

private class Scene {
    val shapes = mutableListOf<Shape>()
    fun shadow(rx: Float) { shapes += Oval(120f, 114f, rx, 5f, BLACK, 0.12f) }
    fun path(d: String, tone: Tone, alpha: Float = 1f) { shapes += FillPath(d, tone, alpha) }
    fun stroke(d: String, tone: Tone, width: Float, round: Boolean = true, alpha: Float = 1f) { shapes += StrokePath(d, tone, width, round, alpha) }
    fun dot(cx: Float, cy: Float, r: Float, tone: Tone) { shapes += Dot(cx, cy, r, tone) }
    fun box(x: Float, y: Float, w: Float, h: Float, rx: Float, tone: Tone, alpha: Float = 1f) { shapes += Box(x, y, w, h, rx, tone, alpha) }
    fun line(x1: Float, y1: Float, x2: Float, y2: Float, tone: Tone, width: Float) { shapes += Seg(x1, y1, x2, y2, tone, width) }

    /** Car-style wheel with a dark half-disc wheel well above it. */
    fun carWheel(cx: Float, arch: Float, tire: Float, rim: Float, hub: Float, cy: Float = 96f) {
        path("M${cx - arch} ${cy}A$arch $arch 0 0 1 ${cx + arch} ${cy}Z", ARCH)
        dot(cx, cy, tire, TIRE); dot(cx, cy, rim, RIM); dot(cx, cy, hub, HUB)
    }

    /** Motorcycle wheel with spokes. */
    fun spokeWheel(cx: Float, cy: Float) {
        dot(cx, cy, 21f, TIRE); dot(cx, cy, 14f, RIM_LIGHT)
        line(cx, cy - 12, cx, cy + 12, SPOKE, 2f); line(cx - 12, cy, cx + 12, cy, SPOKE, 2f)
        line(cx - 8.5f, cy - 8.5f, cx + 8.5f, cy + 8.5f, SPOKE, 2f); line(cx + 8.5f, cy - 8.5f, cx - 8.5f, cy + 8.5f, SPOKE, 2f)
        dot(cx, cy, 4.5f, HUB)
    }

    /** Scooter wheel (small, plain hub). */
    fun plainWheel(cx: Float, cy: Float) { dot(cx, cy, 16f, TIRE); dot(cx, cy, 9f, RIM_LIGHT); dot(cx, cy, 3f, HUB) }
}

private fun scene(block: Scene.() -> Unit) = Scene().apply(block).shapes

private val sedan = scene {
    shadow(104f)
    path("M12 94 C10 82 14 77 26 75 L56 71 C62 70 66 66 72 59 L84 45 C88 41 92 40 98 40 L146 40 C152 40 157 42 161 47 L176 66 C178 69 181 70 185 71 L210 76 C222 78 228 84 228 94 L228 98 C228 100 226 101 224 101 L16 101 C13 101 12 99 12 96 Z", BODY)
    path("M13 92 H227 V98 C227 100 225 101 223 101 H17 C14 101 13 99 13 97 Z", DARK, 0.6f)
    path("M91 49 Q93 45 99 45 L118 45 L118 66 L74 66 Z", GLASS)
    path("M124 45 L145 45 Q150 45 153 49 L167 66 L124 66 Z", GLASS)
    path("M96 47 L118 47 L118 52 L90 52 Z", WHITE, 0.35f)
    box(104f, 73f, 11f, 2.6f, 1.3f, DARK); box(135f, 73f, 11f, 2.6f, 1.3f, DARK)
    path("M219 78 L227 80 L227 86 L218 85 Z", HEADLIGHT); path("M13 79 L20 78 L20 85 L13 86 Z", TAILLIGHT)
    carWheel(60f, 22f, 16f, 8.5f, 3f); carWheel(182f, 22f, 16f, 8.5f, 3f)
}

private val suv = scene {
    shadow(104f)
    box(84f, 34f, 84f, 3.4f, 1.7f, DARK); box(92f, 36f, 3f, 5f, 0f, DARK); box(156f, 36f, 3f, 5f, 0f, DARK)
    path("M12 94 C10 80 14 74 26 72 L50 70 L66 48 C69 43 73 41 78 41 L168 41 C174 41 178 43 181 47 L194 68 L212 72 C223 74 228 82 228 94 L228 98 C228 100 226 101 224 101 L16 101 C13 101 12 99 12 96 Z", BODY)
    path("M13 92 H227 V98 C227 100 225 101 223 101 H17 C14 101 13 99 13 97 Z", DARK, 0.6f)
    path("M72 66 L83 50 Q85 46 90 46 L163 46 Q167 46 169 50 L183 66 Z", GLASS)
    box(109f, 46f, 6f, 20f, 0f, BODY); box(139f, 46f, 6f, 20f, 0f, BODY)
    box(94f, 74f, 11f, 2.6f, 1.3f, DARK); box(152f, 74f, 11f, 2.6f, 1.3f, DARK)
    path("M219 76 L227 78 L227 85 L218 84 Z", HEADLIGHT); path("M13 77 L20 76 L20 84 L13 85 Z", TAILLIGHT)
    carWheel(58f, 24f, 18f, 9.5f, 3.4f); carWheel(184f, 24f, 18f, 9.5f, 3.4f)
}

private val truck = scene {
    shadow(106f)
    path("M8 100 L8 66 L104 66 L104 48 C104 43 108 40 113 40 L156 40 C161 40 165 42 168 46 L186 64 L214 68 C224 70 230 78 230 90 L230 98 C230 100 228 101 226 101 L12 101 C10 101 8 100 8 98 Z", BODY)
    path("M14 69 L100 69 L100 77 L14 77 Z", DARK)
    path("M9 92 H229 V98 C229 100 227 101 225 101 H13 C10 101 9 99 9 98 Z", DARK, 0.6f)
    path("M112 47 L155 47 Q159 47 161 50 L174 63 L112 63 Z", GLASS)
    box(131f, 47f, 6f, 16f, 0f, BODY)
    box(118f, 73f, 11f, 2.6f, 1.3f, DARK)
    path("M221 74 L229 76 L229 83 L220 82 Z", HEADLIGHT); box(8f, 72f, 5f, 8f, 1.5f, TAILLIGHT)
    carWheel(50f, 24f, 18f, 9.5f, 3.4f); carWheel(188f, 24f, 18f, 9.5f, 3.4f)
}

private val van = scene {
    shadow(104f)
    path("M14 100 L14 56 C14 46 20 40 30 40 L150 40 C158 40 164 43 168 48 L188 70 L214 76 C224 78 228 84 228 92 L228 98 C228 100 226 101 224 101 L18 101 C16 101 14 100 14 98 Z", BODY)
    box(15f, 80f, 212f, 5f, 0f, WHITE, 0.28f)
    path("M15 92 H227 V98 C227 100 225 101 223 101 H19 C16 101 15 99 15 98 Z", DARK, 0.6f)
    box(26f, 48f, 38f, 24f, 5f, GLASS); box(70f, 48f, 38f, 24f, 5f, GLASS)
    path("M120 48 L150 48 Q156 48 159 52 L174 70 L120 70 Z", GLASS)
    box(114f, 46f, 2.4f, 48f, 0f, DARK, 0.6f)
    box(122f, 76f, 12f, 2.8f, 1.4f, DARK)
    path("M219 80 L227 82 L227 88 L218 87 Z", HEADLIGHT); box(14f, 70f, 4f, 10f, 1.5f, TAILLIGHT)
    carWheel(58f, 24f, 18f, 9.5f, 3.4f); carWheel(186f, 24f, 18f, 9.5f, 3.4f)
}

private val motorcycle = scene {
    shadow(104f)
    stroke("M108 96 C88 101 62 99 34 89", CHROME, 6.5f)
    stroke("M34 89 L28 87", HUB, 7f)
    line(56f, 92f, 106f, 85f, ENGINE, 6f)
    spokeWheel(56f, 92f); spokeWheel(188f, 92f)
    line(150f, 60f, 112f, 86f, ENGINE, 4.5f)
    path("M100 74 L134 74 C140 74 143 80 141 86 L137 96 L103 96 C98 96 96 92 98 86 Z", ENGINE)
    stroke("M104 78 H132 M103 83 H133 M102 88 H134", ENGINE_LIGHT, 2f, round = false)
    dot(121f, 90f, 7.5f, ENGINE_LIGHT); dot(121f, 90f, 3f, ENGINE)
    path("M104 62 C108 50 124 47 138 50 L154 58 C158 60 156 68 150 70 L108 72 Z", BODY)
    stroke("M110 55 C118 51 130 51 142 55", WHITE, 2.6f, alpha = 0.4f)
    path("M62 64 C72 58 96 58 106 64 L106 72 L60 72 Z", SEAT)
    path("M34 62 C40 53 54 54 64 58 L62 70 L32 71 Z", BODY)
    path("M34 62 L28 62 L28 69 L33 69 Z", TAILLIGHT)
    line(160f, 62f, 188f, 92f, CHROME_FORK, 6f)
    line(163f, 62f, 191f, 92f, FORK_SHADE, 2f)
    stroke("M172 76 C182 69 199 71 207 82", BODY, 6f)
    dot(176f, 63f, 9f, LENS); dot(176f, 63f, 6f, HEADLIGHT)
    stroke("M148 53 L159 46 L170 48", SEAT, 5f)
    dot(158f, 53f, 5f, SEAT)
}

private val scooter = scene {
    shadow(100f)
    plainWheel(62f, 99f); plainWheel(184f, 99f)
    line(182f, 54f, 185f, 99f, CHROME_FORK, 6f)
    path("M26 82 C26 66 40 60 60 60 L104 60 C112 60 116 65 116 71 L116 84 L100 86 L100 94 L42 94 C32 94 26 90 26 82 Z", BODY)
    stroke("M30 76 C34 66 44 62 58 62", WHITE, 2.6f, alpha = 0.35f)
    path("M40 58 C50 50 96 50 112 56 L112 63 L40 63 Z", SEAT)
    path("M26 78 L19 78 L19 86 L27 86 Z", TAILLIGHT)
    box(104f, 88f, 64f, 8f, 4f, DARK)
    path("M162 94 C153 80 150 64 152 52 C153 46 158 43 164 43 L172 43 C177 43 180 46 181 50 L192 94 Z", BODY)
    stroke("M158 80 C156 70 156 60 158 52", WHITE, 2.6f, alpha = 0.35f)
    path("M150 42 C152 33 168 31 182 37 L182 46 L152 48 Z", SEAT)
    line(156f, 38f, 150f, 30f, SEAT, 5f)
    dot(186f, 53f, 7f, LENS); dot(186f, 53f, 4.8f, HEADLIGHT)
    path("M172 90 C178 80 202 80 210 91 L210 95 L172 95 Z", BODY)
}

private fun shapesFor(type: VehicleType): List<Shape> = when (type) {
    VehicleType.CAR -> sedan
    VehicleType.SUV -> suv
    VehicleType.TRUCK -> truck
    VehicleType.VAN -> van
    VehicleType.MOTORCYCLE -> motorcycle
    VehicleType.SCOOTER -> scooter
}

private fun darken(c: Color, keep: Float) = Color(c.red * keep, c.green * keep, c.blue * keep, c.alpha)

/** A vehicle illustration in [color]. Width comes from the modifier; height follows the drawing's proportions. */
@Composable
fun VehicleArt(type: VehicleType, color: Color, modifier: Modifier = Modifier, electric: Boolean = false) {
    val shapes = remember(type) { shapesFor(type) }
    val paths = remember(type) {
        shapes.map { s ->
            when (s) {
                is FillPath -> PathParser().parsePathString(s.d).toPath()
                is StrokePath -> PathParser().parsePathString(s.d).toPath()
                else -> null
            }
        }
    }
    val dark = remember(color) { darken(color, 0.68f) }
    Canvas(modifier.aspectRatio(240f / 130f)) {
        val scale = size.width / 240f
        withTransform({ scale(scale, scale, Offset.Zero) }) {
            shapes.forEachIndexed { i, shape -> drawShape(shape, paths[i], color, dark) }
            if (electric) drawElectricBadge()
        }
    }
}

/** A green disc with a white lightning bolt in the top right corner of the drawing. */
private fun DrawScope.drawElectricBadge() {
    val center = Offset(213f, 27f)
    drawCircle(Color.White, radius = 21f, center = center)
    drawCircle(Color(0xFF12B886), radius = 18.5f, center = center)
    val bolt = listOf(13f to 2f, 4f to 14f, 11f to 14f, 10f to 22f, 19f to 10f, 12f to 10f)
    val path = Path()
    bolt.forEachIndexed { i, (x, y) ->
        val px = center.x + (x - 11.5f) * 0.82f
        val py = center.y + (y - 12f) * 0.82f
        if (i == 0) path.moveTo(px, py) else path.lineTo(px, py)
    }
    path.close()
    drawPath(path, Color.White)
}

private fun resolve(t: Tone, body: Color, dark: Color): Color = when (t.role) {
    Role.BODY -> body
    Role.DARK -> dark
    Role.FIXED -> t.color
}

private fun DrawScope.drawShape(shape: Shape, path: Path?, body: Color, dark: Color) {
    when (shape) {
        is FillPath -> drawPath(path!!, resolve(shape.tone, body, dark), alpha = shape.alpha)
        is StrokePath -> drawPath(
            path!!, resolve(shape.tone, body, dark), alpha = shape.alpha,
            style = Stroke(width = shape.width, cap = if (shape.round) StrokeCap.Round else StrokeCap.Butt, join = StrokeJoin.Round),
        )
        is Dot -> drawCircle(resolve(shape.tone, body, dark), radius = shape.r, center = Offset(shape.cx, shape.cy))
        is Oval -> drawOval(
            resolve(shape.tone, body, dark), alpha = shape.alpha,
            topLeft = Offset(shape.cx - shape.rx, shape.cy - shape.ry), size = Size(shape.rx * 2, shape.ry * 2),
        )
        is Box -> drawRoundRect(
            resolve(shape.tone, body, dark), alpha = shape.alpha,
            topLeft = Offset(shape.x, shape.y), size = Size(shape.w, shape.h), cornerRadius = CornerRadius(shape.rx, shape.rx),
        )
        is Seg -> drawLine(
            resolve(shape.tone, body, dark), Offset(shape.x1, shape.y1), Offset(shape.x2, shape.y2),
            strokeWidth = shape.width, cap = StrokeCap.Round,
        )
    }
}
