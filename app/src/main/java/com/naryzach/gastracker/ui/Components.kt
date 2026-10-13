package com.naryzach.gastracker.ui

import androidx.compose.animation.animateColorAsState
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.wrapContentHeight
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.input.VisualTransformation
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.naryzach.gastracker.domain.Vehicle
import com.naryzach.gastracker.ui.theme.Gas
import com.naryzach.gastracker.ui.theme.GasType

val ScreenPadding = 20.dp

fun Long.asColor(): Color = Color(this.toInt())

/** Page header: a big title with an optional line under it, and a slot on the right (usually the ⋮ button). */
@Composable
fun ScreenHeader(
    title: String,
    modifier: Modifier = Modifier,
    subtitle: (@Composable () -> Unit)? = null,
    leading: (@Composable () -> Unit)? = null,
    trailing: (@Composable () -> Unit)? = null,
) {
    Row(
        modifier.fillMaxWidth().padding(start = ScreenPadding, end = ScreenPadding, top = 18.dp, bottom = 10.dp),
        verticalAlignment = Alignment.Top,
    ) {
        Column(Modifier.weight(1f)) {
            leading?.invoke()
            Text(title, style = GasType.title, color = Gas.colors.ink)
            if (subtitle != null) {
                Spacer(Modifier.height(6.dp))
                subtitle()
            }
        }
        trailing?.invoke()
    }
}

@Composable
fun SquareIconButton(icon: IconDef, description: String, onClick: () -> Unit, modifier: Modifier = Modifier) {
    Box(
        modifier
            .size(42.dp)
            .clip(RoundedCornerShape(12.dp))
            .background(Gas.colors.card)
            .clickable(role = Role.Button, onClick = onClick)
            .semantics { contentDescription = description },
        contentAlignment = Alignment.Center,
    ) { GasIcon(icon, Gas.colors.ink) }
}

@Composable
fun Hairline(modifier: Modifier = Modifier) {
    HorizontalDivider(modifier, thickness = 1.dp, color = Gas.colors.line)
}

/** Small uppercase label. */
@Composable
fun Caps(text: String, modifier: Modifier = Modifier, color: Color = Gas.colors.sub) {
    Text(text.uppercase(), modifier, style = GasType.caps, color = color)
}

@Composable
fun Pill(text: String, modifier: Modifier = Modifier, warn: Boolean = false, neutral: Boolean = false) {
    val c = Gas.colors
    val bg = when { warn -> c.warnBg; neutral -> c.card; else -> c.soft }
    val fg = when { warn -> c.warn; neutral -> c.ink; else -> c.accText }
    Box(modifier.clip(RoundedCornerShape(11.dp)).background(bg).padding(horizontal = 9.dp, vertical = 3.dp)) {
        Text(text, style = GasType.tiny.copy(fontSize = 12.sp), color = fg, maxLines = 1)
    }
}

/** The gear in the corner of every top-level screen: it opens Settings. */
@Composable
fun SettingsButton(onClick: () -> Unit) {
    SquareIconButton(GasIcons.Gear, "Settings", onClick)
}

