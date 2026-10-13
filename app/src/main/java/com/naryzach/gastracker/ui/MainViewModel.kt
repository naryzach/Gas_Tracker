package com.naryzach.gastracker.ui

import android.app.Application
import android.net.Uri
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import com.naryzach.gastracker.GasTrackerApp
import com.naryzach.gastracker.data.CsvFormat
import com.naryzach.gastracker.data.ImportSummary
import com.naryzach.gastracker.domain.AddForm
import com.naryzach.gastracker.domain.AddFormLogic
import com.naryzach.gastracker.domain.AppPrefs
import com.naryzach.gastracker.domain.ChoiceLists
import com.naryzach.gastracker.domain.DistanceMode
import com.naryzach.gastracker.domain.FillUp
import com.naryzach.gastracker.domain.Formatter
import com.naryzach.gastracker.domain.FormEvaluation
import com.naryzach.gastracker.domain.OptionKind
import com.naryzach.gastracker.domain.PaletteId
import com.naryzach.gastracker.domain.Powertrain
import com.naryzach.gastracker.domain.ThemeMode
import com.naryzach.gastracker.domain.UnitSettings
import com.naryzach.gastracker.domain.Units
import com.naryzach.gastracker.domain.Vehicle
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.io.IOException
import java.time.LocalDate
import java.util.Locale

/** A short confirmation shown over the bar, optionally with an Undo. */
data class Toast(val message: String, val undoFillUpId: Long? = null, val id: Long = System.nanoTime())

class MainViewModel(application: Application) : AndroidViewModel(application) {
    private val app = application as GasTrackerApp
    private val repo = app.repository
    private val settings = app.settings

    val prefs: StateFlow<AppPrefs> = settings.prefs.stateIn(viewModelScope, SharingStarted.Eagerly, AppPrefs())
    val vehicles: StateFlow<List<Vehicle>> = repo.vehicles
    val fillUps: StateFlow<List<FillUp>> = repo.fillUps
    val ready: StateFlow<Boolean> = repo.ready
    val formatter: StateFlow<Formatter> = prefs.map { Formatter(it.units, it.currency, Locale.getDefault()) }
        .stateIn(viewModelScope, SharingStarted.Eagerly, Formatter())

    // ---- the Add screen's form ----

    var form by mutableStateOf(AddForm())
        private set
    var showFormErrors by mutableStateOf(false)
        private set
    var toast by mutableStateOf<Toast?>(null)
        private set

    /** The fill-up being edited on the Add screen, or null when adding a new one. */
    var editingId by mutableStateOf<Long?>(null)
        private set

    init {
        viewModelScope.launch { repo.load() }
    }

    fun updateForm(transform: (AddForm) -> AddForm) {
        form = transform(form)
    }

    /** The vehicle the Add form is for: the chosen one, else the last one used, else the first. */
    fun effectiveVehicle(): Vehicle? {
        val all = vehicles.value
        return all.firstOrNull { it.id == form.vehicleId }
            ?: all.firstOrNull { it.id == prefs.value.lastVehicleId }
            ?: fillUps.value.maxWithOrNull(compareBy({ it.date }, { it.id }))?.let { latest -> all.firstOrNull { it.id == latest.vehicleId } }
            ?: all.firstOrNull()
    }

    fun defaultMode(): DistanceMode = if (prefs.value.odometerByDefault) DistanceMode.ODOMETER else DistanceMode.TRIP

    fun selectVehicle(id: Long) {
        // A grade or rating chosen for a gas vehicle means nothing for an electric one, and the other way round.
        val before = effectiveVehicle()?.powertrain
        val after = vehicles.value.firstOrNull { it.id == id }?.powertrain
        val sameKind = before == null || after == null || before == after
        form = form.copy(vehicleId = id, grade = form.grade.takeIf { sameKind }, rating = form.rating.takeIf { sameKind })
        viewModelScope.launch { settings.setLastVehicle(id) }
    }

    private fun fillUpsForForm(): List<FillUp> = fillUps.value.filter { it.id != editingId }

    fun evaluate(): FormEvaluation {
        val vehicle = effectiveVehicle()
        return AddFormLogic.evaluate(form, vehicle, fillUpsForForm(), prefs.value.units, defaultMode())
    }

