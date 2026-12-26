package com.naryzach.gastracker.data

import com.naryzach.gastracker.InputRules
import com.naryzach.gastracker.domain.AppPrefs
import com.naryzach.gastracker.domain.ChoiceLists
import com.naryzach.gastracker.domain.CurrencySetting
import com.naryzach.gastracker.domain.DistanceUnit
import com.naryzach.gastracker.domain.EfficiencyUnit
import com.naryzach.gastracker.domain.ElectricEfficiencyUnit
import com.naryzach.gastracker.domain.FillUp
import com.naryzach.gastracker.domain.PaletteId
import com.naryzach.gastracker.domain.Powertrain
import com.naryzach.gastracker.domain.ThemeMode
import com.naryzach.gastracker.domain.UnitSettings
import com.naryzach.gastracker.domain.Vehicle
import com.naryzach.gastracker.domain.VehicleType
import com.naryzach.gastracker.domain.VolumeUnit
import org.json.JSONArray
import org.json.JSONException
import org.json.JSONObject
import java.security.MessageDigest
import java.time.LocalDateTime
import java.time.ZonedDateTime
import java.time.format.DateTimeFormatter

/** Everything a backup holds: vehicles, fill-ups, and the display settings (never passwords or server details). */
data class BackupData(
    val createdAt: String,
    val appVersion: String,
    val vehicles: List<Vehicle>,
    val fillUps: List<FillUp>,
    val prefs: AppPrefs? = null,
)

/**
 * The backup file: one JSON document. Written by the app, read back by a restore, and readable by a person.
 * Pure logic apart from org.json, so it is unit tested.
 */
object BackupFormat {
    const val FORMAT = "gas-tracker-backup"
    const val VERSION = 2

    class FormatException(message: String) : Exception(message)

    private val STAMP = DateTimeFormatter.ofPattern("yyyy-MM-dd-HHmm")
    private val NAME = Regex("""^gas-tracker-backup-(\d{4}-\d{2}-\d{2}-\d{4}).*\.json$""")
    private const val UNFINISHED = ".tmp" // not .part: Nextcloud refuses names that end like that

    fun fileName(time: ZonedDateTime): String = "gas-tracker-backup-" + time.format(STAMP) + ".json"

    /** True for files this app wrote, so cleanup never touches anything else in the folder. */
    fun isBackupName(name: String): Boolean = NAME.matches(name)

    /** What a backup is called on a server until all of it has arrived, so that one that broke off is never taken for a backup. */
    fun unfinishedName(name: String): String = ".$name$UNFINISHED"

    fun isUnfinishedName(name: String): Boolean =
        name.startsWith(".") && name.endsWith(UNFINISHED) && isBackupName(name.removePrefix(".").removeSuffix(UNFINISHED))

    fun timeOf(name: String): LocalDateTime? =
        NAME.find(name)?.groupValues?.get(1)?.let { runCatching { LocalDateTime.parse(it, STAMP) }.getOrNull() }

    /** The oldest backups beyond the newest [keep], by the timestamp in their names. Other files are never listed. */
    fun namesToPrune(names: List<String>, keep: Int): List<String> =
        names.filter(::isBackupName).sortedDescending().drop(keep.coerceAtLeast(1))

    // ---- writing ----

    fun encode(data: BackupData, includeStamp: Boolean = true): String {
        val root = JSONObject()
        root.put("format", FORMAT)
        root.put("version", VERSION)
        if (includeStamp) {
            root.put("createdAt", data.createdAt)
            root.put("appVersion", data.appVersion)
        }
        root.put("vehicles", JSONArray().also { arr ->
            data.vehicles.forEach { v ->
                arr.put(JSONObject().apply {
                    put("id", v.id)
                    put("name", v.name)
                    put("type", v.type.key)
                    put("color", v.color)
                    put("powertrain", v.powertrain.key)
                    v.make?.let { put("make", it) }
                    v.model?.let { put("model", it) }
                    v.year?.let { put("year", it) }
                    v.tankGallons?.let { put("tankGallons", it) }
                    v.fuelType?.let { put("fuelType", it) }
                    v.startOdometerMiles?.let { put("startOdometerMiles", it) }
                })
            }
        })
        root.put("fillUps", JSONArray().also { arr ->
            data.fillUps.forEach { f ->
                arr.put(JSONObject().apply {
                    put("vehicleId", f.vehicleId)
                    put("date", f.date)
                    put("gallons", f.gallons)
                    put("pricePerGallon", f.pricePerGallon)
                    put("tripMiles", f.tripMiles)
                    f.odometerMiles?.let { put("odometerMiles", it) }
                    put("fullTank", f.fullTank)
                    put("skippedPrevious", f.skippedPrevious)
                    f.station?.let { put("station", it) }
                    f.grade?.let { put("grade", it) }
                    f.rating?.let { put("rating", it) }
                    f.notes?.let { put("notes", it) }
                })
            }
        })
        data.prefs?.let { p ->
            root.put("settings", JSONObject().apply {
                put("themeMode", p.themeMode.name)
                put("palette", p.palette.name)
                put("wallpaperColors", p.wallpaperColors)
                put("distance", p.units.distance.name)
                put("volume", p.units.volume.name)
                put("efficiency", p.units.efficiency.name)
                put("electricEfficiency", p.units.electricEfficiency.name)
                put("currency", p.currency.code)
                put("openDetailsByDefault", p.openDetailsByDefault)
                put("odometerByDefault", p.odometerByDefault)
                put("choices", JSONObject().also { o -> p.choices.customLists().toSortedMap().forEach { (k, items) -> o.put(k, JSONArray(items)) } })
            })
        }
        return root.toString(1)
    }