/** Underlined tabs with a little vehicle illustration, ending in a "+" to add one. */
@Composable
fun VehicleTabs(vehicles: List<Vehicle>, selectedId: Long?, onSelect: (Long) -> Unit, onAdd: () -> Unit, modifier: Modifier = Modifier) {
    val c = Gas.colors
    Column(modifier.fillMaxWidth()) {
        Row(Modifier.horizontalScroll(rememberScrollState()).padding(horizontal = ScreenPadding), horizontalArrangement = Arrangement.spacedBy(22.dp)) {
            vehicles.forEach { v ->
                val selected = v.id == selectedId
                Column(
                    Modifier.selectable(selected = selected, role = Role.Tab, onClick = { onSelect(v.id) }),
                    horizontalAlignment = Alignment.CenterHorizontally,
                ) {
                    Row(Modifier.padding(top = 10.dp, bottom = 11.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(7.dp)) {
                        VehicleArt(v.type, v.color.asColor(), Modifier.width(30.dp))
                        Text(v.name, style = GasType.bodyStrong, color = if (selected) c.ink else c.sub, maxLines = 1, overflow = TextOverflow.Ellipsis)
                        if (v.isElectric) GasIcon(GasIcons.Bolt, Color(0xFF12B886), size = 14.dp, strokeWidth = 2.4f)
                    }
                    Box(Modifier.height(3.dp).fillMaxWidth().background(if (selected) c.acc else Color.Transparent))
                }
            }
            Column(Modifier.clickable(role = Role.Button, onClick = onAdd).semantics { contentDescription = "Add a vehicle" }) {
                Box(Modifier.padding(top = 10.dp, bottom = 11.dp).height(21.dp).width(22.dp), contentAlignment = Alignment.Center) {
                    GasIcon(GasIcons.Plus, c.ink, size = 20.dp)
                }
                Box(Modifier.height(3.dp))
            }
        }
        Hairline()
    }
}

/** Tabs without illustrations (All, Honda, ...) used on Insights and History. */
@Composable
fun TextTabs(labels: List<String>, selected: Int, onSelect: (Int) -> Unit, modifier: Modifier = Modifier) {
    val c = Gas.colors
    Column(modifier.fillMaxWidth()) {
        Row(Modifier.horizontalScroll(rememberScrollState()).padding(horizontal = ScreenPadding), horizontalArrangement = Arrangement.spacedBy(22.dp)) {
            labels.forEachIndexed { i, label ->
                val on = i == selected
                Column(Modifier.selectable(selected = on, role = Role.Tab, onClick = { onSelect(i) })) {
                    Text(label, Modifier.padding(top = 10.dp, bottom = 11.dp), style = GasType.bodyStrong, color = if (on) c.ink else c.sub, maxLines = 1)
                    Box(Modifier.height(3.dp).fillMaxWidth().background(if (on) c.acc else Color.Transparent))
                }
            }
        }
        Hairline()
    }
}

/**
 * A row with a label on the left and a big number to type on the right. Errors replace the hint.
 */
@Composable
fun ValueRow(
    label: String,
    value: String,
    onValueChange: (String) -> Unit,
    modifier: Modifier = Modifier,
    hint: String? = null,
    error: String? = null,
    placeholder: String = "0.0",
    unit: String? = null,
    imeAction: ImeAction = ImeAction.Next,
    keyboardActions: KeyboardActions = KeyboardActions.Default,
) {
    val c = Gas.colors
    Column(modifier.fillMaxWidth()) {
        Row(Modifier.padding(horizontal = ScreenPadding, vertical = 10.dp), verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Text(label, style = GasType.small.copy(fontWeight = androidx.compose.ui.text.font.FontWeight.SemiBold), color = c.sub)
                val line = error ?: hint
                if (line != null) Text(line, style = GasType.tiny.copy(fontWeight = androidx.compose.ui.text.font.FontWeight.Medium), color = if (error != null) c.warn else c.sub)
            }
            BasicTextField(
                value = value,
                onValueChange = { new -> if (new.all { it.isDigit() || it == '.' || it == ',' }) onValueChange(new) },
                modifier = Modifier.width(150.dp).semantics { contentDescription = label },
                singleLine = true,
                textStyle = GasType.numInput.copy(color = c.ink, textAlign = TextAlign.End),
                cursorBrush = SolidColor(c.acc),
                keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal, imeAction = imeAction),
                keyboardActions = keyboardActions,
                decorationBox = { inner ->
                    Row(horizontalArrangement = Arrangement.End, verticalAlignment = Alignment.CenterVertically) {
                        Box(Modifier.weight(1f, fill = false), contentAlignment = Alignment.CenterEnd) {
                            if (value.isEmpty()) Text(placeholder, style = GasType.numInput.copy(textAlign = TextAlign.End), color = c.sub.copy(alpha = 0.4f))
                            inner()
                        }
                        if (unit != null) Text(unit, Modifier.padding(start = 4.dp), style = GasType.bodyStrong, color = c.sub)
                    }
                },
            )
        }
        Hairline()
    }
}

