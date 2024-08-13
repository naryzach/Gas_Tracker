package com.example.gastracker

import android.app.AlertDialog
import android.os.Bundle
import android.util.Log
import android.view.LayoutInflater
import android.view.View
import android.view.ViewGroup
import androidx.fragment.app.Fragment
import com.example.gastracker.databinding.FragmentFirstBinding
import com.google.android.material.snackbar.Snackbar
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
            },
            year, month, day
        )
        datePickerDialog.show()
    }

    private fun saveData() {
        // Get the input values
        val vehicle = dropVehicle.selectedItem.toString()
        val galStr = fillGallon.text.toString()
        val mileStr = fillMile.text.toString()
        val priceStr = fillPrice.text.toString()
        val date = fillDate.text.toString()

        // Check if any field is empty
        if (galStr.isEmpty() || mileStr.isEmpty() || priceStr.isEmpty() || date.isEmpty()) {
            Toast.makeText(requireContext(), "Please fill in all fields", Toast.LENGTH_SHORT).show()
            return
        }

        // Convert numerical data
        val gallon : Double = galStr.toDouble()
        val mile : Double = mileStr.toDouble()
        val price : Double = priceStr.toDouble()

        // Get mileage
        val mpg : Double = if (mile == 0.0) {
            Double.POSITIVE_INFINITY
        } else {
            mile/gallon
        }

        // Show mileage on screen
        binding.textMPG.text = mpg.toString()

        // SQL Logging
        // Insert a user
        val newUserId = dbHelper.insertContent(vehicle, gallon, mile, price, date)
        Log.d("FirstFragment", "New user fill up recorded with ID: $newUserId")
        if (newUserId) {
            Toast.makeText(requireContext(), "Data saved successfully", Toast.LENGTH_SHORT).show()

            // Clear the EditText fields
            fillGallon.text.clear()
            fillMile.text.clear()
            fillPrice.text.clear()
            fillDate.text.clear()
        } else {
            Toast.makeText(requireContext(), "Error saving data", Toast.LENGTH_SHORT).show()
        }
    }

    private fun showAddVehicleDialog() {
        val builder = AlertDialog.Builder(context)
        builder.setTitle("Add Vehicle")

        val input = EditText(context)
        builder.setView(input)

        builder.setPositiveButton("OK") { dialog, _ ->
            val newVehicle = input.text.toString()
            addVehicle(newVehicle)
        }
        builder.setNegativeButton("Cancel") { dialog, _ -> dialog.cancel() }
        builder.show()
    }

    private fun addVehicle(newVehicle: String) {
        val vehicles = vehicleStorage.getVehicles()
        vehicles.add(newVehicle)
        vehicleStorage.saveVehicles(vehicles)
        spinnerAdapter.clear()
        spinnerAdapter.addAll(vehicleStorage.getVehicles())
    }

    private fun removeSelectedVehicle() {
        val builder = AlertDialog.Builder(context)
        builder.setTitle("Remove Vehicle")

        builder.setPositiveButton("Yes") { dialog, _ ->
            val selectedVehicle = dropVehicle.selectedItem.toString()
            val vehicles = vehicleStorage.getVehicles()
            vehicles.remove(selectedVehicle)
            vehicleStorage.saveVehicles(vehicles)
            spinnerAdapter.clear()
            spinnerAdapter.addAll(vehicleStorage.getVehicles())
        }
        builder.setNegativeButton("No") { dialog, _ -> dialog.cancel() }
        builder.show()
    }

    override fun onDestroyView() {
        super.onDestroyView()
        _binding = null
    }
}