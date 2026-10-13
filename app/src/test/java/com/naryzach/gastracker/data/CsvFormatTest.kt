package com.naryzach.gastracker.data

import com.naryzach.gastracker.InputRules
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class CsvFormatTest {

    private fun row(vehicle: String = "Civic", gallons: Double = 10.0, miles: Double = 300.0, price: Double = 3.5,
                    date: String = "2024-03-05") =
        CsvFormat.Row(vehicle = vehicle, date = date, gallons = gallons, miles = miles, price = price)

    @Test
    fun `export then import round-trips every field including awkward names`() {
        val original = CsvFormat.Row(
            vehicle = "Dad's \"Big, Red\" Truck", date = "2026-08-04", gallons = 10.646, miles = 354.9, price = 5.29,
            odometer = 52310.0, fullTank = false, missedPrevious = true,
            station = "Costco, #12", grade = "Premium", notes = "Cold morning\nsecond line",
        )
        val parsed = CsvFormat.parse(CsvFormat.export(listOf(original)).lines())
        assertEquals(0, parsed.invalidRows)
        assertEquals(original.copy(notes = "Cold morning second line"), parsed.rows.single())
    }

    @Test
    fun `numbers are written plainly`() {
        assertEquals("10", CsvFormat.plain(10.0))
        assertEquals("5.39", CsvFormat.plain(5.39))
        assertEquals("354.9", CsvFormat.plain(354.9))
        assertEquals("0.0001", CsvFormat.plain(0.0001))
    }

    @Test
    fun `the old five-column export from earlier versions is understood`() {
        val parsed = CsvFormat.parse(
            listOf("vehicle,gallons,miles,price,date", "Lifan,1.328,70.5,4.69,2024-08-06", "\"Truck, Big\",15,300,3.9,2026-9-1")
        )
        assertEquals(0, parsed.invalidRows)
        assertEquals(listOf("Lifan", "Truck, Big"), parsed.rows.map { it.vehicle })
        assertEquals("2026-09-01", parsed.rows[1].date)
        assertTrue(parsed.rows.all { it.fullTank && !it.missedPrevious && it.odometer == null })
    }

    @Test
    fun `columns can be in any order and use friendly names`() {
        val parsed = CsvFormat.parse(listOf("Date,Name,Volume,Distance,Price per gallon,Full tank", "2026-01-02,Civic,10,300,3.5,no"))
        val r = parsed.rows.single()
        assertEquals("Civic", r.vehicle)
        assertEquals(300.0, r.miles, 0.0)
        assertFalse(r.fullTank)
    }

    @Test
    fun `a file with no header is read in the old column order`() {
        val parsed = CsvFormat.parse(listOf("Vehicle Two,10,300,3.5,2024-03-05"))
        assertEquals("Vehicle Two", parsed.rows.single().vehicle)
    }

    @Test
    fun `byte order mark and blank lines are ignored`() {
        val parsed = CsvFormat.parse(listOf("﻿vehicle,gallons,miles,price,date", "", "Civic,10,300,3.5,2024-03-05", "  "))
        assertEquals(1, parsed.rows.size)
        assertEquals(0, parsed.invalidRows)
    }

    @Test
    fun `invalid rows are counted rather than imported`() {
        val parsed = CsvFormat.parse(
            listOf(
                "vehicle,gallons,miles,price,date",
                "Civic,abc,300,3.5,2024-03-05",   // bad number
                "Civic,0,300,3.5,2024-03-05",     // zero gallons
                "Civic,10,-5,3.5,2024-03-05",     // negative miles
                "Civic,10,300,3.5,2024-02-30",    // not a real date
                "Civic,10,300,3.5",               // too few fields
                ",10,300,3.5,2024-03-05",         // no vehicle
                "Civic,10,300,3.5,2024-03-05",    // fine
            )
        )
        assertEquals(1, parsed.rows.size)
        assertEquals(6, parsed.invalidRows)
    }

    @Test
    fun `zero miles is allowed so a first fill-up can be recorded`() {
        assertEquals(0.0, CsvFormat.parse(listOf("Civic,10,0,3.5,2024-03-05")).rows.single().miles, 0.0)
    }

    @Test
    fun `splitLine handles quoted commas, escaped quotes and empty fields`() {
        assertEquals(listOf("a,b", "say \"hi\"", "", "d"), CsvFormat.splitLine("\"a,b\",\"say \"\"hi\"\"\",,d"))
    }

    @Test
    fun `dropExisting makes re-importing your own export a no-op`() {
        val existing = listOf(row(), row(date = "2024-04-01"))
        val incoming = listOf(row(vehicle = "civic"), row(date = "2024-04-01"))
        val (fresh, duplicates) = CsvFormat.dropExisting(existing, incoming)
        assertTrue(fresh.isEmpty())
        assertEquals(2, duplicates)
    }

    @Test
    fun `dropExisting keeps genuinely repeated rows beyond what you already hold`() {
        val (fresh, duplicates) = CsvFormat.dropExisting(listOf(row()), listOf(row(), row(), row(vehicle = "Truck")))
        assertEquals(listOf(row(), row(vehicle = "Truck")), fresh)
        assertEquals(1, duplicates)
    }

    @Test
    fun `legacy rows from the old database are validated like a CSV import`() {
        val ok = com.naryzach.gastracker.data.LegacyReader.toRow(" my   civic ", 10.0, 300.0, 3.5, "2024-3-5")!!
        assertEquals("my civic", ok.vehicle)
        assertEquals("2024-03-05", ok.date)
        assertNull(com.naryzach.gastracker.data.LegacyReader.toRow("", 10.0, 300.0, 3.5, "2024-03-05"))
        assertNull(com.naryzach.gastracker.data.LegacyReader.toRow("Civic", 0.0, 300.0, 3.5, "2024-03-05"))
        assertNull(com.naryzach.gastracker.data.LegacyReader.toRow("Civic", 10.0, 300.0, 3.5, "garbage"))
    }

    @Test
    fun `input rules still parse comma decimals and reject junk`() {
        assertEquals(12.5, InputRules.parseNumber("12,5")!!, 0.0)
        assertNull(InputRules.parseNumber("."))
        assertNull(InputRules.parseNumber("NaN"))
        assertEquals("2024-02-29", InputRules.normalizeDate("2024-2-29"))
        assertNull(InputRules.normalizeDate("2023-02-29"))
    }
}
