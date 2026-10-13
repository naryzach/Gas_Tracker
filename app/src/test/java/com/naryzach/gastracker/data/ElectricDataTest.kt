package com.naryzach.gastracker.data

import com.naryzach.gastracker.domain.AppPrefs
import com.naryzach.gastracker.domain.ElectricEfficiencyUnit
import com.naryzach.gastracker.domain.FillUp
import com.naryzach.gastracker.domain.Powertrain
import com.naryzach.gastracker.domain.UnitSettings
import com.naryzach.gastracker.domain.Vehicle
import com.naryzach.gastracker.domain.VehicleType
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class ElectricDataTest {
    private val tesla = Vehicle(5, "Tesla", VehicleType.CAR, 0xFF0F9D7A, powertrain = Powertrain.ELECTRIC, tankGallons = 75.0)
    private val charge = FillUp(0, 5, "2026-09-15", 42.7, 0.135, 170.0, station = "Home", grade = "Level 2")

    // ---- backup file ----

    @Test
    fun `an electric vehicle and the electric unit survive a backup round trip`() {
        val prefs = AppPrefs(units = UnitSettings(electricEfficiency = ElectricEfficiencyUnit.KWH_PER_100MI))
        val back = BackupFormat.decode(BackupFormat.encode(BackupData("t", "2.1", listOf(tesla), listOf(charge), prefs)))
        assertEquals(Powertrain.ELECTRIC, back.vehicles.single().powertrain)
        assertEquals(75.0, back.vehicles.single().tankGallons!!, 1e-9)
        assertEquals(charge, back.fillUps.single())
        assertEquals(ElectricEfficiencyUnit.KWH_PER_100MI, back.prefs!!.units.electricEfficiency)
    }

    @Test
    fun `a backup made before electric vehicles existed restores as gas`() {
        val old = """{"format":"gas-tracker-backup","version":1,
            "vehicles":[{"id":1,"name":"Honda","type":"car","color":4283138756}],
            "fillUps":[{"vehicleId":1,"date":"2026-08-04","gallons":10.6,"pricePerGallon":5.29,"tripMiles":354.9}],
            "settings":{"distance":"KILOMETERS","volume":"LITER","efficiency":"KM_PER_L"}}"""
        val back = BackupFormat.decode(old)
        assertEquals(Powertrain.GAS, back.vehicles.single().powertrain)
        // Settings saved without an electric unit get the one that goes with the fuel unit.
        assertEquals(ElectricEfficiencyUnit.KM_PER_KWH, back.prefs!!.units.electricEfficiency)
    }

    // ---- CSV ----

    private fun row(vehicle: String, gallons: Double, price: Double, electric: Boolean) =
        CsvFormat.Row(vehicle, "2026-09-15", gallons, 170.0, price, electric = electric)

    @Test
    fun `electric rows are written to the kwh columns and read back`() {
        val text = CsvFormat.export(listOf(row("Honda", 10.6, 5.29, false), row("Tesla", 42.7, 0.135, true)))
        val lines = text.trim().lines()
        assertTrue(lines[0].endsWith(",kwh,price_per_kwh,octane,charge_speed"))
        assertEquals("2026-09-15,Honda,10.6,170,5.29,,1,0,,,,,,,", lines[1])
        assertEquals("2026-09-15,Tesla,,170,,,1,0,,,,42.7,0.135,,", lines[2])
        val back = CsvFormat.parse(lines)
        assertEquals(0, back.invalidRows)
        assertEquals(listOf(false, true), back.rows.map { it.electric })
        assertEquals(42.7, back.rows[1].gallons, 1e-9)
        assertEquals(0.135, back.rows[1].price, 1e-9)
    }

    @Test
    fun `a file with only kwh columns is understood`() {
        val back = CsvFormat.parse(listOf("vehicle,date,kwh,miles,price_per_kwh", "Leaf,2026-09-15,30,110,0.12"))
        assertEquals(0, back.invalidRows)
        assertTrue(back.rows.single().electric)
        assertEquals(30.0, back.rows.single().gallons, 1e-9)
        assertEquals(0.12, back.rows.single().price, 1e-9)
    }

    @Test
    fun `gas and electric rows of the same name are not duplicates of each other`() {
        val gas = row("Car", 10.0, 0.13, false)
        val ev = row("Car", 10.0, 0.13, true)
        val (fresh, dup) = CsvFormat.dropExisting(listOf(gas), listOf(ev))
        assertEquals(1, fresh.size)
        assertEquals(0, dup)
    }

    @Test
    fun `rows that disagree with what a vehicle runs on are set aside`() {
        val rows = listOf(
            row("Honda", 10.0, 5.0, false), row("Honda", 30.0, 0.13, true),   // Honda is a known gas car
            row("Tesla", 30.0, 0.13, true), row("Tesla", 10.0, 5.0, false),   // Tesla is known and electric
            row("Leaf", 25.0, 0.12, true), row("Leaf", 8.0, 4.0, false),      // Leaf is new: its first row decides
        )
        val (kept, dropped) = CsvFormat.separateMismatched(rows, mapOf("honda" to false, "Tesla" to true))
        assertEquals(3, dropped)
        assertEquals(listOf("Honda", "Tesla", "Leaf"), kept.map { it.vehicle })
        assertFalse(kept[0].electric)
        assertTrue(kept[1].electric && kept[2].electric)
    }

    // ---- octane and charging speed ----

    @Test
    fun `octane and charging speed travel through backups`() {
        val gasFill = FillUp(0, 1, "2026-08-04", 10.6, 5.29, 354.9, grade = "Premium", rating = "91")
        val evFill = charge.copy(rating = "50 kW")
        val honda = Vehicle(1, "Honda", VehicleType.CAR)
        val choices = com.naryzach.gastracker.domain.ChoiceLists().added(Powertrain.GAS, com.naryzach.gastracker.domain.OptionKind.RATING, "95 RON")
        val prefs = AppPrefs(choices = choices)
        val back = BackupFormat.decode(BackupFormat.encode(BackupData("t", "2.1", listOf(honda, tesla), listOf(gasFill, evFill), prefs)))
        assertEquals(listOf("91", "50 kW"), back.fillUps.map { it.rating })
        assertEquals(choices, back.prefs!!.choices)
        assertEquals(listOf("87", "89", "91", "93", "95 RON"), back.prefs!!.choices.of(Powertrain.GAS, com.naryzach.gastracker.domain.OptionKind.RATING))
    }

    @Test
    fun `octane and charging speed are written to their own csv columns`() {
        val gasRow = CsvFormat.Row("Honda", "2026-09-15", 10.0, 300.0, 5.0, rating = "93")
        val evRow = CsvFormat.Row("Tesla", "2026-09-15", 40.0, 150.0, 0.13, electric = true, rating = "11 kW")
        val lines = CsvFormat.export(listOf(gasRow, evRow)).trim().lines()
        assertTrue(lines[1].endsWith(",93,"))
        assertTrue(lines[2].endsWith(",,11 kW"))
        val back = CsvFormat.parse(lines)
        assertEquals(listOf("93", "11 kW"), back.rows.map { it.rating })
    }
}