    /** SHA-256 of the content alone (no timestamp), so identical data hashes the same and unchanged data is not re-uploaded. */
    fun contentHash(data: BackupData): String =
        MessageDigest.getInstance("SHA-256").digest(encode(data, includeStamp = false).toByteArray(Charsets.UTF_8))
            .joinToString("") { "%02x".format(it) }

    // ---- reading ----

    private fun JSONObject.str(key: String): String? = if (!has(key) || isNull(key)) null else getString(key)
    private fun JSONObject.dbl(key: String): Double? = if (!has(key) || isNull(key)) null else getDouble(key)

    /** Reads and checks a backup. A file that is not valid is refused whole, never half-restored. */
    fun decode(text: String): BackupData {
        val root = try { JSONObject(text) } catch (e: JSONException) { throw FormatException("This isn't a Gas Tracker backup file.") }
        if (root.optString("format") != FORMAT) throw FormatException("This isn't a Gas Tracker backup file.")
        val version = root.optInt("version", 0)
        if (version > VERSION) throw FormatException("This backup was made by a newer version of Gas Tracker. Update the app and try again.")
        if (version < 1) throw FormatException("This backup file is damaged.")

        try {
            val vehicleArray = root.optJSONArray("vehicles") ?: JSONArray()
            val vehicles = (0 until vehicleArray.length()).map { i ->
                val o = vehicleArray.getJSONObject(i)
                Vehicle(
                    id = o.getLong("id"),
                    name = InputRules.cleanVehicleName(o.getString("name")).ifEmpty { throw FormatException("A vehicle in this backup has no name.") },
                    type = VehicleType.fromKey(o.str("type")),
                    color = o.getLong("color"),
                    make = o.str("make"), model = o.str("model"),
                    year = if (o.has("year") && !o.isNull("year")) o.getInt("year") else null,
                    tankGallons = o.dbl("tankGallons"), fuelType = o.str("fuelType"),
                    startOdometerMiles = o.dbl("startOdometerMiles"),
                    powertrain = Powertrain.fromKey(o.str("powertrain")),
                )
            }
            val ids = vehicles.map { it.id }.toSet()
            if (ids.size != vehicles.size) throw FormatException("This backup lists the same vehicle twice.")
            val fillArray = root.optJSONArray("fillUps") ?: JSONArray()
            val fillUps = (0 until fillArray.length()).map { i ->
                val o = fillArray.getJSONObject(i)
                val vehicleId = o.getLong("vehicleId")
                if (vehicleId !in ids) throw FormatException("Fill-up ${i + 1} belongs to a vehicle that isn't in the backup.")
                val date = InputRules.normalizeDate(o.getString("date")) ?: throw FormatException("Fill-up ${i + 1} has an invalid date.")
                val gallons = o.getDouble("gallons")
                val price = o.getDouble("pricePerGallon")
                val trip = o.getDouble("tripMiles")
                if (!(gallons > 0) || price < 0 || trip < 0) throw FormatException("Fill-up ${i + 1} has an invalid amount.")
                FillUp(
                    vehicleId = vehicleId, date = date, gallons = gallons, pricePerGallon = price, tripMiles = trip,
                    odometerMiles = o.dbl("odometerMiles"),
                    fullTank = o.optBoolean("fullTank", true), skippedPrevious = o.optBoolean("skippedPrevious", false),
                    station = o.str("station"), grade = o.str("grade"), notes = o.str("notes"), rating = o.str("rating"),
                )
            }
            val prefs = root.optJSONObject("settings")?.let { s ->
                fun <E : Enum<E>> pick(values: Array<E>, name: String?, default: E): E = values.firstOrNull { it.name == name } ?: default
                AppPrefs(
                    themeMode = pick(ThemeMode.entries.toTypedArray(), s.str("themeMode"), ThemeMode.SYSTEM),
                    palette = pick(PaletteId.entries.toTypedArray(), s.str("palette"), PaletteId.SPORT),
                    wallpaperColors = s.optBoolean("wallpaperColors", false),
                    units = pick(EfficiencyUnit.entries.toTypedArray(), s.str("efficiency"), EfficiencyUnit.MPG_US).let { efficiency ->
                        UnitSettings(
                            pick(DistanceUnit.entries.toTypedArray(), s.str("distance"), DistanceUnit.MILES),
                            pick(VolumeUnit.entries.toTypedArray(), s.str("volume"), VolumeUnit.US_GALLON),
                            efficiency,
                            pick(ElectricEfficiencyUnit.entries.toTypedArray(), s.str("electricEfficiency"), ElectricEfficiencyUnit.defaultFor(efficiency)),
                        )
                    },
                    currency = CurrencySetting(s.str("currency") ?: "USD"),
                    openDetailsByDefault = s.optBoolean("openDetailsByDefault", false),
                    odometerByDefault = s.optBoolean("odometerByDefault", false),
                    choices = ChoiceLists.fromSaved(
                        s.optJSONObject("choices")?.let { o ->
                            o.keys().asSequence().associateWith { k -> o.optJSONArray(k)?.let { a -> (0 until a.length()).map { i -> a.optString(i) } }.orEmpty() }
                        }.orEmpty(),
                    ),
                )
            }
            return BackupData(root.optString("createdAt"), root.optString("appVersion"), vehicles, fillUps, prefs)
        } catch (e: JSONException) {
            throw FormatException("This backup file is damaged or incomplete.")
        }
    }
}
