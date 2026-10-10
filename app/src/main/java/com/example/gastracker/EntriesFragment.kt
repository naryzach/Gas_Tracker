package com.example.gastracker

import android.app.AlertDialog
import android.os.Bundle
import androidx.fragment.app.Fragment
import android.view.LayoutInflater
import android.view.View
import android.view.ViewGroup
import android.widget.Toast
import androidx.recyclerview.widget.LinearLayoutManager
import com.example.gastracker.databinding.FragmentEntriesBinding

/**
 * A simple [Fragment] subclass as the second destination in the navigation.
 */
class EntriesFragment : Fragment() {

    private var _binding: FragmentEntriesBinding? = null

    // This property is only valid between onCreateView and
    // onDestroyView.
    private val binding get() = _binding!!

    private lateinit var dbHelper: DatabaseHelper
    private lateinit var adapter: EntriesAdapter

    override fun onCreateView(
        inflater: LayoutInflater, container: ViewGroup?,
        savedInstanceState: Bundle?
    ): View {
        _binding = FragmentEntriesBinding.inflate(inflater, container, false)

        dbHelper = DatabaseHelper(requireContext())
        adapter = EntriesAdapter(emptyList(), object : EntriesAdapter.OnEntryClickListener {
            override fun onEntryClick(entry: FillUp) {
                showConfirmationDialog(entry)
            }
        })
        binding.recyclerView.layoutManager = LinearLayoutManager(requireContext())
        binding.recyclerView.adapter = adapter

        reload()
        return binding.root
    }

    /** Re-reads the fill-ups from the database, newest first. */
    fun reload() {
        val b = _binding ?: return
        val entries = dbHelper.getAllEntries().asReversed()
        adapter.setEntries(entries)
        b.emptyState.visibility = if (entries.isEmpty()) View.VISIBLE else View.GONE
    }

    private fun showConfirmationDialog(entry: FillUp) {
        val builder = AlertDialog.Builder(requireContext())
        builder.setTitle("Delete Entry")
        builder.setMessage("Delete the ${entry.vehicle} fill-up from ${entry.date}?")
        builder.setPositiveButton("Yes") { dialog, _ ->
            dbHelper.deleteEntry(entry.id)
            reload()
            Toast.makeText(requireContext(), "Entry deleted", Toast.LENGTH_SHORT).show()
            dialog.dismiss()
        }
        builder.setNegativeButton("No") { dialog, _ ->
            dialog.dismiss()
        }
        builder.create().show()
    }

    override fun onDestroyView() {
        super.onDestroyView()
        _binding = null
    }
}
