package com.naryzach.gastracker.data

import com.naryzach.gastracker.InputRules
import java.math.BigDecimal

/**
 * Reading and writing fill-ups as CSV, and planning an import. Pure Kotlin so it is unit tested.
 *
 * Files always use US gallons and miles, whatever units the app is showing, so they stay portable.
 * The old five-column export (vehicle,gallons,miles,price,date) is still understood.
 */
object CsvFormat {
    val EXPORT_HEADER = listOf(
        "date", "vehicle", "gallons", "miles", "price", "odometer", "full_tank", "missed_previous", "station", "grade", "notes",
        "kwh", "price_per_kwh", "octane", "charge_speed",
    )
    private val LEGACY_ORDER = listOf("vehicle", "gallons", "miles", "price", "date")

    /**
     * One fill-up as written in a file, tied to its vehicle by name. For an [electric] row, [gallons] is the kWh
     * and [price] the price per kWh; they are written to the "kwh" and "price_per_kwh" columns instead.
     */
    data class Row(
        val vehicle: String,
        val date: String,
        val gallons: Double,
        val miles: Double,
        val price: Double,
        val odometer: Double? = null,
        val fullTank: Boolean = true,
        val missedPrevious: Boolean = false,
        val station: String? = null,
        val grade: String? = null,
        val notes: String? = null,
        val electric: Boolean = false,
        /** Octane (gas) or charging speed (electric), written to the "octane" or "charge_speed" column. */
        val rating: String? = null,
    )

    data class ParseResult(val rows: List<Row>, val invalidRows: Int)

    // ---- writing ----

    fun plain(value: Double): String = BigDecimal.valueOf(value).stripTrailingZeros().toPlainString()

    /** Wraps a field in quotes (doubling any inner quotes) when it contains a comma or a quote. */
    fun quote(field: String): String =
        if (field.contains(',') || field.contains('"')) "\"" + field.replace("\"", "\"\"") + "\"" else field

    fun toLine(row: Row): String = listOf(
        row.date,
        quote(row.vehicle),
        if (row.electric) "" else plain(row.gallons),
        plain(row.miles),
        if (row.electric) "" else plain(row.price),
        row.odometer?.let { plain(it) } ?: "",
        if (row.fullTank) "1" else "0",
        if (row.missedPrevious) "1" else "0",
        quote(row.station.orEmpty().singleLine()),
        quote(row.grade.orEmpty().singleLine()),
        quote(row.notes.orEmpty().singleLine()),
        if (row.electric) plain(row.gallons) else "",
        if (row.electric) plain(row.price) else "",
        if (row.electric) "" else quote(row.rating.orEmpty().singleLine()),
        if (row.electric) quote(row.rating.orEmpty().singleLine()) else "",
    ).joinToString(",")

    fun export(rows: List<Row>): String =
        (listOf(EXPORT_HEADER.joinToString(",")) + rows.map { toLine(it) }).joinToString("\n", postfix = "\n")

    private fun String.singleLine() = replace(Regex("\\s+"), " ").trim()

    // ---- reading ----

    /** Splits one CSV line into fields, honouring quoted fields. */
    fun splitLine(line: String): List<String> {
        val fields = mutableListOf<String>()
        val current = StringBuilder()
        var inQuotes = false
        var i = 0
        while (i < line.length) {
            val c = line[i]
            when {
                inQuotes && c == '"' && line.getOrNull(i + 1) == '"' -> {
                    current.append('"')
                    i++
                }
                c == '"' -> inQuotes = !inQuotes
                c == ',' && !inQuotes -> {
                    fields.add(current.toString())
                    current.setLength(0)
                }
                else -> current.append(c)
            }
            i++
        }
        fields.add(current.toString())
        return fields
    }

    private val SYNONYMS = mapOf(
        "vehicle" to "vehicle", "name" to "vehicle",
        "gallons" to "gallons", "volume" to "gallons",
        "miles" to "miles", "trip_miles" to "miles", "distance" to "miles",
        "price" to "price", "price_per_gallon" to "price",
        "date" to "date",
        "odometer" to "odometer",
        "full_tank" to "full_tank", "full" to "full_tank", "fulltank" to "full_tank",
        "missed_previous" to "missed_previous",
        "station" to "station",
        "grade" to "grade", "fuel_grade" to "grade",
        "notes" to "notes", "note" to "notes",
        "kwh" to "kwh",
        "price_per_kwh" to "price_per_kwh",
        "octane" to "octane",
        "charge_speed" to "charge_speed", "charging_speed" to "charge_speed",
    )

    private fun columnNames(fields: List<String>): List<String?> =
        fields.map { SYNONYMS[it.trim().lowercase().replace(' ', '_')] }

