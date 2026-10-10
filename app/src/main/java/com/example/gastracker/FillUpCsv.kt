package com.example.gastracker

/**
 * Reading and writing fill-ups as CSV. Pure Kotlin (no Android types) so it can be unit tested.
 * Vehicle names may contain commas and quotes; they are quoted on export and unquoted on import.
 */
object FillUpCsv {
    const val HEADER = "vehicle,gallons,miles,price,date"
    private val HEADER_FIELDS = HEADER.split(",")

    data class ParseResult(val entries: List<FillUp>, val invalidRows: Int)
    data class DedupeResult(val fresh: List<FillUp>, val duplicates: Int)

    fun toLine(entry: FillUp): String =
        listOf(quote(entry.vehicle), entry.gallons, entry.miles, entry.price, quote(entry.date))
            .joinToString(",")

    /** Wraps a field in quotes (doubling any inner quotes) when it contains a comma or a quote. */
    fun quote(field: String): String =
        if (field.contains(',') || field.contains('"')) "\"" + field.replace("\"", "\"\"") + "\"" else field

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

    /** Parses one data row, or returns null if any field is missing or invalid. The id is always 0. */
    fun parseRow(line: String): FillUp? {
        val fields = splitLine(line)
        if (fields.size != HEADER_FIELDS.size) return null
        val vehicle = InputRules.cleanVehicleName(fields[0]).ifEmpty { return null }
        val gallons = InputRules.parseNumber(fields[1])?.takeIf { it > 0 } ?: return null
        val miles = InputRules.parseNumber(fields[2])?.takeIf { it >= 0 } ?: return null
        val price = InputRules.parseNumber(fields[3])?.takeIf { it >= 0 } ?: return null
        val date = InputRules.normalizeDate(fields[4]) ?: return null
        return FillUp(0, vehicle, gallons, miles, price, date)
    }

    /** Parses a whole file. A header row (if present) and blank lines are ignored; bad rows are counted. */
    fun parse(lines: List<String>): ParseResult {
        val entries = mutableListOf<FillUp>()
        var invalidRows = 0
        var seenFirstLine = false
        for (rawLine in lines) {
            val line = rawLine.removePrefix("﻿") // byte-order mark some spreadsheets add
            if (line.isBlank()) continue
            if (!seenFirstLine) {
                seenFirstLine = true
                if (splitLine(line).map { it.trim().lowercase() } == HEADER_FIELDS) continue
            }
            val entry = parseRow(line)
            if (entry == null) invalidRows++ else entries.add(entry)
        }
        return ParseResult(entries, invalidRows)
    }

    /**
     * Removes from [incoming] the rows already present in [existing], ignoring ids. Counts rows as a
     * multiset, so importing your own export again adds nothing, while two genuinely identical
     * fill-ups in a file are both kept if the database holds fewer than two.
     */
    fun dropExisting(existing: List<FillUp>, incoming: List<FillUp>): DedupeResult {
        val remaining = HashMap<FillUp, Int>()
        for (entry in existing) {
            val key = entry.copy(id = 0)
            remaining[key] = (remaining[key] ?: 0) + 1
        }
        val fresh = mutableListOf<FillUp>()
        var duplicates = 0
        for (entry in incoming) {
            val key = entry.copy(id = 0)
            val count = remaining[key] ?: 0
            if (count > 0) {
                remaining[key] = count - 1
                duplicates++
            } else {
                fresh.add(entry)
            }
        }
        return DedupeResult(fresh, duplicates)
    }
}
