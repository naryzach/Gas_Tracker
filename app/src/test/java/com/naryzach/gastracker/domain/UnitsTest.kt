package com.naryzach.gastracker.domain

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test
import java.util.Locale

class UnitsTest {

    @Test
    fun `a typical fill-up converts to metric the way the mockups show`() {
        assertEquals(42.4, Units.volumeOf(11.2, VolumeUnit.LITER), 0.05)
        assertEquals(571.16, Units.distanceOf(354.9, DistanceUnit.KILOMETERS), 0.01)
        assertEquals(31.7, Units.efficiency(354.9, 11.2, EfficiencyUnit.MPG_US)!!, 0.05)
        assertEquals(7.4, Units.efficiency(354.9, 11.2, EfficiencyUnit.L_PER_100KM)!!, 0.05)
        assertEquals(13.5, Units.efficiency(354.9, 11.2, EfficiencyUnit.KM_PER_L)!!, 0.05)
    }

    @Test
    fun `imperial mpg is about 20 percent higher than US mpg`() {
        val us = Units.efficiency(300.0, 10.0, EfficiencyUnit.MPG_US)!!
        val imp = Units.efficiency(300.0, 10.0, EfficiencyUnit.MPG_IMPERIAL)!!
        assertEquals(1.2009, imp / us, 0.001)
    }

    @Test
    fun `converting to display units and back gives the original value`() {
        for (unit in VolumeUnit.entries) {
            assertEquals(11.2, Units.gallonsOf(Units.volumeOf(11.2, unit), unit), 1e-9)
            assertEquals(5.39, Units.pricePerGallonOf(Units.priceOf(5.39, unit), unit), 1e-9)
        }
        for (unit in DistanceUnit.entries) {
            assertEquals(354.9, Units.milesOf(Units.distanceOf(354.9, unit), unit), 1e-9)
        }
    }

    @Test
    fun `efficiency is null when there is nothing to divide by`() {
        assertNull(Units.efficiency(0.0, 10.0, EfficiencyUnit.MPG_US))
        assertNull(Units.efficiency(100.0, 0.0, EfficiencyUnit.L_PER_100KM))
    }

    @Test
    fun `price per liter is lower than price per gallon`() {
        assertEquals(1.424, Units.priceOf(5.39, VolumeUnit.LITER), 0.001)
    }

    @Test
    fun `presets are found from their settings`() {
        assertEquals(UnitPreset.METRIC, UnitPreset.matching(UnitPreset.METRIC.settings))
        assertNull(UnitPreset.matching(UnitSettings(DistanceUnit.KILOMETERS, VolumeUnit.US_GALLON, EfficiencyUnit.MPG_US)))
    }

    @Test
    fun `formatter writes US values`() {
        val f = Formatter(UnitSettings(), CurrencySetting("USD"), Locale.US)
        assertEquals("$60.37", f.money(60.368))
        assertEquals("$5.39", f.price(5.39))
        assertEquals("$3.999", f.price(3.999))
        assertEquals("11.2 gal", f.volumeWithUnit(11.2))
        assertEquals("354.9 mi", f.distanceWithUnit(354.9))
        assertEquals("31.7 MPG", f.efficiencyWithUnit(354.9, 11.2))
        assertEquals("$0.126", f.costPerDistance(0.1264))
    }

    @Test
    fun `formatter writes metric values and euros`() {
        val f = Formatter(UnitPreset.METRIC.settings, CurrencySetting("EUR"), Locale.US)
        assertEquals("€63.18", f.money(63.176))
        assertEquals("42.397 L", f.volumeWithUnit(11.2))
        assertEquals("571.2 km", f.distanceWithUnit(354.9))
        assertEquals("7.4 L/100 km", f.efficiencyWithUnit(354.9, 11.2))
    }

    @Test
    fun `formatter shows a dash when efficiency is unknown`() {
        assertEquals("—", Formatter().efficiencyWithUnit(0.0, 5.0))
    }
}