/** Plain text field in the same style (station, notes, names). */
@Composable
fun GasTextField(
    value: String,
    onValueChange: (String) -> Unit,
    label: String,
    modifier: Modifier = Modifier,
    placeholder: String = "",
    singleLine: Boolean = true,
    minHeight: Dp = 48.dp,
    keyboardType: KeyboardType = KeyboardType.Text,
    imeAction: ImeAction = ImeAction.Next,
    keyboardActions: KeyboardActions = KeyboardActions.Default,
    error: String? = null,
    /** Hides what's typed (with a Show/Hide button), switches off suggestions, and keeps it out of the keyboard's learning. */
    secret: Boolean = false,
    /** For addresses and usernames: no capital letters or autocorrect. */
    plain: Boolean = false,
    focusRequester: androidx.compose.ui.focus.FocusRequester? = null,
) {
    val c = Gas.colors
    var shown by remember { mutableStateOf(false) }
    Column(modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Caps(label)
        BasicTextField(
            value = value,
            onValueChange = onValueChange,
            modifier = Modifier.fillMaxWidth().then(if (focusRequester != null) Modifier.focusRequester(focusRequester) else Modifier).semantics { contentDescription = label },
            singleLine = singleLine,
            textStyle = GasType.body.copy(color = c.ink, fontSize = 16.sp),
            cursorBrush = SolidColor(c.acc),
            visualTransformation = if (secret && !shown) PasswordVisualTransformation() else VisualTransformation.None,
            keyboardOptions = KeyboardOptions(
                capitalization = if (secret || plain) KeyboardCapitalization.None else KeyboardCapitalization.Sentences,
                autoCorrectEnabled = !(secret || plain),
                keyboardType = if (secret) KeyboardType.Password else keyboardType,
                imeAction = imeAction,
            ),
            keyboardActions = keyboardActions,
            decorationBox = { inner ->
                Row(
                    Modifier.fillMaxWidth().heightIn(min = minHeight).clip(RoundedCornerShape(10.dp)).background(c.card)
                        .border(1.dp, if (error != null) c.warn else Color.Transparent, RoundedCornerShape(10.dp))
                        .padding(horizontal = 14.dp, vertical = 12.dp),
                    verticalAlignment = if (singleLine) Alignment.CenterVertically else Alignment.Top,
                ) {
                    Box(Modifier.weight(1f), contentAlignment = if (singleLine) Alignment.CenterStart else Alignment.TopStart) {
                        if (value.isEmpty()) Text(placeholder, style = GasType.body.copy(fontSize = 16.sp), color = c.sub.copy(alpha = 0.7f))
                        inner()
                    }
                    if (secret) {
                        Text(
                            if (shown) "Hide" else "Show",
                            Modifier.clickable(role = Role.Button) { shown = !shown }.padding(start = 12.dp, top = 4.dp, bottom = 4.dp),
                            style = GasType.bodyStrong.copy(fontSize = 13.sp), color = c.accText,
                        )
                    }
                }
            },
        )
        if (error != null) Text(error, style = GasType.tiny, color = c.warn)
    }
}

/** Two or three options in a rounded track; the chosen one is filled. */
@Composable
fun Segmented(options: List<String>, selected: Int, onSelect: (Int) -> Unit, modifier: Modifier = Modifier) {
    val c = Gas.colors
    Row(modifier.clip(RoundedCornerShape(10.dp)).background(c.card).padding(4.dp), horizontalArrangement = Arrangement.spacedBy(2.dp)) {
        options.forEachIndexed { i, label ->
            val on = i == selected
            val bg by animateColorAsState(if (on) c.ink else Color.Transparent, label = "seg")
            Box(
                Modifier.weight(1f).height(36.dp).clip(RoundedCornerShape(8.dp)).background(bg)
                    .selectable(selected = on, role = Role.RadioButton, onClick = { onSelect(i) }),
                contentAlignment = Alignment.Center,
            ) { Text(label, style = GasType.bodyStrong.copy(fontSize = 14.sp), color = if (on) c.bg else c.sub, maxLines = 1) }
        }
    }
}

