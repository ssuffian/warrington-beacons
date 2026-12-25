package org.warringtontownship.parks.android.navigation

import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.hilt.navigation.compose.hiltViewModel
import androidx.navigation.NavHostController
import androidx.navigation.NavType
import androidx.navigation.compose.NavHost
import androidx.navigation.compose.composable
import androidx.navigation.navArgument
import androidx.navigation.navigation
import org.warringtontownship.parks.android.ui.about.AboutScreen
import org.warringtontownship.parks.android.ui.hunt.HuntBadgeScreen
import org.warringtontownship.parks.android.ui.hunt.HuntListScreen
import org.warringtontownship.parks.android.ui.hunt.HuntScreen
import org.warringtontownship.parks.android.ui.hunt.HuntViewModel
import org.warringtontownship.parks.android.ui.landmarks.LandmarksScreen
import org.warringtontownship.parks.android.ui.parkmap.ParkMapScreen
import org.warringtontownship.parks.android.ui.parkmap.ParkMapViewModel
import org.warringtontownship.parks.android.ui.settings.SettingsScreen
import org.warringtontownship.parks.android.ui.trailtours.TrailDetailScreen
import org.warringtontownship.parks.android.ui.trailtours.TrailTourScreen
import org.warringtontownship.parks.android.ui.trailtours.TrailToursScreen
import org.warringtontownship.parks.android.ui.trailtours.TrailToursViewModel

@Composable
fun AppNavHost(
    navController: NavHostController,
    modifier: Modifier = Modifier,
) {
    NavHost(
        navController = navController,
        startDestination = NavRoutes.PARK_MAP_GRAPH,
        modifier = modifier,
    ) {
        // Park Map tab
        navigation(
            startDestination = NavRoutes.PARK_MAP,
            route = NavRoutes.PARK_MAP_GRAPH,
        ) {
            composable(NavRoutes.PARK_MAP) { backStackEntry ->
                val graphEntry = remember(backStackEntry) {
                    navController.getBackStackEntry(NavRoutes.PARK_MAP_GRAPH)
                }
                val viewModel = hiltViewModel<ParkMapViewModel>(graphEntry)
                ParkMapScreen(
                    viewModel = viewModel,
                )
            }
        }

        // Landmarks tab
        navigation(
            startDestination = NavRoutes.LANDMARKS,
            route = NavRoutes.LANDMARKS_GRAPH,
        ) {
            composable(NavRoutes.LANDMARKS) {
                LandmarksScreen()
            }
        }

        // Trail Tours tab
        navigation(
            startDestination = NavRoutes.TRAIL_TOURS,
            route = NavRoutes.TRAIL_TOURS_GRAPH,
        ) {
            composable(NavRoutes.TRAIL_TOURS) { backStackEntry ->
                val graphEntry = remember(backStackEntry) {
                    navController.getBackStackEntry(NavRoutes.TRAIL_TOURS_GRAPH)
                }
                val viewModel = hiltViewModel<TrailToursViewModel>(graphEntry)
                TrailToursScreen(
                    onTrailClick = { trailId ->
                        navController.navigate(NavRoutes.trailDetail(trailId))
                    },
                    onHuntsClick = { navController.navigate(NavRoutes.HUNTS) },
                    huntViewModel = hiltViewModel<HuntViewModel>(graphEntry),
                    viewModel = viewModel,
                )
            }
            composable(
                route = NavRoutes.TRAIL_DETAIL,
                arguments = listOf(navArgument("trailId") { type = NavType.StringType }),
            ) { backStackEntry ->
                val graphEntry = remember(backStackEntry) {
                    navController.getBackStackEntry(NavRoutes.TRAIL_TOURS_GRAPH)
                }
                val viewModel = hiltViewModel<TrailToursViewModel>(graphEntry)
                TrailDetailScreen(
                    trailId = backStackEntry.arguments?.getString("trailId") ?: "",
                    onBack = { navController.popBackStack() },
                    onStartTour = { trailId, reverse, startLandmarkId ->
                        navController.navigate(NavRoutes.trailTour(trailId, reverse, startLandmarkId))
                    },
                    viewModel = viewModel,
                )
            }
            composable(
                route = NavRoutes.TRAIL_TOUR,
                arguments = listOf(
                    navArgument("trailId") { type = NavType.StringType },
                    navArgument("reverse") { type = NavType.BoolType },
                    navArgument("startLandmarkId") {
                        type = NavType.StringType
                        nullable = true
                        defaultValue = null
                    },
                ),
            ) { backStackEntry ->
                val graphEntry = remember(backStackEntry) {
                    navController.getBackStackEntry(NavRoutes.TRAIL_TOURS_GRAPH)
                }
                val viewModel = hiltViewModel<TrailToursViewModel>(graphEntry)
                TrailTourScreen(
                    trailId = backStackEntry.arguments?.getString("trailId") ?: "",
                    reverse = backStackEntry.arguments?.getBoolean("reverse") ?: false,
                    startLandmarkId = backStackEntry.arguments?.getString("startLandmarkId"),
                    onBack = { navController.popBackStack() },
                    viewModel = viewModel,
                )
            }
            composable(NavRoutes.HUNTS) { backStackEntry ->
                val graphEntry = remember(backStackEntry) {
                    navController.getBackStackEntry(NavRoutes.TRAIL_TOURS_GRAPH)
                }
                HuntListScreen(
                    onBack = { navController.popBackStack() },
                    onOpenHunt = { navController.navigate(NavRoutes.hunt(it)) { launchSingleTop = true } },
                    onOpenBadge = { navController.navigate(NavRoutes.huntBadge(it)) { launchSingleTop = true } },
                    viewModel = hiltViewModel<HuntViewModel>(graphEntry),
                )
            }
            composable(
                route = NavRoutes.HUNT,
                arguments = listOf(navArgument("id") { type = NavType.StringType }),
            ) { backStackEntry ->
                val graphEntry = remember(backStackEntry) {
                    navController.getBackStackEntry(NavRoutes.TRAIL_TOURS_GRAPH)
                }
                HuntScreen(
                    huntId = backStackEntry.arguments?.getString("id") ?: "",
                    onBack = { navController.popBackStack() },
                    onOpenHunt = { navController.navigate(NavRoutes.hunt(it)) },
                    onOpenBadge = { navController.navigate(NavRoutes.huntBadge(it)) { launchSingleTop = true } },
                    viewModel = hiltViewModel<HuntViewModel>(graphEntry),
                )
            }
            composable(
                route = NavRoutes.HUNT_BADGE,
                arguments = listOf(navArgument("id") { type = NavType.StringType }),
            ) { backStackEntry ->
                val graphEntry = remember(backStackEntry) {
                    navController.getBackStackEntry(NavRoutes.TRAIL_TOURS_GRAPH)
                }
                HuntBadgeScreen(
                    badgeId = backStackEntry.arguments?.getString("id") ?: "",
                    onBack = { navController.popBackStack() },
                    viewModel = hiltViewModel<HuntViewModel>(graphEntry),
                )
            }
        }

        // About tab
        navigation(
            startDestination = NavRoutes.ABOUT,
            route = NavRoutes.ABOUT_GRAPH,
        ) {
            composable(NavRoutes.ABOUT) {
                AboutScreen()
            }
        }

        // Settings tab
        navigation(
            startDestination = NavRoutes.SETTINGS,
            route = NavRoutes.SETTINGS_GRAPH,
        ) {
            composable(NavRoutes.SETTINGS) {
                SettingsScreen()
            }
        }
    }
}
