package com.example.gastracker

import android.app.AlertDialog
import android.os.Bundle
import android.text.InputType
import android.util.Log
import android.view.LayoutInflater
import android.view.View
import android.view.ViewGroup
import androidx.fragment.app.Fragment
import com.example.gastracker.databinding.FragmentFirstBinding
import android.app.DatePickerDialog
import android.widget.ArrayAdapter
import android.widget.EditText
import android.widget.Toast
import java.util.Calendar
import android.widget.Button
import android.widget.Spinner

/**
 * A simple [Fragment] subclass as the default destination in the navigation.
 */
class FirstFragment : Fragment() {
    // Initial binding
    private var _binding: FragmentFirstBinding? = null

    // Database object
    private lateinit var dbHelper: DatabaseHelper

    // User interaction objects
    private lateinit var dropVehicle: Spinner
    private lateinit var fillGallon: EditText
    private lateinit var fillMile: EditText
    private lateinit var fillPrice: EditText
    private lateinit var fillDate: EditText
    private lateinit var buttonSave: Button
    private lateinit var buttonAddVehicle: Button
    private lateinit var buttonRemoveVehicle: Button

    // Vehicle storage
    private lateinit var vehicleStorage: VehicleStorage
    private lateinit var spinnerAdapter: ArrayAdapter<String>

