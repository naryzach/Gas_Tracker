package com.example.gastracker

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class FillUpCsvTest {

    private fun fillUp(vehicle: String = "Civic", gallons: Double = 10.0, miles: Double = 300.0,
                       price: Double = 3.5, date: String = "2024-03-05", id: Int = 0) =
        FillUp(id, vehicle, gallons, miles, price, date)

    @Test
    fun `export then import round-trips a vehicle name containing commas and quotes`() {
        val original = fillUp(vehicle = "Dad's \"Big, Red\" Truck")
        val parsed = FillUpCsv.parse(listOf(FillUpCsv.HEADER, FillUpCsv.toLine(original)))
        assertEquals(listOf(original), parsed.entries)
        assertEquals(0, parsed.invalidRows)
    }

    @Test
    fun `plain names are not quoted`() {
        assertEquals("Civic,10.0,300.0,3.5,2024-03-05", FillUpCsv.toLine(fillUp()))
    }

    @Test
    fun `splitLine handles quoted commas, escaped quotes and empty fields`() {
        assertEquals(listOf("a,b", "say \"hi\"", "", "d"), FillUpCsv.splitLine("\"a,b\",\"say \"\"hi\"\"\",,d"))
    }

    @Test
    fun `header is skipped but a vehicle that merely starts with the word vehicle is kept`() {
        val withHeader = FillUpCsv.parse(listOf("Vehicle,Gallons,Miles,Price,Date", "Civic,10,300,3.5,2024-03-05"))
        assertEquals(1, withHeader.entries.size)

        val noHeader = FillUpCsv.parse(listOf("Vehicle Two,10,300,3.5,2024-03-05"))
        assertEquals("Vehicle Two", noHeader.entries.single().vehicle)
    }

    @Test
    fun `byte order mark and blank lines are ignored`() {
        val parsed = FillUpCsv.parse(listOf("﻿${FillUpCsv.HEADER}", "", "Civic,10,300,3.5,2024-03-05", "  "))
        assertEquals(1, parsed.entries.size)
        assertEquals(0, parsed.invalidRows)
    }

    @Test
    fun `invalid rows are counted rather than imported`() {
        val parsed = FillUpCsv.parse(
            listOf(
                FillUpCsv.HEADER,
                "Civic,abc,300,3.5,2024-03-05",   // bad number
                "Civic,0,300,3.5,2024-03-05",     // zero gallons
                "Civic,10,-5,3.5,2024-03-05",     // negative miles
                "Civic,10,300,3.5,2024-02-30",    // not a real date
                "Civic,10,300,3.5",               // too few fields
                ",10,300,3.5,2024-03-05",         // no vehicle
                "Civic,10,300,3.5,2024-03-05"     // fine
            )
        )
        assertEquals(1, parsed.entries.size)
        assertEquals(6, parsed.invalidRows)
    }

    @Test
    fun `zero miles is allowed so a first fill-up can be recorded`() {
        assertEquals(0.0, FillUpCsv.parseRow("Civic,10,0,3.5,2024-03-05")!!.miles, 0.0)
    }

    @Test
    fun `dates are normalised to zero-padded form`() {
        assertEquals("2024-03-05", FillUpCsv.parseRow("Civic,10,300,3.5,2024-3-5")!!.date)
    }

    @Test
    fun `dropExisting makes re-importing your own export a no-op`() {
        val existing = listOf(fillUp(id = 1), fillUp(id = 2, date = "2024-04-01"))
        val incoming = listOf(fillUp(), fillUp(date = "2024-04-01"))
        val result = FillUpCsv.dropExisting(existing, incoming)
        assertEquals(emptyList<FillUp>(), result.fresh)
        assertEquals(2, result.duplicates)
    }

    @Test
    fun `dropExisting keeps genuinely repeated rows beyond what the database holds`() {
        val existing = listOf(fillUp(id = 1))
        val incoming = listOf(fillUp(), fillUp(), fillUp(vehicle = "Truck"))
        val result = FillUpCsv.dropExisting(existing, incoming)
        assertEquals(listOf(fillUp(), fillUp(vehicle = "Truck")), result.fresh)
        assertEquals(1, result.duplicates)
    }

    @Test
    fun `parseNumber accepts comma decimals and rejects junk`() {
        assertEquals(12.5, InputRules.parseNumber("12,5")!!, 0.0)
        assertEquals(12.5, InputRules.parseNumber(" 12.5 ")!!, 0.0)
        assertNull(InputRules.parseNumber("."))
        assertNull(InputRules.parseNumber(""))
        assertNull(InputRules.parseNumber("NaN"))
        assertNull(InputRules.parseNumber("Infinity"))
    }

    @Test
    fun `normalizeDate validates real calendar dates including leap years`() {
        assertEquals("2024-02-29", InputRules.normalizeDate("2024-2-29"))
        assertNull(InputRules.normalizeDate("2023-02-29"))
        assertNull(InputRules.normalizeDate("1900-02-29"))
        assertEquals("2000-02-29", InputRules.normalizeDate("2000-02-29"))
        assertNull(InputRules.normalizeDate("2024-13-01"))
        assertNull(InputRules.normalizeDate("03/05/2024"))
    }

    @Test
    fun `cleanVehicleName trims, collapses whitespace and limits length`() {
        assertEquals("My Car", InputRules.cleanVehicleName("  My \n  Car  "))
        assertEquals("", InputRules.cleanVehicleName("   "))
        assertEquals(40, InputRules.cleanVehicleName("x".repeat(100)).length)
    }
}