@Composable
fun GasSwitch(checked: Boolean, onChange: (Boolean) -> Unit, label: String, modifier: Modifier = Modifier) {
    val c = Gas.colors
    val track by animateColorAsState(if (checked) (if (c.isDark) c.acc else c.ink) else c.line, label = "track")
    Box(
        modifier.width(50.dp).height(30.dp).clip(CircleShape).background(track)
            .toggleable(value = checked, role = Role.Switch, onValueChange = onChange)
            .semantics { contentDescription = label },
    ) {
        val x by androidx.compose.animation.core.animateDpAsState(if (checked) 23.dp else 3.dp, label = "knob")
        Box(Modifier.offset(x = x, y = 3.dp).size(24.dp).shadow(2.dp, CircleShape).background(Color.White, CircleShape))
    }
}

@Composable
fun ToggleRow(title: String, subtitle: String?, checked: Boolean, onChange: (Boolean) -> Unit, modifier: Modifier = Modifier) {
    val c = Gas.colors
    Row(modifier.fillMaxWidth().padding(horizontal = ScreenPadding + 4.dp, vertical = 8.dp), verticalAlignment = Alignment.CenterVertically) {
        Column(Modifier.weight(1f)) {
            Text(title, style = GasType.bodyStrong.copy(fontWeight = androidx.compose.ui.text.font.FontWeight.SemiBold), color = c.ink)
            if (subtitle != null) Text(subtitle, style = GasType.tiny.copy(fontWeight = androidx.compose.ui.text.font.FontWeight.Medium), color = c.sub)
        }
        Spacer(Modifier.width(12.dp))
        GasSwitch(checked, onChange, title)
    }
}

/** "+ More details  station, grade, notes" disclosure row. */
@Composable
fun DisclosureRow(
    title: String, summary: String, expanded: Boolean, onToggle: () -> Unit, modifier: Modifier = Modifier,
    sidePadding: Dp = ScreenPadding + 4.dp,
) {
    val c = Gas.colors
    Row(
        modifier.fillMaxWidth().clickable(role = Role.Button, onClick = onToggle).padding(horizontal = sidePadding, vertical = 12.dp),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        GasIcon(if (expanded) GasIcons.ChevronUp else GasIcons.Plus, c.acc, size = 18.dp)
        Text(title, style = GasType.bodyStrong.copy(fontSize = 14.sp), color = c.ink)
        if (!expanded) Text(summary, style = GasType.small, color = c.sub, maxLines = 1, overflow = TextOverflow.Ellipsis)
    }
}

/** Selectable chips (fuel grade, octane, fuel type) that wrap onto more lines when there are many. */
@OptIn(androidx.compose.foundation.layout.ExperimentalLayoutApi::class)
@Composable
fun ChipChoices(options: List<String>, selected: String?, onSelect: (String?) -> Unit, modifier: Modifier = Modifier, onAdd: (() -> Unit)? = null) {
    val c = Gas.colors
    androidx.compose.foundation.layout.FlowRow(modifier, horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        options.forEach { option ->
            val on = option == selected
            Box(
                Modifier.height(36.dp).clip(RoundedCornerShape(18.dp)).background(if (on) c.ink else c.card)
                    .selectable(selected = on, role = Role.RadioButton, onClick = { onSelect(if (on) null else option) })
                    .padding(horizontal = 16.dp),
                contentAlignment = Alignment.Center,
            ) { Text(option, style = GasType.bodyStrong.copy(fontSize = 13.sp), color = if (on) c.bg else c.ink) }
        }
        if (onAdd != null) {
            Box(
                Modifier.height(36.dp).clip(RoundedCornerShape(18.dp)).border(1.5.dp, c.line, RoundedCornerShape(18.dp))
                    .clickable(role = Role.Button, onClick = onAdd).padding(horizontal = 14.dp).semantics { contentDescription = "Add a choice" },
                contentAlignment = Alignment.Center,
            ) { GasIcon(GasIcons.Plus, c.ink, size = 16.dp) }
        }
    }
}

