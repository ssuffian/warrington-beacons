package org.warringtontownship.parks.android.navigation

import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.FormatListBulleted
import androidx.compose.material.icons.filled.Hiking
import androidx.compose.material.icons.filled.Map
import androidx.compose.material.icons.filled.Settings
import androidx.compose.material.icons.filled.WorkspacePremium
import androidx.compose.ui.graphics.vector.ImageVector

sealed class BottomNavItem(
    val label: String,
    val icon: ImageVector,
    val graphRoute: String,
) {
    data object ParkMap : BottomNavItem(
        label = "Map",
        icon = Icons.Default.Map,
        graphRoute = NavRoutes.PARK_MAP_GRAPH,
    )

    data object Landmarks : BottomNavItem(
        label = "Places",
        icon = Icons.AutoMirrored.Filled.FormatListBulleted,
        graphRoute = NavRoutes.LANDMARKS_GRAPH,
    )

    data object TrailTours : BottomNavItem(
        label = "Tours",
        icon = Icons.Default.Hiking,
        graphRoute = NavRoutes.TRAIL_TOURS_GRAPH,
    )

    /** Offered only while [org.warringtontownship.parks.android.hunt.HuntSession.showTab] says so. */
    data object Hunt : BottomNavItem(
        label = "Hunt",
        icon = Icons.Default.WorkspacePremium,
        graphRoute = NavRoutes.HUNTS_GRAPH,
    )

    data object Settings : BottomNavItem(
        label = "Settings",
        icon = Icons.Default.Settings,
        graphRoute = NavRoutes.SETTINGS_GRAPH,
    )

    companion object {
        val items = listOf(ParkMap, Landmarks, TrailTours, Hunt, Settings)
    }
}
