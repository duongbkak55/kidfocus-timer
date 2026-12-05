package com.kidfocus.timer

import android.Manifest
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.viewModels
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.ui.Modifier
import androidx.core.content.ContextCompat
import com.kidfocus.timer.domain.model.AppTheme
import com.kidfocus.timer.ui.navigation.AppNavigation
import com.kidfocus.timer.ui.theme.KidFocusTheme
import com.kidfocus.timer.ui.viewmodel.SettingsViewModel
import dagger.hilt.android.AndroidEntryPoint

/**
 * Main entry point activity for KidFocus Timer.
 * Handles notification permission request and hosts the Compose UI.
 */
@AndroidEntryPoint
class MainActivity : ComponentActivity() {

    private val notificationPermissionLauncher = registerForActivityResult(
        ActivityResultContracts.RequestPermission()
    ) { /* Permission result handled silently */ }

    private val timerOpenRequest = kotlinx.coroutines.flow.MutableStateFlow(0L)
    override fun onNewIntent(intent: android.content.Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        if (intent.action == ACTION_OPEN_TIMER) timerOpenRequest.value = android.os.SystemClock.elapsedRealtimeNanos()
    }
    private val settingsViewModel: SettingsViewModel by viewModels()

    override fun onUserInteraction() {
        super.onUserInteraction()
        settingsViewModel.recordParentInteraction()
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (intent.action == ACTION_OPEN_TIMER) timerOpenRequest.value = android.os.SystemClock.elapsedRealtimeNanos()
        enableEdgeToEdge()
        requestNotificationPermissionIfNeeded()

        setContent {
            val openTimer by timerOpenRequest.collectAsState()
            val settings by settingsViewModel.settings.collectAsState()
            val appTheme = settings?.appTheme ?: AppTheme.OCEAN

            KidFocusTheme(appTheme = appTheme) {
                Surface(
                    modifier = Modifier.fillMaxSize(),
                    color = MaterialTheme.colorScheme.background,
                ) {
                    AppNavigation(
                        settingsViewModel = settingsViewModel,
                        openTimerRequest = openTimer,
                        modifier = Modifier.safeDrawingPadding(),
                    )
                }
            }
        }
    }

    companion object { const val ACTION_OPEN_TIMER = "com.kidfocus.timer.OPEN_TIMER" }

    private fun requestNotificationPermissionIfNeeded() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            val isGranted = ContextCompat.checkSelfPermission(
                this,
                Manifest.permission.POST_NOTIFICATIONS
            ) == PackageManager.PERMISSION_GRANTED

            if (!isGranted) {
                notificationPermissionLauncher.launch(Manifest.permission.POST_NOTIFICATIONS)
            }
        }
    }
}