    private fun looksLikeHeader(fields: List<String>): Boolean {
        val names = columnNames(fields)
        return "vehicle" in names && ("gallons" in names || "kwh" in names)
    }

    private fun parseBool(text: String?, default: Boolean): Boolean = when (text?.trim()?.lowercase()) {
        "1", "true", "yes", "y" -> true
        "0", "false", "no", "n" -> false
        else -> default
    }

    private fun parseRow(columns: List<String?>, fields: List<String>): Row? {
        fun get(name: String): String? = columns.indexOf(name).takeIf { it >= 0 }?.let { fields.getOrNull(it) }
        val vehicle = InputRules.cleanVehicleName(get("vehicle").orEmpty()).ifEmpty { return null }
        val fuel = InputRules.parseNumber(get("gallons").orEmpty())?.takeIf { it > 0 }
        val kwh = InputRules.parseNumber(get("kwh").orEmpty())?.takeIf { it > 0 }
        val electric = fuel == null && kwh != null
        val gallons = fuel ?: kwh ?: return null
        val miles = InputRules.parseNumber(get("miles").orEmpty())?.takeIf { it >= 0 } ?: return null
        val priceText = if (electric) get("price_per_kwh")?.takeIf { it.isNotBlank() } ?: get("price") else get("price")
        val price = InputRules.parseNumber(priceText.orEmpty())?.takeIf { it >= 0 } ?: return null
        val date = InputRules.normalizeDate(get("date").orEmpty()) ?: return null
        return Row(
            vehicle = vehicle,
            date = date,
            gallons = gallons,
            miles = miles,
            price = price,
            odometer = get("odometer")?.let { InputRules.parseNumber(it) }?.takeIf { it > 0 },
            fullTank = parseBool(get("full_tank"), true),
            missedPrevious = parseBool(get("missed_previous"), false),
            station = get("station")?.trim()?.ifEmpty { null },
            grade = get("grade")?.trim()?.ifEmpty { null },
            notes = get("notes")?.trim()?.ifEmpty { null },
            electric = electric,
            rating = (if (electric) get("charge_speed") else get("octane"))?.trim()?.ifEmpty { null },
        )
    }

    /** Parses a whole file. Blank lines are ignored and bad rows are counted instead of imported. */
    fun parse(lines: List<String>): ParseResult {
        val rows = mutableListOf<Row>()
        var invalid = 0
        var columns: List<String?> = LEGACY_ORDER
        var seenFirstLine = false
        for (rawLine in lines) {
            val line = rawLine.removePrefix("\uFEFF") // byte-order mark some spreadsheets add
            if (line.isBlank()) continue
            val fields = splitLine(line)
            if (!seenFirstLine) {
                seenFirstLine = true
                if (looksLikeHeader(fields)) {
                    columns = columnNames(fields)
                    continue
                }
            }
            val row = parseRow(columns, fields)
            if (row == null) invalid++ else rows.add(row)
        }
        return ParseResult(rows, invalid)
    }

    // ---- planning an import ----

    private fun key(r: Row) = listOf(r.vehicle.lowercase(), r.gallons, r.miles, r.price, r.date, r.electric)

    /**
     * A vehicle is either gas or electric, so rows of the other kind for a vehicle that is already known (by name,
     * ignoring case) are set aside, and so are later rows that disagree with the first row for a new vehicle.
     * Returns the rows to keep and how many were set aside.
     */
    fun separateMismatched(rows: List<Row>, electricByName: Map<String, Boolean>): Pair<List<Row>, Int> {
        val kind = HashMap(electricByName.mapKeys { it.key.lowercase() })
        val kept = mutableListOf<Row>()
        var dropped = 0
        for (r in rows) {
            val expected = kind.getOrPut(r.vehicle.lowercase()) { r.electric }
            if (expected == r.electric) kept.add(r) else dropped++
        }
        return kept to dropped
    }

    /**
     * Removes from [incoming] the rows already present in [existing] (matching vehicle name ignoring case,
     * gallons, miles, price and date). Counts rows as a multiset, so importing your own export again adds
     * nothing, while two genuinely identical fill-ups in a file are both kept if you hold fewer than two.
     */
    fun dropExisting(existing: List<Row>, incoming: List<Row>): Pair<List<Row>, Int> {
        val remaining = HashMap<List<Any>, Int>()
        for (r in existing) remaining[key(r)] = (remaining[key(r)] ?: 0) + 1
        val fresh = mutableListOf<Row>()
        var duplicates = 0
        for (r in incoming) {
            val k = key(r)
            val count = remaining[k] ?: 0
            if (count > 0) {
                remaining[k] = count - 1
                duplicates++
            } else {
                fresh.add(r)
            }
        }
        return fresh to duplicates
    }
}