/** The bold black block with the two headline numbers. */
@Composable
fun SummaryBlock(leftLabel: String, leftValue: String, rightLabel: String, rightValue: String, rightUnit: String?, modifier: Modifier = Modifier) {
    val c = Gas.colors
    Row(
        modifier.fillMaxWidth().clip(RoundedCornerShape(14.dp)).background(c.blk).padding(horizontal = 18.dp, vertical = 16.dp),
        verticalAlignment = Alignment.Bottom,
    ) {
        Column(Modifier.weight(1f)) {
            Caps(leftLabel, color = c.blkSub)
            Spacer(Modifier.height(4.dp))
            Text(leftValue, style = GasType.numBig, color = c.blkInk, maxLines = 1)
        }
        Column(horizontalAlignment = Alignment.End) {
            Caps(rightLabel, color = c.blkSub)
            Spacer(Modifier.height(4.dp))
            Row(verticalAlignment = Alignment.Bottom) {
                Text(rightValue, style = GasType.numMid, color = c.acc, maxLines = 1)
                if (rightUnit != null) Text(" $rightUnit", Modifier.padding(bottom = 3.dp), style = GasType.small.copy(fontWeight = androidx.compose.ui.text.font.FontWeight.Bold), color = c.acc)
            }
        }
    }
}

