package com.naryzach.gastracker.domain

/** The two choices offered when logging a fill-up besides the amounts. */
enum class OptionKind(val key: String) {
    /** Regular, Premium... or Home, Level 2... */
    GRADE("grade"),

    /** Octane for gas, charging speed for electric. */
    RATING("rating"),
}

/**
 * The chips offered under "More details": fuel grades and octane numbers for gas, charger types and charging speeds
 * for electric. Places differ (91 or 95, 7 kW or 11 kW, "Supercharger" or "CCS"), so every list can be edited. Only
 * lists that have been changed are stored; an untouched one follows the app's defaults.
 */
data class ChoiceLists(private val custom: Map<String, List<String>> = emptyMap()) {
    /** The options to offer for [power]'s [kind], in order. */
    fun of(power: Powertrain, kind: OptionKind): List<String> = custom[key(power, kind)] ?: defaults(power, kind)

    fun isCustom(power: Powertrain, kind: OptionKind): Boolean = custom.containsKey(key(power, kind))

    /** Adds [text] to the end; ignored when it is blank, already there (ignoring case) or the list is full. */
    fun added(power: Powertrain, kind: OptionKind, text: String): ChoiceLists {
        val item = clean(text) ?: return this
        val now = of(power, kind)
        if (now.size >= MAX_ITEMS || now.any { it.equals(item, ignoreCase = true) }) return this
        return ChoiceLists(custom + (key(power, kind) to now + item))
    }

    fun removed(power: Powertrain, kind: OptionKind, item: String): ChoiceLists {
        val now = of(power, kind)
        val next = now.filterNot { it.equals(item, ignoreCase = true) }
        return if (next.size == now.size) this else ChoiceLists(custom + (key(power, kind) to next))
    }

    /** Back to the app's own list. */
    fun reset(power: Powertrain, kind: OptionKind): ChoiceLists = ChoiceLists(custom - key(power, kind))

    /** Only the lists that were changed, for saving. */
    fun customLists(): Map<String, List<String>> = custom

    companion object {
        const val MAX_ITEMS = 24
        const val MAX_LENGTH = 24

        fun key(power: Powertrain, kind: OptionKind) = power.key + "." + kind.key

        val allKeys: List<Pair<Powertrain, OptionKind>> = Powertrain.entries.flatMap { p -> OptionKind.entries.map { k -> p to k } }

        fun defaults(power: Powertrain, kind: OptionKind): List<String> = when (kind) {
            OptionKind.GRADE -> power.defaultGrades
            OptionKind.RATING -> power.defaultRatings
        }

        /** Tidy text for a choice: single spaces, not too long, null when nothing is left. */
        fun clean(text: String): String? = text.trim().replace(Regex("\\s+"), " ").take(MAX_LENGTH).trim().ifEmpty { null }

        /** [options], plus [selected] at the end when missing, so a value used in an older entry still shows as chosen. */
        fun withSelected(options: List<String>, selected: String?): List<String> =
            if (selected.isNullOrBlank() || options.any { it.equals(selected, ignoreCase = true) }) options else options + selected

        /** Rebuilds the lists from what was saved, dropping anything unrecognised. */
        fun fromSaved(saved: Map<String, List<String>>): ChoiceLists {
            val valid = allKeys.map { (p, k) -> key(p, k) }.toSet()
            return ChoiceLists(
                saved.filterKeys { it in valid }
                    .mapValues { (_, items) -> items.mapNotNull { clean(it) }.distinctBy { it.lowercase() }.take(MAX_ITEMS) },
            )
        }
    }
}
