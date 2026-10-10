package com.example.gastracker

import android.view.LayoutInflater
import android.view.View
import android.view.ViewGroup
import android.widget.TextView
import androidx.recyclerview.widget.RecyclerView

class EntriesAdapter(private var entries: List<FillUp>, private val onEntryClickListener: OnEntryClickListener) : RecyclerView.Adapter<EntriesAdapter.EntryViewHolder>() {
    // ViewHolder class to hold item views
    class EntryViewHolder(view: View) : RecyclerView.ViewHolder(view) {
        val vehicleSpinnerView: TextView = view.findViewById(R.id.vehicleSpinner)
        val gallonTextView: TextView = view.findViewById(R.id.fillGallon)
        val mileTextView: TextView = view.findViewById(R.id.fillMile)
        val priceTextView: TextView = view.findViewById(R.id.fillPrice)
        val dateTextView: TextView = view.findViewById(R.id.fillDate)
    }

    interface OnEntryClickListener {
        fun onEntryClick(entry: FillUp)
    }

    // Inflates the item layout and returns a ViewHolder
    override fun onCreateViewHolder(parent: ViewGroup, viewType: Int): EntryViewHolder {
        val view = LayoutInflater.from(parent.context)
            .inflate(R.layout.item_entry, parent, false)
        return EntryViewHolder(view)
    }

    // Binds data to the item views
    override fun onBindViewHolder(holder: EntryViewHolder, position: Int) {
        val entry = entries[position]
        holder.vehicleSpinnerView.text = buildString {
            append("Vehicle: ")
            append(entry.vehicle)
        }
        holder.gallonTextView.text = buildString {
            append("Gallons: ")
            append(entry.gallons.toString())
        }
        holder.mileTextView.text = buildString {
            append("Miles: ")
            append(entry.miles.toString())
        }
        holder.priceTextView.text = buildString {
            append("Price: $")
            append(entry.price.toString())
        }
        holder.dateTextView.text = buildString {
            append("Date: ")
            append(entry.date)
        }

        holder.itemView.setOnClickListener {
            onEntryClickListener.onEntryClick(entry)
        }
    }

    // Returns the total count of items in the list
    override fun getItemCount(): Int {
        return entries.size
    }

    // Swaps in a fresh list (e.g. after a delete or import) and redraws
    fun setEntries(newEntries: List<FillUp>) {
        entries = newEntries
        notifyDataSetChanged()
    }
}