package com.example.gastracker

import android.app.AlertDialog
import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.util.Log
import android.view.Menu
import android.view.MenuItem
import android.widget.Toast
import androidx.activity.result.contract.ActivityResultContracts
import androidx.appcompat.app.AppCompatActivity
import androidx.navigation.NavController
import androidx.navigation.findNavController
import androidx.navigation.fragment.NavHostFragment
import androidx.navigation.ui.AppBarConfiguration
import androidx.navigation.ui.navigateUp
import androidx.navigation.ui.setupActionBarWithNavController
import com.example.gastracker.databinding.ActivityMainBinding
import com.google.android.material.snackbar.Snackbar
import java.io.IOException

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
                navigateOnce(R.id.SettingsFragment)
                true
            }

            R.id.action_data -> {
                // User chooses the "Data" action.
                navigateOnce(R.id.EntriesFragment)
                true
            }

            R.id.action_view_stats -> {
                navigateOnce(R.id.StatsFragment)
                true
            }

            R.id.action_reset -> {
                // User chooses the "Reset" action.
                val builder = AlertDialog.Builder(this)
                builder.setTitle("Reset Data")
                builder.setMessage("Are you sure you want to delete all of your fill-ups? Your vehicle list is kept. This cannot be undone.")
                builder.setPositiveButton("Yes") { dialog, _ ->
                    dbHelper.reset()
                    refreshVisibleScreen()
                    Toast.makeText(this, "All fill-ups deleted", Toast.LENGTH_SHORT).show()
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
                val vehicles = dbHelper.getVehicleNames()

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

    /**
     * Goes to a screen by its destination id, from wherever the user is. Does nothing if they're already
     * there. (Going by the id, not a screen-specific action, works from every screen.)
     */
    private fun navigateOnce(destinationId: Int) {
        if (navController.currentDestination?.id != destinationId) {
            navController.navigate(destinationId)
        }
    }

    /** Re-reads data on the screen being shown, after something changed the database behind its back. */
    private fun refreshVisibleScreen() {
        val navHost = supportFragmentManager.findFragmentById(R.id.nav_host_fragment_content_main) as? NavHostFragment
        when (val screen = navHost?.childFragmentManager?.primaryNavigationFragment) {
            is EntriesFragment -> screen.reload()
            is StatsFragment -> screen.reload()
            is FirstFragment -> screen.reloadVehicles()
        }
    }

    private fun exportDataToCsv(uri: Uri) {
        val entries = dbHelper.getAllEntries()
        try {
            val outputStream = contentResolver.openOutputStream(uri) ?: throw IOException("Could not open $uri")
            outputStream.bufferedWriter().use { writer ->
                writer.write(FillUpCsv.HEADER)
                writer.write("\n")
                for (entry in entries) {
                    writer.write(FillUpCsv.toLine(entry))
                    writer.write("\n")
                }
            }
            Toast.makeText(this, "Exported ${entries.size} fill-ups", Toast.LENGTH_SHORT).show()
        } catch (e: IOException) {
            Log.e(TAG, "CSV export failed", e)
            Toast.makeText(this, "Export failed", Toast.LENGTH_LONG).show()
        }
    }

    private fun importDataFromCsv(uri: Uri) {
        val lines = try {
            contentResolver.openInputStream(uri)?.use { it.bufferedReader().readLines() }
        } catch (e: IOException) {
            Log.e(TAG, "CSV import failed", e)
            null
        } catch (e: SecurityException) {
            Log.e(TAG, "CSV import not permitted", e)
            null
        }
        if (lines == null) {
            Toast.makeText(this, "Couldn't read that file", Toast.LENGTH_LONG).show()
            return
        }

        val parsed = FillUpCsv.parse(lines)

        // Match vehicle names to the spelling already in the list, then skip rows we already have,
        // so importing the same file twice doesn't double up your history.
        val vehicleStorage = VehicleStorage(this)
        val incoming = parsed.entries.map { it.copy(vehicle = vehicleStorage.canonicalName(it.vehicle) ?: it.vehicle) }
        val (fresh, duplicates) = FillUpCsv.dropExisting(dbHelper.getAllEntries(), incoming)

        val inserted = dbHelper.insertAll(fresh)
        fresh.map { it.vehicle }.distinct().forEach { vehicleStorage.addVehicle(it) }
        refreshVisibleScreen()

        val skipped = listOfNotNull(
            if (duplicates > 0) "$duplicates duplicate(s)" else null,
            if (parsed.invalidRows > 0) "${parsed.invalidRows} invalid row(s)" else null
        )
        val message = "Imported $inserted fill-up(s)" +
                if (skipped.isEmpty()) "" else " (skipped ${skipped.joinToString(" and ")})"
        Toast.makeText(this, message, if (skipped.isEmpty()) Toast.LENGTH_SHORT else Toast.LENGTH_LONG).show()
    }

    private companion object {
        const val TAG = "MainActivity"
    }
}
