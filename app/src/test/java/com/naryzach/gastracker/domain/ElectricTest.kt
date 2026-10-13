package com.naryzach.gastracker.domain

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.LocalDate
import java.util.Locale

class ElectricTest {
    private val tesla = Vehicle(id = 5, name = "Tesla", type = VehicleType.CAR, powertrain = Powertrain.ELECTRIC)
    private val honda = Vehicle(id = 1, name = "Honda", type = VehicleType.CAR)

    // ---- units ----

    @Test
    fun `electric efficiency in each unit`() {
        // 240 miles on 60 kWh is 4 mi/kWh, 25 kWh per 100 miles.
        assertEquals(4.0, Units.electricEfficiency(240.0, 60.0, ElectricEfficiencyUnit.MI_PER_KWH)!!, 1e-9)
        assertEquals(25.0, Units.electricEfficiency(240.0, 60.0, ElectricEfficiencyUnit.KWH_PER_100MI)!!, 1e-9)
        assertEquals(6.437, Units.electricEfficiency(240.0, 60.0, ElectricEfficiencyUnit.KM_PER_KWH)!!, 0.001)
        assertEquals(15.53, Units.electricEfficiency(240.0, 60.0, ElectricEfficiencyUnit.KWH_PER_100KM)!!, 0.01)
        assertNull(Units.electricEfficiency(0.0, 60.0, ElectricEfficiencyUnit.MI_PER_KWH))
        assertNull(Units.electricEfficiency(240.0, 0.0, ElectricEfficiencyUnit.MI_PER_KWH))
    }

    @Test
    fun `mpg equivalent uses the EPA figure`() {
        // A car doing 4 mi/kWh is about 135 MPGe.
        assertEquals(134.8, Units.mpgEquivalent(4.0), 0.05)
    }

    @Test
    fun `the electric unit follows the fuel unit unless chosen`() {
        assertEquals(ElectricEfficiencyUnit.MI_PER_KWH, UnitSettings().electricEfficiency)
        assertEquals(ElectricEfficiencyUnit.KWH_PER_100KM, UnitPreset.METRIC.settings.electricEfficiency)
        assertEquals(ElectricEfficiencyUnit.KM_PER_KWH, UnitPreset.METRIC_KML.settings.electricEfficiency)
        assertEquals(ElectricEfficiencyUnit.MI_PER_KWH, UnitPreset.UK.settings.electricEfficiency)
        // Changing only the electric unit makes the settings custom, not one of the presets.
        assertNull(UnitPreset.matching(UnitSettings(electricEfficiency = ElectricEfficiencyUnit.KWH_PER_100MI)))
    }

    // ---- formatting ----

    @Test
    fun `electric amounts are kWh and never converted`() {
        val metric = Formatter(UnitPreset.METRIC.settings, CurrencySetting("USD"), Locale.US)
        assertEquals("42.7 kWh", metric.amountWithUnit(42.7, Powertrain.ELECTRIC))
        assertEquals("42.397 L", metric.amountWithUnit(11.2, Powertrain.GAS))
        assertEquals("$0.135", metric.unitPrice(0.135, Powertrain.ELECTRIC))
        assertEquals("$0.13", metric.unitPrice(0.13, Powertrain.ELECTRIC))
        assertEquals(0.135, metric.unitPriceValue(0.135, Powertrain.ELECTRIC), 1e-9)
        assertEquals("kWh", metric.energyUnit(Powertrain.ELECTRIC))
    }

    @Test
    fun `efficiency is shown in the unit for the powertrain`() {
        val us = Formatter(UnitSettings(), CurrencySetting("USD"), Locale.US)
        assertEquals("4.0 mi/kWh", us.efficiencyFull(4.0, Powertrain.ELECTRIC))
        assertEquals("31.7 MPG", us.efficiencyFull(31.7, Powertrain.GAS))
        assertEquals("—", us.efficiencyFull(null, Powertrain.ELECTRIC))
        val metric = Formatter(UnitPreset.METRIC.settings, CurrencySetting("USD"), Locale.US)
        assertEquals("15.5 kWh/100 km", metric.efficiencyFull(4.0, Powertrain.ELECTRIC))
        assertEquals("7.4 L/100 km", metric.efficiencyFull(31.7, Powertrain.GAS))
        assertTrue(us.efficiencyHigherIsBetter(Powertrain.ELECTRIC))
        assertFalse(metric.efficiencyHigherIsBetter(Powertrain.ELECTRIC))
    }

