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
import org.warringtontownship.parks.android.ui.hunt.huntId
import org.warringtontownship.parks.android.ui.hunt.message
import org.warringtontownship.parks.android.ui.theme.WarringtonParksTheme
import org.warringtontownship.parks.android.ui.update.UpdatePrompt
import org.warringtontownship.parks.android.ui.welcome.WelcomeScreen
import dagger.hilt.android.AndroidEntryPoint
import androidx.lifecycle.lifecycleScope
import kotlinx.coroutines.launch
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
                    val showHunts by huntSession.showTab.collectAsStateWithLifecycle(initialValue = false)
                    OpenHuntDots(huntSession, navController)

                    Scaffold(
                        modifier = Modifier.fillMaxSize(),
                        contentWindowInsets = WindowInsets.safeDrawing,
                        bottomBar = {
                            NavigationBar {
                                BottomNavItem.items.filter { it != BottomNavItem.Hunt || showHunts }.forEach { item ->
                                    val selected = currentDestination?.hierarchy?.any {
                                        it.route == item.graphRoute
                                    } == true

                                    NavigationBarItem(
                                        selected = selected,
                                        onClick = {
                                            navController.openTab(item.graphRoute)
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

    override fun onStart() {
        super.onStart()
        lifecycleScope.launch { huntSession.refresh() }
    }

    /** A dot tapped while the app is open. */
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        huntSession.offer(intent.dataString)
    }
}

/** Shows a tab where the visitor left it. */
private fun NavHostController.openTab(graphRoute: String) = navigate(graphRoute) {
    popUpTo(graph.findStartDestination().id) { saveState = true }
    launchSingleTop = true
    restoreState = true
}

/** Credits a tapped dot and shows its hunt. Composed only once the welcome screen is done. */
@Composable
private fun OpenHuntDots(session: HuntSession, navController: NavHostController) {
    val link by session.pendingLink.collectAsStateWithLifecycle()
    LaunchedEffect(link) {
        val result = session.redeemPending() ?: return@LaunchedEffect
        result.message()?.let(session::show)
        // A tour in progress stays open in its own tab.
        navController.openTab(NavRoutes.HUNTS_GRAPH)
        navController.popBackStack(NavRoutes.HUNTS, inclusive = false)
        result.huntId()?.let { navController.navigate(NavRoutes.hunt(it)) }
    }
}
