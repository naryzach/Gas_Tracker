package com.example.gastracker

import android.app.AlertDialog
import android.os.Bundle
import androidx.fragment.app.Fragment
import android.view.LayoutInflater
import android.view.View
import android.view.ViewGroup
import android.widget.Toast
import androidx.navigation.fragment.findNavController
import androidx.recyclerview.widget.LinearLayoutManager
import androidx.recyclerview.widget.RecyclerView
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
    private lateinit var recyclerView: RecyclerView
    private lateinit var adapter: EntriesAdapter

    override fun onCreateView(
        inflater: LayoutInflater, container: ViewGroup?,
        savedInstanceState: Bundle?
    ): View {
        _binding = FragmentEntriesBinding.inflate(inflater, container, false)
        val view = binding.root

        recyclerView = view.findViewById(R.id.recyclerView)
        recyclerView.layoutManager = LinearLayoutManager(requireContext())

        dbHelper = DatabaseHelper(requireContext())
        val entries = dbHelper.getAllEntries() // Implement this method in DatabaseHelper

        if (entries.isNotEmpty()) {
            adapter = EntriesAdapter(entries, object : EntriesAdapter.OnEntryClickListener {
                override fun onEntryClick(entry: FillUp) {
                    showConfirmationDialog(entry)
                }

                private fun showConfirmationDialog(entry: FillUp) {
                    val builder = AlertDialog.Builder(requireContext())
                    builder.setTitle("Delete Entry")
                    builder.setMessage("Are you sure you want to delete this entry?")
                    builder.setPositiveButton("Yes") { dialog, _ ->
                        deleteEntry(entry)
                        dialog.dismiss()
                    }
                    builder.setNegativeButton("No") { dialog, _ ->
                        dialog.dismiss()
                    }
                    val dialog = builder.create()
                    dialog.show()
                }

                private fun deleteEntry(entry: FillUp) {
                    dbHelper.deleteEntry(entry.id)
                    val updatedEntries = entries.toMutableList()
                    updatedEntries.remove(entry)
                    adapter = EntriesAdapter(updatedEntries, this)
                    recyclerView.adapter = adapter
                    Toast.makeText(requireContext(), "Entry deleted", Toast.LENGTH_SHORT).show()
                }

            })
            recyclerView.adapter = adapter
        } else {
            // Handle empty state (e.g., show a message or placeholder)
            //binding.emptyStateTextView.visibility = View.VISIBLE
        }
        return view
    }

    override fun onViewCreated(view: View, savedInstanceState: Bundle?) {
        super.onViewCreated(view, savedInstanceState)

        //binding.buttonSecond.setOnClickListener {
        //    findNavController().navigate(R.id.action_EntriesFragment_to_FirstFragment)
        //}
    }

    override fun onDestroyView() {
        super.onDestroyView()
        _binding = null
    }
}