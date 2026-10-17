package com.naryzach.gastracker.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.WindowInsetsSides
import androidx.compose.foundation.layout.displayCutout
import androidx.compose.foundation.layout.isImeVisible
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.only
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.statusBars
import androidx.compose.foundation.layout.union
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewmodel.compose.viewModel
import androidx.navigation.NavController
import androidx.navigation.NavType
import androidx.navigation.compose.NavHost
import androidx.navigation.compose.composable
import androidx.navigation.compose.currentBackStackEntryAsState
import androidx.navigation.compose.rememberNavController
import androidx.navigation.navArgument
import com.naryzach.gastracker.ui.theme.Gas
import com.naryzach.gastracker.ui.theme.GasType
import kotlinx.coroutines.delay

object Routes {
    const val ADD = "add"
    const val INSIGHTS = "insights"
    const val GARAGE = "garage"
    const val HISTORY = "history"
    const val COMPARE = "compare"
    const val SETTINGS = "settings"
    const val UNITS = "settings/units"
    const val APPEARANCE = "settings/appearance"
    const val CHOICES = "settings/choices"
    const val BACKUP = "settings/backup"
    const val BACKUP_SERVER = "settings/backup/server"
    fun vehicle(id: Long) = "vehicle/$id"
    fun vehicleEdit(id: Long) = "vehicle/edit/$id"
    fun entry(id: Long) = "entry/$id"
    fun edit(id: Long) = "edit/$id"
}

private val BAR_ROUTES = setOf(Routes.ADD, Routes.INSIGHTS, Routes.GARAGE, Routes.HISTORY, Routes.COMPARE)

private fun NavController.goTop(route: String) {
    if (route == Routes.ADD) {
        popBackStack(Routes.ADD, inclusive = false)
    } else {
        navigate(route) { popUpTo(Routes.ADD); launchSingleTop = true }
    }
}