@Composable
fun PrimaryButton(text: String, onClick: () -> Unit, modifier: Modifier = Modifier, icon: IconDef? = GasIcons.ArrowRight, enabled: Boolean = true) {
    val c = Gas.colors
    Row(
        modifier.fillMaxWidth().height(58.dp).clip(RoundedCornerShape(14.dp)).background(c.ink.copy(alpha = if (enabled) 1f else 0.4f))
            .clickable(enabled = enabled, role = Role.Button, onClick = onClick).padding(horizontal = 22.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(text, Modifier.weight(1f), style = GasType.itemTitle.copy(fontSize = 17.sp), color = c.bg)
        if (icon != null) GasIcon(icon, c.acc)
    }
}

@Composable
fun GhostButton(text: String, onClick: () -> Unit, modifier: Modifier = Modifier, danger: Boolean = false) {
    val c = Gas.colors
    Box(
        modifier.height(46.dp).clip(RoundedCornerShape(12.dp)).background(c.card).clickable(role = Role.Button, onClick = onClick).padding(horizontal = 18.dp),
        contentAlignment = Alignment.Center,
    ) { Text(text, style = GasType.bodyStrong, color = if (danger) c.warn else c.ink) }
}

/** Card surface used on Insights, Garage and detail pages. */
@Composable
fun GasCard(modifier: Modifier = Modifier, padding: PaddingValues = PaddingValues(16.dp), content: @Composable () -> Unit) {
    Box(modifier.fillMaxWidth().clip(RoundedCornerShape(14.dp)).background(Gas.colors.card).padding(padding)) { content() }
}

@Composable
fun EmptyState(title: String, body: String, modifier: Modifier = Modifier, action: (@Composable () -> Unit)? = null) {
    Column(modifier.fillMaxWidth().padding(32.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Text(title, style = GasType.heading, color = Gas.colors.ink, textAlign = TextAlign.Center)
        Text(body, style = GasType.body, color = Gas.colors.sub, textAlign = TextAlign.Center)
        if (action != null) { Spacer(Modifier.height(8.dp)); action() }
    }
}

enum class CenterLook { SAVE, ADD }

/** The four places on the bar, two either side of the centre button. */
enum class BarTab(val label: String, val icon: IconDef) {
    INSIGHTS("Insights", GasIcons.Insights),
    HISTORY("History", GasIcons.History),
    COMPARE("Compare", GasIcons.Swap),
    GARAGE("Garage", GasIcons.Garage),
}

/**
 * The bar: Insights and History on the left, Compare and Garage on the right, and a raised round button in the
 * middle that saves on the Add screen and takes you there from everywhere else.
 */
@Composable
fun GasBottomBar(
    selected: BarTab?,
    centerLook: CenterLook,
    centerDim: Boolean,
    onTab: (BarTab) -> Unit,
    onCenter: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val c = Gas.colors
    Column(modifier.fillMaxWidth().background(c.bg).navigationBarsPadding()) {
        Hairline()
        Box(Modifier.fillMaxWidth().height(72.dp)) {
            Row(Modifier.fillMaxWidth().padding(horizontal = 6.dp)) {
                BarItem(BarTab.INSIGHTS, selected, onTab, Modifier.weight(1f))
                BarItem(BarTab.HISTORY, selected, onTab, Modifier.weight(1f))
                Spacer(Modifier.width(84.dp))
                BarItem(BarTab.COMPARE, selected, onTab, Modifier.weight(1f))
                BarItem(BarTab.GARAGE, selected, onTab, Modifier.weight(1f))
            }
            Column(Modifier.align(Alignment.TopCenter).wrapContentHeight(Alignment.Top, unbounded = true).offset(y = (-30).dp), horizontalAlignment = Alignment.CenterHorizontally) {
                val fill = if (centerDim) c.card else c.acc
                val ink = if (centerDim) c.sub else c.accInk
                Box(
                    Modifier.size(66.dp)
                        .drawBehind {
                            if (!centerDim) {
                                val r = size.width * 0.78f
                                val center = Offset(size.width / 2f, size.height / 2f + 5.dp.toPx())
                                drawCircle(Brush.radialGradient(listOf(Color.Black.copy(alpha = 0.20f), Color.Transparent), center = center, radius = r), radius = r, center = center)
                            }
                        }
                        .background(c.bg, CircleShape).padding(6.dp)
                        .clip(CircleShape).background(fill)
                        .clickable(role = Role.Button, onClick = onCenter)
                        .semantics { contentDescription = if (centerLook == CenterLook.SAVE) "Save fill-up" else "Add a fill-up" },
                    contentAlignment = Alignment.Center,
                ) { GasIcon(if (centerLook == CenterLook.SAVE) GasIcons.Check else GasIcons.Pump, ink, size = 28.dp, strokeWidth = 2.4f) }
                Spacer(Modifier.height(4.dp))
                Text(if (centerLook == CenterLook.SAVE) "Save" else "Add", style = GasType.tiny.copy(fontWeight = androidx.compose.ui.text.font.FontWeight.Bold), color = c.ink)
            }
        }
    }
}

@Composable
private fun BarItem(tab: BarTab, selected: BarTab?, onTab: (BarTab) -> Unit, modifier: Modifier) {
    val c = Gas.colors
    val on = tab == selected
    val tint = if (on) c.ink else c.sub
    Column(
        modifier.height(72.dp).selectable(selected = on, role = Role.Tab, interactionSource = remember { MutableInteractionSource() }, indication = null, onClick = { onTab(tab) }),
        horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.Center,
    ) {
        GasIcon(tab.icon, tint)
        Spacer(Modifier.height(3.dp))
        Text(tab.label, style = GasType.tiny, color = tint, maxLines = 1)
        Spacer(Modifier.height(3.dp))
        Box(Modifier.size(5.dp).background(if (on) c.acc else Color.Transparent, CircleShape))
    }
}

/** Plain text style helper for body text in the current ink color. */
@Composable
fun BodyText(text: String, modifier: Modifier = Modifier, style: TextStyle = GasType.body, color: Color = Gas.colors.ink) {
    Text(text, modifier, style = style, color = color)
}
