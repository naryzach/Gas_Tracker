package com.example.gastracker

import android.os.Bundle
import android.widget.TextView
import androidx.appcompat.app.AppCompatActivity
import com.github.mikephil.charting.charts.LineChart
import com.github.mikephil.charting.components.XAxis
import com.github.mikephil.charting.data.Entry
import com.github.mikephil.charting.data.LineData
import com.github.mikephil.charting.data.LineDataSet
import com.github.mikephil.charting.formatter.IndexAxisValueFormatter

class MileageGraphActivity : AppCompatActivity() {

    private lateinit var dbHelper: DatabaseHelper
    private lateinit var lineChart: LineChart

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContentView(R.layout.activity_mileage_graph)

        val selectedVehicle = intent.getStringExtra("selectedVehicle")
        if (selectedVehicle == null) {
            finish()
            return
        }

        dbHelper = DatabaseHelper(this)
        lineChart = findViewById(R.id.lineChart)
        lineChart.setNoDataText(getString(R.string.graph_no_data))

        findViewById<TextView>(R.id.graphTitle).text = "Mileage Over Time - $selectedVehicle"

        val mileageData = dbHelper.getMileageDataForVehicle(selectedVehicle)
        // With no points, leave the chart without data so it shows the "no data" message.
        if (mileageData.isNotEmpty()) {
            setupGraph(mileageData, selectedVehicle)
        }
    }

    private fun setupGraph(mileageData: List<Pair<String, Float>>, vehicleName: String) {
        val entries = mileageData.mapIndexed { index, pair ->
            Entry(index.toFloat(), pair.second)
        }

        val dataSet = LineDataSet(entries, "$vehicleName MPG Over Time").apply {
            setDrawCircles(true)
            setDrawValues(true)
            lineWidth = 2f
            circleRadius = 4f
            valueTextSize = 10f
        }

        val lineData = LineData(dataSet)
        lineChart.data = lineData

        // X-axis labels
        val labels = mileageData.map { it.first }
        val xAxis = lineChart.xAxis
        xAxis.valueFormatter = IndexAxisValueFormatter(labels)
        xAxis.position = XAxis.XAxisPosition.BOTTOM
        xAxis.granularity = 1f
        xAxis.setDrawGridLines(false)

        lineChart.axisRight.isEnabled = false
        lineChart.description.isEnabled = false
        lineChart.invalidate()
    }
}