    // This property is only valid between onCreateView and
    // onDestroyView.
    private val binding get() = _binding!!

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
    }

    override fun onCreateView(
        inflater: LayoutInflater, container: ViewGroup?,
        savedInstanceState: Bundle?
    ): View {
        // Inflate the layout for this fragment
        _binding = FragmentFirstBinding.inflate(inflater, container, false)
        val view = binding.root

        dropVehicle = view.findViewById(R.id.vehicleSpinner)
        fillGallon = view.findViewById(R.id.fillGallon)
        fillMile = view.findViewById(R.id.fillMile)
        fillPrice = view.findViewById(R.id.fillPrice)
        fillDate = view.findViewById(R.id.fillDate)
        buttonSave = view.findViewById(R.id.buttonSave)
        buttonAddVehicle = view.findViewById(R.id.addVehicleButton)
        buttonRemoveVehicle = view.findViewById(R.id.removeVehicleButton)

        // Initialize database
        dbHelper = DatabaseHelper(requireContext())
        vehicleStorage = VehicleStorage(requireContext())

        // Initialize the Spinner
        val vehicles = vehicleStorage.getVehicles()
        spinnerAdapter = ArrayAdapter(requireContext(), android.R.layout.simple_spinner_item, vehicles)
        spinnerAdapter.setDropDownViewResource(android.R.layout.simple_spinner_dropdown_item)
        binding.vehicleSpinner.adapter = spinnerAdapter

        // Set a click listener on the date EditText to show DatePickerDialog
        fillDate.setOnClickListener {
            showDatePickerDialog()
        }

        // Set a click listener on the save button
        buttonSave.setOnClickListener {
            saveData()
        }

        // Set a click listener for vehicle storage methods
        buttonAddVehicle.setOnClickListener {// Show dialog to get new vehicle name and add it
            showAddVehicleDialog()
        }

        buttonRemoveVehicle.setOnClickListener {
            // Remove selected vehicle from spinner and storage
            removeSelectedVehicle()
        }

        return view
    }

    override fun onViewCreated(view: View, savedInstanceState: Bundle?) {
        super.onViewCreated(view, savedInstanceState)
    }

    private fun showDatePickerDialog() {
        val calendar = Calendar.getInstance()
        val year = calendar.get(Calendar.YEAR)
        val month = calendar.get(Calendar.MONTH)
        val day = calendar.get(Calendar.DAY_OF_MONTH)

        val datePickerDialog = DatePickerDialog(
            requireContext(),
            { _, selectedYear, selectedMonth, selectedDay ->
                // Display the selected date in the EditText
                fillDate.setText(getString(R.string.date_format, selectedYear, selectedMonth + 1, selectedDay))
                fillDate.error = null
            },
            year, month, day
        )
        datePickerDialog.show()
    }

    private fun saveData() {
        val vehicle = dropVehicle.selectedItem as? String
        if (vehicle == null) {
            Toast.makeText(requireContext(), "Add a vehicle first", Toast.LENGTH_SHORT).show()
            return
        }

        // Parse and range-check every field, flagging each bad one so the user sees all problems at once.
        // Miles may be 0 (e.g. a first fill-up with nothing to compare against); gallons may not.
        val gallon = InputRules.parseNumber(fillGallon.text.toString())?.takeIf { it > 0 }
        val mile = InputRules.parseNumber(fillMile.text.toString())?.takeIf { it >= 0 }
        val price = InputRules.parseNumber(fillPrice.text.toString())?.takeIf { it >= 0 }
        val date = fillDate.text.toString()

        fillGallon.error = if (gallon == null) "Enter gallons greater than 0" else null
        fillMile.error = if (mile == null) "Enter miles driven (0 or more)" else null
        fillPrice.error = if (price == null) "Enter a price (0 or more)" else null
        fillDate.error = if (date.isEmpty()) "Pick a date" else null

        if (gallon == null || mile == null || price == null || date.isEmpty()) {
            Toast.makeText(requireContext(), "Please fix the highlighted fields", Toast.LENGTH_SHORT).show()
            return
        }

        val saved = dbHelper.insertContent(vehicle, gallon, mile, price, date)
        Log.d("FirstFragment", "Fill up saved: $saved")
        if (saved) {
            Toast.makeText(requireContext(), "Data saved successfully", Toast.LENGTH_SHORT).show()

            // Show mileage on screen (a 0-mile fill-up has none)
            binding.textMPG.text = if (mile > 0) {
                getString(R.string.mpg_format, mile / gallon)
            } else {
                getString(R.string.mpg_none)
            }

            // Clear the EditText fields
            fillGallon.text.clear()
            fillMile.text.clear()
            fillPrice.text.clear()
            fillDate.text.clear()
        } else {
            Toast.makeText(requireContext(), "Error saving data", Toast.LENGTH_SHORT).show()
        }
    }

    /** Refreshes the spinner from storage, keeping [select] (or else the current choice) selected. */
    fun reloadVehicles(select: String? = null) {
        val keep = select ?: (dropVehicle.selectedItem as? String)
        spinnerAdapter.clear()
        spinnerAdapter.addAll(vehicleStorage.getVehicles())
        val index = spinnerAdapter.getPosition(keep)
        if (index >= 0) dropVehicle.setSelection(index)
    }

    private fun showAddVehicleDialog() {
        val builder = AlertDialog.Builder(requireContext())
        builder.setTitle("Add Vehicle")

        val input = EditText(requireContext())
        input.hint = "Vehicle name"
        input.inputType = InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_FLAG_CAP_WORDS
        input.setSingleLine()
        builder.setView(input)

        builder.setPositiveButton("OK") { _, _ ->
            addVehicle(input.text.toString())
        }
        builder.setNegativeButton("Cancel") { dialog, _ -> dialog.cancel() }
        builder.show()
    }

    private fun addVehicle(rawName: String) {
        val name = InputRules.cleanVehicleName(rawName)
        if (name.isEmpty()) {
            Toast.makeText(requireContext(), "Enter a vehicle name", Toast.LENGTH_SHORT).show()
        } else if (!vehicleStorage.addVehicle(name)) {
            Toast.makeText(requireContext(), "\"$name\" is already in your list", Toast.LENGTH_SHORT).show()
        } else {
            reloadVehicles(select = name)
        }
    }

    private fun removeSelectedVehicle() {
        val selectedVehicle = dropVehicle.selectedItem as? String
        if (selectedVehicle == null) {
            Toast.makeText(requireContext(), "No vehicle to remove", Toast.LENGTH_SHORT).show()
            return
        }

        val builder = AlertDialog.Builder(requireContext())
        builder.setTitle("Remove Vehicle")
        builder.setMessage("Remove \"$selectedVehicle\" from your vehicle list? Its fill-ups stay in your history.")

        builder.setPositiveButton("Yes") { _, _ ->
            vehicleStorage.removeVehicle(selectedVehicle)
            reloadVehicles()
        }
        builder.setNegativeButton("No") { dialog, _ -> dialog.cancel() }
        builder.show()
    }

    override fun onDestroyView() {
        super.onDestroyView()
        _binding = null
    }
}
