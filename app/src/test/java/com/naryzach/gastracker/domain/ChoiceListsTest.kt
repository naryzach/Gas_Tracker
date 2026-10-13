package com.naryzach.gastracker.domain

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Test

class ChoiceListsTest {
    private val gas = Powertrain.GAS
    private val ev = Powertrain.ELECTRIC

    @Test
    fun `untouched lists follow the defaults`() {
        val c = ChoiceLists()
        assertEquals(listOf("Regular", "Midgrade", "Premium", "Diesel"), c.of(gas, OptionKind.GRADE))
        assertEquals(listOf("87", "89", "91", "93"), c.of(gas, OptionKind.RATING))
        assertEquals(listOf("Home", "Level 2", "DC fast"), c.of(ev, OptionKind.GRADE))
        assertEquals("7 kW", c.of(ev, OptionKind.RATING).first())
        assertFalse(c.isCustom(gas, OptionKind.GRADE))
    }

    @Test
    fun `a choice can be added and is kept at the end`() {
        val c = ChoiceLists().added(gas, OptionKind.RATING, " 95 ").added(gas, OptionKind.RATING, "98   RON")
        assertEquals(listOf("87", "89", "91", "93", "95", "98 RON"), c.of(gas, OptionKind.RATING))
        assertTrue(c.isCustom(gas, OptionKind.RATING))
        // Other lists are untouched.
        assertFalse(c.isCustom(gas, OptionKind.GRADE))
        assertFalse(c.isCustom(ev, OptionKind.RATING))
    }

    @Test
    fun `blank and duplicate choices are ignored, ignoring case`() {
        val c = ChoiceLists()
        assertSame(c, c.added(gas, OptionKind.GRADE, "   "))
        assertSame(c, c.added(gas, OptionKind.GRADE, "premium"))
        assertSame(c, c.added(ev, OptionKind.GRADE, "dc FAST"))
    }

    @Test
    fun `long text is shortened and a list has a limit`() {
        val long = "x".repeat(60)
        assertEquals(ChoiceLists.MAX_LENGTH, ChoiceLists.clean(long)!!.length)
        var c = ChoiceLists().reset(gas, OptionKind.GRADE)
        repeat(40) { c = c.added(gas, OptionKind.GRADE, "Grade $it") }
        assertEquals(ChoiceLists.MAX_ITEMS, c.of(gas, OptionKind.GRADE).size)
    }

    @Test
    fun `a choice can be removed, even a default one, and the list can be reset`() {
        var c = ChoiceLists().removed(gas, OptionKind.GRADE, "diesel")
        assertEquals(listOf("Regular", "Midgrade", "Premium"), c.of(gas, OptionKind.GRADE))
        c = c.removed(gas, OptionKind.GRADE, "Regular").removed(gas, OptionKind.GRADE, "Midgrade").removed(gas, OptionKind.GRADE, "Premium")
        assertEquals(emptyList<String>(), c.of(gas, OptionKind.GRADE)) // an emptied list stays empty, it does not snap back
        c = c.reset(gas, OptionKind.GRADE)
        assertEquals(gas.defaultGrades, c.of(gas, OptionKind.GRADE))
        assertFalse(c.isCustom(gas, OptionKind.GRADE))
    }

    @Test
    fun `removing something that is not there changes nothing`() {
        val c = ChoiceLists()
        assertSame(c, c.removed(gas, OptionKind.GRADE, "Super"))
    }

    @Test
    fun `a value from an older entry still shows when it is no longer offered`() {
        val options = listOf("Regular", "Premium")
        assertEquals(options, ChoiceLists.withSelected(options, null))
        assertEquals(options, ChoiceLists.withSelected(options, "premium"))
        assertEquals(options + "E85", ChoiceLists.withSelected(options, "E85"))
    }

    @Test
    fun `saved lists are restored and nonsense is dropped`() {
        val saved = mapOf(
            "gas.rating" to listOf("95", " 98 ", "95", ""),
            "electric.grade" to listOf("Supercharger"),
            "boat.grade" to listOf("Unleaded"),
            "gas.size" to listOf("Big"),
        )
        val c = ChoiceLists.fromSaved(saved)
        assertEquals(listOf("95", "98"), c.of(gas, OptionKind.RATING))
        assertEquals(listOf("Supercharger"), c.of(ev, OptionKind.GRADE))
        assertEquals(setOf("gas.rating", "electric.grade"), c.customLists().keys)
        assertEquals(c, ChoiceLists.fromSaved(c.customLists()))
    }
}
