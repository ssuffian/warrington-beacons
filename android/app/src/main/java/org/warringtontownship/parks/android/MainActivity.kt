package org.warringtontownship.parks.android

import android.content.Intent
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.core.splashscreen.SplashScreen.Companion.installSplashScreen
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.consumeWindowInsets
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Icon
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.navigation.NavDestination.Companion.hierarchy
import androidx.navigation.NavGraph.Companion.findStartDestination
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.navigation.NavHostController
import androidx.navigation.compose.currentBackStackEntryAsState
import androidx.navigation.compose.rememberNavController
import org.warringtontownship.parks.android.data.prefs.AppPreferences
import org.warringtontownship.parks.android.hunt.HuntSession
import org.warringtontownship.parks.android.navigation.AppNavHost
import org.warringtontownship.parks.android.navigation.BottomNavItem
import org.warringtontownship.parks.android.navigation.NavRoutes
import org.warringtontownship.parks.android.ui.hunt.huntLocation
import org.warringtontownship.parks.android.ui.hunt.message
import org.warringtontownship.parks.android.ui.theme.WarringtonParksTheme
import org.warringtontownship.parks.android.ui.update.UpdatePrompt
import org.warringtontownship.parks.android.ui.welcome.WelcomeScreen
import dagger.hilt.android.AndroidEntryPoint
import javax.inject.Inject

@AndroidEntryPoint
class MainActivity : ComponentActivity() {
    @Inject
    lateinit var appPreferences: AppPreferences

    @Inject
    lateinit var huntSession: HuntSession

    override fun onCreate(savedInstanceState: Bundle?) {
        installSplashScreen()
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        // A recreated activity keeps its old intent; that dot was already handled.
        if (savedInstanceState == null) huntSession.offer(intent.dataString)
        setContent {
            var showWelcome by remember {
                mutableStateOf(!appPreferences.isWelcomeSeen())
            }

            WarringtonParksTheme {
                if (showWelcome) {
                    WelcomeScreen(
                        onContinue = {
                            appPreferences.setWelcomeSeen()
                            showWelcome = false
                        }
                    )
                } else {
                    UpdatePrompt()
                    val navController = rememberNavController()
                    val navBackStackEntry by navController.currentBackStackEntryAsState()
                    val currentDestination = navBackStackEntry?.destination
                    OpenHuntDots(huntSession, navController)

                    Scaffold(
                        modifier = Modifier.fillMaxSize(),
                        contentWindowInsets = WindowInsets.safeDrawing,
                        bottomBar = {
                            NavigationBar {
                                BottomNavItem.items.forEach { item ->
                                    val selected = currentDestination?.hierarchy?.any {
                                        it.route == item.graphRoute
                                    } == true

                                    NavigationBarItem(
                                        selected = selected,
                                        onClick = {
                                            navController.navigate(item.graphRoute) {
                                                popUpTo(navController.graph.findStartDestination().id) {
                                                    saveState = true
                                                }
                                                launchSingleTop = true
                                                restoreState = true
                                            }
                                        },
                                        icon = { Icon(item.icon, contentDescription = null) },
                                        label = { Text(item.label) },
                                    )
                                }
                            }
                        }
                    ) { innerPadding ->
                        AppNavHost(
                            navController = navController,
                            modifier = Modifier
                                .padding(innerPadding)
                                .consumeWindowInsets(innerPadding),
                        )
                    }
                }
            }
        }
    }

    /** A dot tapped while the app is open. */
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        huntSession.offer(intent.dataString)
    }
}

/** Credits a tapped dot and shows its hunt. Composed only once the welcome screen is done. */
@Composable
private fun OpenHuntDots(session: HuntSession, navController: NavHostController) {
    val link by session.pendingLink.collectAsStateWithLifecycle()
    LaunchedEffect(link) {
        val result = session.redeemPending() ?: return@LaunchedEffect
        result.message()?.let(session::show)
        navController.navigate(NavRoutes.TRAIL_TOURS_GRAPH) {
            popUpTo(navController.graph.findStartDestination().id)
            launchSingleTop = true
        }
        navController.navigate(NavRoutes.HUNTS)
        result.huntLocation()?.let { navController.navigate(NavRoutes.hunt(it)) }
    }
}