    private fun input(value: Double, decimals: Int): String =
        java.math.BigDecimal(value).setScale(decimals, java.math.RoundingMode.HALF_UP).stripTrailingZeros().toPlainString()

    /** Loads a saved fill-up into the form (in the user's units) so it can be changed. */
    fun startEdit(fillUpId: Long) {
        val f = fillUps.value.firstOrNull { it.id == fillUpId } ?: return
        val units = prefs.value.units
        val electric = vehicles.value.firstOrNull { it.id == f.vehicleId }?.isElectric == true
        editingId = f.id
        form = AddForm(
            vehicleId = f.vehicleId,
            date = runCatching { LocalDate.parse(f.date) }.getOrDefault(LocalDate.now()),
            volume = input(if (electric) f.gallons else Units.volumeOf(f.gallons, units.volume), 3),
            price = input(if (electric) f.pricePerGallon else Units.priceOf(f.pricePerGallon, units.volume), 3),
            distanceMode = if (f.odometerMiles != null) DistanceMode.ODOMETER else DistanceMode.TRIP,
            trip = input(Units.distanceOf(f.tripMiles, units.distance), 1),
            odometer = f.odometerMiles?.let { input(Units.distanceOf(it, units.distance), 1) }.orEmpty(),
            fullTank = f.fullTank,
            missedPrevious = f.skippedPrevious,
            station = f.station.orEmpty(),
            grade = f.grade,
            rating = f.rating,
            notes = f.notes.orEmpty(),
            detailsOpen = f.station != null || f.grade != null || f.rating != null || f.notes != null || f.skippedPrevious,
        )
        showFormErrors = false
    }

    fun cancelEdit() {
        if (editingId == null) return
        editingId = null
        form = AddForm()
        showFormErrors = false
    }

    /** Saves the form if it is complete (a new fill-up, or changes to the one being edited); otherwise shows what is missing. */
    fun saveFillUp(onEditSaved: () -> Unit = {}) {
        val vehicle = effectiveVehicle()
        val result = AddFormLogic.evaluate(form, vehicle, fillUpsForForm(), prefs.value.units, defaultMode())
        val fillUp = result.fillUp
        if (fillUp == null) {
            showFormErrors = true
            return
        }
        val fmt = formatter.value
        val editing = editingId
        if (editing != null) {
            viewModelScope.launch {
                repo.updateFillUp(fillUp.copy(id = editing))
                editingId = null
                form = AddForm()
                showFormErrors = false
                toast = Toast("Saved changes")
                onEditSaved()
            }
            return
        }
        viewModelScope.launch {
            val id = repo.addFillUp(fillUp)
            val parts = buildList {
                add(fmt.money(fillUp.cost))
                result.mpg?.let { add(fmt.efficiencyFull(it, vehicle?.powertrain ?: Powertrain.GAS)) }
            }
            toast = Toast("Saved · " + parts.joinToString(" · "), undoFillUpId = id)
            form = AddForm(vehicleId = fillUp.vehicleId, detailsOpen = form.detailsOpen, distanceMode = form.distanceMode)
            showFormErrors = false
        }
    }

    fun undoToast() {
        val id = toast?.undoFillUpId ?: return
        toast = null
        viewModelScope.launch { repo.deleteFillUp(id) }
    }

    fun dismissToast() { toast = null }

    fun showMessage(message: String) { toast = Toast(message) }

    // ---- vehicles and fill-ups ----

    fun saveVehicle(vehicle: Vehicle, onDone: (Long) -> Unit = {}) {
        viewModelScope.launch {
            val id = if (vehicle.id == 0L) repo.addVehicle(vehicle) else { repo.updateVehicle(vehicle); vehicle.id }
            if (vehicle.id == 0L) selectVehicle(id)
            onDone(id)
        }
    }

    fun deleteVehicle(id: Long, onDone: () -> Unit = {}) {
        viewModelScope.launch { repo.deleteVehicle(id); onDone() }
    }

    fun updateFillUp(fillUp: FillUp) { viewModelScope.launch { repo.updateFillUp(fillUp) } }

