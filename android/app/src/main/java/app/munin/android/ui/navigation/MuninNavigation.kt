/*
 * Copyright 2026 Munin Contributors
 * SPDX-License-Identifier: Apache-2.0
 *
 * Licensed under the Apache License, Version 2.0 (the "License");
 * you may not use this file except in compliance with the License.
 * You may obtain a copy of the License at
 *
 *     http://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an "AS IS" BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
 */

package app.munin.android.ui.navigation

import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.navigation.NavHostController
import androidx.navigation.NavType
import androidx.navigation.compose.NavHost
import androidx.navigation.compose.composable
import androidx.navigation.compose.rememberNavController
import androidx.navigation.navArgument
import app.munin.android.ui.chat.ChatScreen
import app.munin.android.ui.conversations.ConversationListScreen
import app.munin.android.ui.memories.MemoryDetailScreen
import app.munin.android.ui.memories.MemoryListScreen
import app.munin.android.ui.onboarding.OnboardingScreen
import app.munin.android.ui.scheduledtasks.ScheduledTaskEditScreen
import app.munin.android.ui.scheduledtasks.ScheduledTasksScreen
import app.munin.android.ui.settings.PersonalitySettingsScreen
import app.munin.android.ui.settings.ProviderSetupScreen
import app.munin.android.ui.settings.SettingsScreen
import app.munin.android.ui.settings.StorageSettingsScreen
import app.munin.android.ui.voice.HandsFreeScreen
import app.munin.android.ui.voice.VoiceSettingsScreen
import app.munin.android.ui.voice.VoiceViewModel
import androidx.hilt.navigation.compose.hiltViewModel

/// Navigation routes for the app.
object Routes {
    const val CONVERSATIONS = "conversations"
    const val CHAT = "chat/{conversationId}"
    const val SETTINGS = "settings"
    const val ONBOARDING = "onboarding"
    const val MEMORIES = "memories"
    const val MEMORY_DETAIL = "memory/{memoryId}"
    const val SCHEDULED_TASKS = "scheduled_tasks"
    const val SCHEDULED_TASK_EDIT = "scheduled_task_edit/{taskId}"
    const val PERSONALITY_SETTINGS = "personality_settings"
    const val STORAGE_SETTINGS = "storage_settings"
    const val HANDS_FREE = "hands_free"
    const val VOICE_SETTINGS = "voice_settings"
    const val PROVIDER_SETUP = "provider_setup"
    const val PROVIDER_EDIT = "provider_setup/{providerId}"

    fun chat(conversationId: String) = "chat/$conversationId"
    fun memoryDetail(memoryId: String) = "memory/$memoryId"
    fun scheduledTaskEdit(taskId: String) = "scheduled_task_edit/$taskId"
    fun providerSetup() = PROVIDER_SETUP
    fun providerEdit(providerId: String) = "provider_setup/$providerId"
}

/// Root navigation composable.
@Composable
fun MuninNavigation(
    navController: NavHostController = rememberNavController(),
    startDestination: String = Routes.CONVERSATIONS,
) {
    NavHost(
        navController = navController,
        startDestination = startDestination,
    ) {
        composable(Routes.CONVERSATIONS) {
            ConversationListScreen(
                onConversationClick = { id -> navController.navigate(Routes.chat(id)) },
                onNewConversation = { id -> navController.navigate(Routes.chat(id)) },
                onSettingsClick = { navController.navigate(Routes.SETTINGS) },
            )
        }

        composable(
            route = Routes.CHAT,
            arguments = listOf(navArgument("conversationId") { type = NavType.StringType }),
        ) { backStackEntry ->
            val conversationId = backStackEntry.arguments?.getString("conversationId") ?: return@composable
            ChatScreen(
                conversationId = conversationId,
                onBack = { navController.popBackStack() },
                onHandsFreeClick = { navController.navigate(Routes.HANDS_FREE) },
            )
        }

        composable(Routes.SETTINGS) {
            SettingsScreen(
                onBack = { navController.popBackStack() },
                onMemoriesClick = { navController.navigate(Routes.MEMORIES) },
                onScheduledTasksClick = { navController.navigate(Routes.SCHEDULED_TASKS) },
                onPersonalityClick = { navController.navigate(Routes.PERSONALITY_SETTINGS) },
                onStorageClick = { navController.navigate(Routes.STORAGE_SETTINGS) },
                onProviderClick = { providerId ->
                    if (providerId != null) {
                        navController.navigate(Routes.providerEdit(providerId))
                    } else {
                        navController.navigate(Routes.providerSetup())
                    }
                },
            )
        }

        composable(Routes.STORAGE_SETTINGS) {
            StorageSettingsScreen(
                onBack = { navController.popBackStack() },
            )
        }

        composable(Routes.PROVIDER_SETUP) {
            ProviderSetupScreen(
                providerId = null,
                onBack = { navController.popBackStack() },
            )
        }

        composable(
            route = Routes.PROVIDER_EDIT,
            arguments = listOf(navArgument("providerId") { type = NavType.StringType }),
        ) { backStackEntry ->
            val providerId = backStackEntry.arguments?.getString("providerId") ?: return@composable
            ProviderSetupScreen(
                providerId = providerId,
                onBack = { navController.popBackStack() },
            )
        }

        composable(Routes.PERSONALITY_SETTINGS) {
            PersonalitySettingsScreen(
                onBack = { navController.popBackStack() },
            )
        }

        composable(Routes.ONBOARDING) {
            OnboardingScreen(
                onComplete = {
                    navController.navigate(Routes.CONVERSATIONS) {
                        popUpTo(Routes.ONBOARDING) { inclusive = true }
                    }
                },
            )
        }

        composable(Routes.MEMORIES) {
            MemoryListScreen(
                onMemoryClick = { id -> navController.navigate(Routes.memoryDetail(id)) },
                onBack = { navController.popBackStack() },
            )
        }

        composable(
            route = Routes.MEMORY_DETAIL,
            arguments = listOf(navArgument("memoryId") { type = NavType.StringType }),
        ) { backStackEntry ->
            val memoryId = backStackEntry.arguments?.getString("memoryId") ?: return@composable
            MemoryDetailScreen(
                memoryId = memoryId,
                onBack = { navController.popBackStack() },
            )
        }

        composable(Routes.SCHEDULED_TASKS) {
            ScheduledTasksScreen(
                onTaskClick = { id -> navController.navigate(Routes.scheduledTaskEdit(id)) },
                onBack = { navController.popBackStack() },
            )
        }

        composable(Routes.HANDS_FREE) {
            val voiceViewModel: VoiceViewModel = hiltViewModel()
            HandsFreeScreen(
                viewModel = voiceViewModel,
                onBack = { navController.popBackStack() },
            )
        }

        composable(Routes.VOICE_SETTINGS) {
            VoiceSettingsScreen(
                onBack = { navController.popBackStack() },
            )
        }

        composable(
            route = Routes.SCHEDULED_TASK_EDIT,
            arguments = listOf(navArgument("taskId") { type = NavType.StringType }),
        ) { backStackEntry ->
            val taskId = backStackEntry.arguments?.getString("taskId") ?: return@composable
            ScheduledTaskEditScreen(
                taskId = taskId,
                onBack = { navController.popBackStack() },
            )
        }
    }
}
