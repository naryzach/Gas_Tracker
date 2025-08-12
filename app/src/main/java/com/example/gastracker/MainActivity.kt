package com.example.gastracker

import android.app.AlertDialog
import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.view.Menu
import android.view.MenuItem
import android.widget.Toast
import androidx.activity.result.contract.ActivityResultContracts
import androidx.appcompat.app.AppCompatActivity
import androidx.navigation.NavController
import androidx.navigation.findNavController
import androidx.navigation.ui.AppBarConfiguration
import androidx.navigation.ui.navigateUp
import androidx.navigation.ui.setupActionBarWithNavController
import com.example.gastracker.databinding.ActivityMainBinding
import com.google.android.material.snackbar.Snackbar

class MainActivity : AppCompatActivity() {

    private lateinit var appBarConfiguration: AppBarConfiguration
    private lateinit var binding: ActivityMainBinding
    private lateinit var navController: NavController

    // Database object
    private lateinit var dbHelper: DatabaseHelper

    // Import/Export managers
    private val exportLauncher = registerForActivityResult(ActivityResultContracts.CreateDocument("text/csv")) { uri ->
        uri?.let { exportDataToCsv(it) }
    }
    private val importLauncher = registerForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
        uri?.let { importDataFromCsv(it) }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)

        binding = ActivityMainBinding.inflate(layoutInflater)
        setContentView(binding.root)

        setSupportActionBar(binding.toolbar)

        navController = findNavController(R.id.nav_host_fragment_content_main)
        appBarConfiguration = AppBarConfiguration(navController.graph)
        setupActionBarWithNavController(navController, appBarConfiguration)

        dbHelper = DatabaseHelper(this)

        binding.fab.setOnClickListener { view ->
            Snackbar.make(view, "Things coming soon", Snackbar.LENGTH_LONG)
                .setAction("Action", null)
                .setAnchorView(R.id.fab).show()
        }
    }

    override fun onCreateOptionsMenu(menu: Menu): Boolean {
        // Inflate the menu; this adds items to the action bar if it is present.
        menuInflater.inflate(R.menu.menu_main, menu)
        return true
    }

    override fun onOptionsItemSelected(item: MenuItem): Boolean {
        return when (item.itemId) {
            R.id.action_settings -> {
                navController.navigate(R.id.SettingsFragment)
                true
            }

            R.id.action_data -> {
                // User chooses the "Data" action.
                navController.navigate(R.id.action_FirstFragment_to_EntriesFragment)
                true
            }

            R.id.action_reset -> {
                // User chooses the "Reset" action.
                val builder = AlertDialog.Builder(this)
                builder.setTitle("Reset Data")
                builder.setMessage("Are you sure you want to reset all of your data? This cannot be undone.")
                builder.setPositiveButton("Yes") { dialog, _ ->
                    dbHelper = DatabaseHelper(this)
                    dbHelper.reset()
                    dialog.dismiss()
                }
                builder.setNegativeButton("No") { dialog, _ ->
                    dialog.dismiss()
                }
                val dialog = builder.create()
                dialog.show()
                true
            }

            R.id.action_export -> {
                exportLauncher.launch("gas_data.csv")
                true
            }
            R.id.action_import -> {
                importLauncher.launch(arrayOf("text/*"))
                true
            }
            R.id.action_view_graph -> {
                val vehicles = dbHelper.getAllEntries()
                    .map { it.vehicle }
                    .distinct()

                if (vehicles.isEmpty()) {
                    Toast.makeText(this, "No vehicles found. Add some data first.", Toast.LENGTH_SHORT).show()
                    return true
                }

                val builder = AlertDialog.Builder(this)
                builder.setTitle("Select Vehicle")
                builder.setItems(vehicles.toTypedArray()) { _, which ->
                    val selectedVehicleName = vehicles[which]
                    val intent = Intent(this, MileageGraphActivity::class.java)
                    intent.putExtra("selectedVehicle", selectedVehicleName)
                    startActivity(intent)
                }
                builder.show()
                true
            }

            else -> {
                // The user's action isn't recognized.
                // Invoke the superclass to handle it.
                super.onOptionsItemSelected(item)
            }
        }
    }

    override fun onSupportNavigateUp(): Boolean {
        val navController = findNavController(R.id.nav_host_fragment_content_main)
        return navController.navigateUp(appBarConfiguration)
                || super.onSupportNavigateUp()
    }

    // User functions
    private fun exportDataToCsv(uri: Uri) {
        val entries = dbHelper.getAllEntries()
        contentResolver.openOutputStream(uri)?.use { outputStream ->
            outputStream.writer().use { writer ->
                writer.appendLine("vehicle,gallons,miles,price,date")
                for (entry in entries) {
                    writer.appendLine("${entry.vehicle},${entry.gallons},${entry.miles},${entry.price},${entry.date}")
                }
            }
        }
        Toast.makeText(this, "Data exported", Toast.LENGTH_SHORT).show()
    }

    private fun importDataFromCsv(uri: Uri) {
        contentResolver.openInputStream(uri)?.use { inputStream ->
            inputStream.bufferedReader().useLines { lines ->
                lines.drop(1).forEach { line ->
                    val parts = line.split(",")
                    if (parts.size == 5) {
                        val vehicle = parts[0]
                        val gallons = parts[1].toDoubleOrNull() ?: return@forEach
                        val miles = parts[2].toDoubleOrNull() ?: return@forEach
                        val price = parts[3].toDoubleOrNull() ?: return@forEach
                        val date = parts[4]
                        dbHelper.insertContent(vehicle, gallons, miles, price, date)
                    }
                }
            }
        }
        Toast.makeText(this, "Data imported", Toast.LENGTH_SHORT).show()
    }
}