    @Test
    fun `an electric car and a gas car can be ranked on the same scale`() {
        val us = Formatter(UnitSettings(), CurrencySetting("USD"), Locale.US)
        assertEquals(134.8, us.efficiencyEquivalentOf(4.0, Powertrain.ELECTRIC)!!, 0.05)
        assertEquals(33.8, us.efficiencyEquivalentOf(33.8, Powertrain.GAS)!!, 1e-9)
        val metric = Formatter(UnitPreset.METRIC.settings, CurrencySetting("USD"), Locale.US)
        // 134.8 MPGe is about 1.75 L/100 km-equivalent; lower is better there.
        assertEquals(1.745, metric.efficiencyEquivalentOf(4.0, Powertrain.ELECTRIC)!!, 0.01)
    }

    @Test
    fun `an electric vehicle is labelled as one`() {
        assertEquals("Electric car", tesla.typeLabel)
        assertEquals("Electric SUV", tesla.copy(type = VehicleType.SUV).typeLabel)
        assertEquals("Electric motorcycle", tesla.copy(type = VehicleType.MOTORCYCLE).typeLabel)
        assertEquals("Car", honda.typeLabel)
    }

    // ---- the add form ----

    private fun form(volume: String = "42.7", price: String = "0.135", trip: String = "170") =
        AddForm(vehicleId = 5, date = LocalDate.of(2026, 10, 10), volume = volume, price = price, trip = trip)

    @Test
    fun `charging is saved in kWh with no conversion, even when liters are the fuel unit`() {
        val r = AddFormLogic.evaluate(form(), tesla, emptyList(), UnitPreset.METRIC.settings, DistanceMode.TRIP)
        assertTrue(r.errors.isEmpty())
        val f = r.fillUp!!
        assertEquals(42.7, f.gallons, 1e-9)
        assertEquals(0.135, f.pricePerGallon, 1e-9)
        assertEquals(5.76, r.total!!, 0.01)
        // 170 km is 105.6 miles on 42.7 kWh: 2.47 mi/kWh.
        assertEquals(2.47, r.mpg!!, 0.01)
    }

    @Test
    fun `the same numbers for a gas car are converted from liters`() {
        val r = AddFormLogic.evaluate(form().copy(vehicleId = 1), honda, emptyList(), UnitPreset.METRIC.settings, DistanceMode.TRIP)
        assertEquals(11.28, r.fillUp!!.gallons, 0.01)
    }

    @Test
    fun `an empty electric form asks for kWh`() {
        val r = AddFormLogic.evaluate(AddForm(vehicleId = 5), tesla, emptyList(), UnitSettings(), DistanceMode.TRIP)
        assertEquals("Enter the kWh added", r.errors[FormField.VOLUME])
    }

    // ---- outliers keep the two kinds apart ----

    @Test
    fun `electric fill-ups are never compared with gas ones`() {
        var id = 1L
        fun fill(v: Long, date: String, amount: Double, miles: Double) =
            FillUp(id = id++, vehicleId = v, date = date, gallons = amount, pricePerGallon = 1.0, tripMiles = miles)
        val gas = (1..8).map { fill(1, "2026-0$it-10", 11.0, 374.0) }
        val electric = (1..8).map { fill(5, "2026-0$it-12", 40.0, 150.0) }
        val vehicles = listOf(honda, tesla)
        // A small, inefficient charge is odd for the electric car even though 6 kWh is nothing like the gas fills.
        val odd = fill(5, "2026-09-02", 6.0, 10.0)
        val all = gas + electric + odd
        val hints = Outliers.checkAll(all, vehicles)
        assertNotNull(hints[odd.id])
        assertNull(hints[odd.id]!!.suggestedVehicleId)
        assertEquals(setOf(odd.id), hints.keys)
        assertEquals(electric.size + 1, Outliers.sameKind(all, vehicles, 5).size)
        assertEquals(gas.size, Outliers.sameKind(all, vehicles, 1).size)
    }
}
