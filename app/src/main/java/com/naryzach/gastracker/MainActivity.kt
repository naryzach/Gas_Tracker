package com.naryzach.gastracker

import android.app.Activity
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.viewModels
import androidx.compose.runtime.Composable
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.getValue
import androidx.compose.ui.platform.LocalView
import androidx.core.view.WindowCompat
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.naryzach.gastracker.ui.GasApp
import com.naryzach.gastracker.ui.MainViewModel
import com.naryzach.gastracker.ui.theme.Gas
import com.naryzach.gastracker.ui.theme.GasTheme

class MainActivity : ComponentActivity() {
    private val viewModel: MainViewModel by viewModels()

    override fun onCreate(savedInstanceState: Bundle?) {
        enableEdgeToEdge()
        super.onCreate(savedInstanceState)
        setContent {
            val prefs by viewModel.prefs.collectAsStateWithLifecycle()
            GasTheme(prefs.themeMode, prefs.palette, prefs.wallpaperColors) {
                SystemBars()
                GasApp(viewModel)
            }
        }
    }
}

/** Keeps the status and navigation bar icons readable against the current theme. */
@Composable
private fun SystemBars() {
    val view = LocalView.current
    val dark = Gas.colors.isDark
    SideEffect {
        val window = (view.context as Activity).window
        WindowCompat.getInsetsController(window, view).apply {
            isAppearanceLightStatusBars = !dark
            isAppearanceLightNavigationBars = !dark
        }
    }
}