private fun NavController.push(route: String) {
    navigate(route) { launchSingleTop = true }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
fun GasApp(vm: MainViewModel) {
    val c = Gas.colors
    val nav = rememberNavController()
    val entry by nav.currentBackStackEntryAsState()
    val route = entry?.destination?.route
    // While typing in a search box the bar would just float above the keyboard; the Add screen keeps it, as it holds Save.
    val showBar = route in BAR_ROUTES && !(WindowInsets.isImeVisible && route != Routes.ADD)
    val onAdd = route == Routes.ADD
    val backupVm: BackupViewModel = viewModel()
    val toast = vm.toast
    val form = vm.form

    val menu: @Composable () -> Unit = { SettingsButton { nav.push(Routes.SETTINGS) } }

    // The app draws edge to edge. Content stays clear of the status bar, a camera cutout, and in landscape a cutout or
    // navigation bar at the side; the bottom edge is handled below (bar, or the NavHost when the bar is hidden).
    val edges = WindowInsets.statusBars.union(WindowInsets.displayCutout).union(WindowInsets.navigationBars)
        .only(WindowInsetsSides.Top + WindowInsetsSides.Horizontal)

    Box(Modifier.fillMaxSize().background(c.bg)) {
        Column(Modifier.fillMaxSize().windowInsetsPadding(edges).imePadding()) {
            NavHost(
                nav, startDestination = Routes.ADD,
                // Screens without the bar still need to stay clear of the system gesture area.
                modifier = Modifier.weight(1f).then(if (showBar) Modifier else Modifier.navigationBarsPadding()),
            ) {
                composable(Routes.ADD) { AddScreen(vm, onAddVehicle = { nav.push(Routes.vehicleEdit(0)) }, menu = menu) }
                composable(Routes.INSIGHTS) { InsightsScreen(vm, menu = menu) }
                composable(Routes.GARAGE) {
                    GarageScreen(vm, onOpenVehicle = { nav.push(Routes.vehicle(it)) }, onAddVehicle = { nav.push(Routes.vehicleEdit(0)) }, menu = menu)
                }
                composable(Routes.HISTORY) { HistoryScreen(vm, onOpenEntry = { nav.push(Routes.entry(it)) }, menu = menu) }
                composable(Routes.COMPARE) { CompareScreen(vm, menu = menu) }
                composable(Routes.SETTINGS) {
                    SettingsScreen(
                        vm, backupVm, onBack = { nav.popBackStack() }, onUnits = { nav.push(Routes.UNITS) },
                        onAppearance = { nav.push(Routes.APPEARANCE) }, onBackup = { nav.push(Routes.BACKUP) },
                        onChoices = { nav.push(Routes.CHOICES) },
                    )
                }
                composable(Routes.CHOICES) { ChoicesScreen(vm, onBack = { nav.popBackStack() }) }
                composable(Routes.BACKUP) { BackupScreen(vm, backupVm, onBack = { nav.popBackStack() }, onServer = { nav.push(Routes.BACKUP_SERVER) }) }
                composable(Routes.BACKUP_SERVER) { BackupServerScreen(vm, backupVm, onBack = { nav.popBackStack() }) }
                composable(Routes.UNITS) { UnitsScreen(vm, onBack = { nav.popBackStack() }) }
                composable(Routes.APPEARANCE) { AppearanceScreen(vm, onBack = { nav.popBackStack() }) }
                composable("vehicle/{id}", listOf(navArgument("id") { type = NavType.LongType })) { e ->
                    val id = e.arguments?.getLong("id") ?: 0L
                    VehicleDetailScreen(
                        vm, id, onBack = { nav.popBackStack() }, onEdit = { nav.push(Routes.vehicleEdit(it)) },
                        onAddFillUp = { vid -> vm.selectVehicle(vid); nav.goTop(Routes.ADD) }, onOpenEntry = { nav.push(Routes.entry(it)) },
                    )
                }
                composable("vehicle/edit/{id}", listOf(navArgument("id") { type = NavType.LongType })) { e ->
                    val id = e.arguments?.getLong("id") ?: 0L
                    VehicleEditScreen(vm, id, onClose = { nav.popBackStack() }, onSaved = { nav.popBackStack() }, onDeleted = { nav.popBackStack(Routes.GARAGE, inclusive = false) })
                }
                composable("entry/{id}", listOf(navArgument("id") { type = NavType.LongType })) { e ->
                    EntryDetailScreen(
                        vm, e.arguments?.getLong("id") ?: 0L, onBack = { nav.popBackStack() },
                        onEdit = { id -> vm.startEdit(id); nav.push(Routes.edit(id)) },
                    )
                }
                composable("edit/{id}", listOf(navArgument("id") { type = NavType.LongType })) {
                    AddScreen(vm, onAddVehicle = { nav.push(Routes.vehicleEdit(0)) }, menu = {}, editing = true, onFinishEdit = { nav.popBackStack() })
                }
            }
            if (showBar) {
                val hasInput = form.volume.isNotEmpty() || form.price.isNotEmpty() || form.trip.isNotEmpty() || form.odometer.isNotEmpty()
                GasBottomBar(
                    selected = when (route) {
                        Routes.INSIGHTS -> BarTab.INSIGHTS
                        Routes.HISTORY -> BarTab.HISTORY
                        Routes.COMPARE -> BarTab.COMPARE
                        Routes.GARAGE -> BarTab.GARAGE
                        else -> null
                    },
                    centerLook = if (onAdd) CenterLook.SAVE else CenterLook.ADD,
                    centerDim = onAdd && !hasInput,
                    onTab = { tab ->
                        nav.goTop(
                            when (tab) {
                                BarTab.INSIGHTS -> Routes.INSIGHTS
                                BarTab.HISTORY -> Routes.HISTORY
                                BarTab.COMPARE -> Routes.COMPARE
                                BarTab.GARAGE -> Routes.GARAGE
                            },
                        )
                    },
                    onCenter = { if (onAdd) vm.saveFillUp() else nav.goTop(Routes.ADD) },
                )
            }
        }

        if (toast != null) {
            LaunchedEffect(toast.id) {
                delay(4500)
                if (vm.toast?.id == toast.id) vm.dismissToast()
            }
            Row(
                Modifier.align(Alignment.BottomCenter).navigationBarsPadding().padding(bottom = if (showBar) 92.dp else 20.dp, start = 20.dp, end = 20.dp)
                    .shadow(6.dp, RoundedCornerShape(12.dp)).clip(RoundedCornerShape(12.dp)).background(c.ink)
                    .padding(horizontal = 16.dp, vertical = 12.dp),
                verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(16.dp),
            ) {
                Text(toast.message, Modifier.weight(1f, fill = false), style = GasType.bodyStrong, color = c.bg)
                if (toast.undoFillUpId != null) {
                    Text("Undo", Modifier.clickable { vm.undoToast() }.padding(4.dp), style = GasType.bodyStrong, color = c.acc)
                }
            }
        }
    }
}