    fun deleteFillUp(id: Long, onDone: () -> Unit = {}) {
        viewModelScope.launch { repo.deleteFillUp(id); onDone() }
    }

    fun deleteAllFillUps() { viewModelScope.launch { repo.deleteAllFillUps(); showMessage("All fill-ups deleted") } }

    // ---- settings ----

    fun setThemeMode(mode: ThemeMode) { viewModelScope.launch { settings.setThemeMode(mode) } }
    fun setPalette(palette: PaletteId) { viewModelScope.launch { settings.setWallpaperColors(false); settings.setPalette(palette) } }
    fun setWallpaperColors(on: Boolean) { viewModelScope.launch { settings.setWallpaperColors(on) } }
    fun setUnits(units: UnitSettings) { viewModelScope.launch { settings.setUnits(units) } }
    fun setCurrency(code: String) { viewModelScope.launch { settings.setCurrency(code) } }
    fun setOpenDetailsByDefault(on: Boolean) { viewModelScope.launch { settings.setOpenDetailsByDefault(on) } }
    fun setOdometerByDefault(on: Boolean) { viewModelScope.launch { settings.setOdometerByDefault(on) } }

    /** Adds a choice to one of the chip lists and, when [select] is set, picks it for the fill-up being logged. */
    fun addChoice(power: Powertrain, kind: OptionKind, text: String, select: Boolean = false) {
        val cleaned = ChoiceLists.clean(text) ?: return
        viewModelScope.launch { settings.setChoices(prefs.value.choices.added(power, kind, cleaned)) }
        if (select) {
            val shown = prefs.value.choices.of(power, kind).firstOrNull { it.equals(cleaned, ignoreCase = true) } ?: cleaned
            form = if (kind == OptionKind.GRADE) form.copy(grade = shown) else form.copy(rating = shown)
        }
    }

    fun removeChoice(power: Powertrain, kind: OptionKind, item: String) {
        viewModelScope.launch { settings.setChoices(prefs.value.choices.removed(power, kind, item)) }
    }

    fun resetChoices(power: Powertrain, kind: OptionKind) {
        viewModelScope.launch { settings.setChoices(prefs.value.choices.reset(power, kind)) }
    }

    // ---- import and export ----

    fun importFrom(uri: Uri) {
        viewModelScope.launch {
            val lines = withContext(Dispatchers.IO) {
                try {
                    getApplication<Application>().contentResolver.openInputStream(uri)?.use { it.bufferedReader().readLines() }
                } catch (e: IOException) { null } catch (e: SecurityException) { null }
            }
            if (lines == null) { showMessage("Couldn't read that file"); return@launch }
            val summary = repo.importCsv(lines)
            showMessage(importMessage(summary))
        }
    }

    fun exportTo(uri: Uri) {
        viewModelScope.launch {
            val rows = repo.exportRows()
            val ok = withContext(Dispatchers.IO) {
                try {
                    val out = getApplication<Application>().contentResolver.openOutputStream(uri) ?: return@withContext false
                    out.bufferedWriter().use { it.write(CsvFormat.export(rows)) }
                    true
                } catch (e: IOException) { false }
            }
            showMessage(if (ok) "Exported ${rows.size} fill-ups" else "Export failed")
        }
    }

    private fun importMessage(s: ImportSummary): String {
        val skipped = listOfNotNull(
            if (s.duplicates > 0) "${s.duplicates} duplicate" + if (s.duplicates == 1) "" else "s" else null,
            if (s.invalid > 0) "${s.invalid} invalid row" + if (s.invalid == 1) "" else "s" else null,
        )
        val base = "Imported ${s.imported} fill-up" + (if (s.imported == 1) "" else "s")
        return base + (if (s.newVehicles > 0) ", ${s.newVehicles} new vehicle" + (if (s.newVehicles == 1) "" else "s") else "") +
            (if (skipped.isEmpty()) "" else " (skipped ${skipped.joinToString(" and ")})")
    }

    // ---- helpers for screens ----

    fun today(): LocalDate = LocalDate.now()

    /** Converts a canonical efficiency (miles per US gallon) into the display unit's number. */
    fun efficiencyOf(mpg: Double?): Double? = mpg?.let { Units.efficiency(it, 1.0, prefs.value.units.efficiency) }
}
