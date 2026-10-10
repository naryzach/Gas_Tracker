package com.example.gastracker

import android.os.Bundle
import android.view.LayoutInflater
import android.view.View
import android.view.ViewGroup
import android.widget.AdapterView
import android.widget.ArrayAdapter
import androidx.fragment.app.Fragment
import com.example.gastracker.databinding.FragmentStatsBinding
import com.example.gastracker.databinding.ItemStatBinding

/**
 * Summary statistics for all vehicles together, or for one vehicle chosen from the spinner.
 */
class StatsFragment : Fragment() {

    private var _binding: FragmentStatsBinding? = null

    // This property is only valid between onCreateView and
    // onDestroyView.
    private val binding get() = _binding!!

    private lateinit var dbHelper: DatabaseHelper
    private lateinit var spinnerAdapter: ArrayAdapter<String>

    private var entries: List<FillUp> = emptyList()
    private var vehicleChoices: List<String> = emptyList() // spinner position 0 is "All vehicles"

    override fun onCreateView(
        inflater: LayoutInflater, container: ViewGroup?,
        savedInstanceState: Bundle?
    ): View {
        _binding = FragmentStatsBinding.inflate(inflater, container, false)

        dbHelper = DatabaseHelper(requireContext())
        spinnerAdapter = ArrayAdapter(requireContext(), android.R.layout.simple_spinner_item, mutableListOf<String>())
        spinnerAdapter.setDropDownViewResource(android.R.layout.simple_spinner_dropdown_item)
        binding.statsVehicleSpinner.adapter = spinnerAdapter
        binding.statsVehicleSpinner.onItemSelectedListener = object : AdapterView.OnItemSelectedListener {
            override fun onItemSelected(parent: AdapterView<*>?, view: View?, position: Int, id: Long) {
                showStats()
            }

            override fun onNothingSelected(parent: AdapterView<*>?) {}
        }

        reload()
        return binding.root
    }

    /** The vehicle picked in the spinner, or null for "All vehicles". */
    private fun selectedVehicle(): String? =
        _binding?.statsVehicleSpinner?.selectedItemPosition?.let { vehicleChoices.getOrNull(it - 1) }

    /** Re-reads the fill-ups from the database and redraws, keeping the chosen vehicle if it still exists. */
    fun reload() {
        val b = _binding ?: return
        val previous = selectedVehicle()

        entries = dbHelper.getAllEntries()
        vehicleChoices = entries.map { it.vehicle }.distinct()

        val hasData = entries.isNotEmpty()
        b.statsEmpty.visibility = if (hasData) View.GONE else View.VISIBLE
        b.statsVehicleSpinner.visibility = if (hasData) View.VISIBLE else View.GONE
        b.statsContainer.visibility = if (hasData) View.VISIBLE else View.GONE

        spinnerAdapter.clear()
        spinnerAdapter.add(getString(R.string.stats_all_vehicles))
        spinnerAdapter.addAll(vehicleChoices)
        val keep = vehicleChoices.indexOf(previous) + 1 // 0 ("All vehicles") when previous is null or gone
        b.statsVehicleSpinner.setSelection(keep)

        showStats()
    }

    private fun showStats() {
        val b = _binding ?: return
        val vehicle = selectedVehicle()
        val shown = if (vehicle == null) entries else entries.filter { it.vehicle == vehicle }

        b.statsContainer.removeAllViews()
        for ((label, value) in StatsFormatter.rows(FillUpStats.of(shown))) {
            val row = ItemStatBinding.inflate(layoutInflater, b.statsContainer, false)
            row.statLabel.text = label
            row.statValue.text = value
            b.statsContainer.addView(row.root)
        }
    }

    override fun onDestroyView() {
        super.onDestroyView()
        _binding = null
    }
}
