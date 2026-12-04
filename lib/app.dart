import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/constants/app_constants.dart';
import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/theme_provider.dart';
import 'features/auth/data/models/profile.dart';
import 'features/auth/providers/auth_provider.dart';
import 'features/home/providers/home_provider.dart';
import 'features/meeting/providers/in_call_ui_provider.dart';
import 'features/meeting/providers/meeting_chat_provider.dart';
import 'features/meeting/providers/meeting_session_provider.dart';
import 'features/meeting/providers/room_provider.dart';
import 'features/schedule/providers/schedule_provider.dart';
import 'features/settings/providers/settings_provider.dart';

class MeetCloneApp extends ConsumerWidget {
  const MeetCloneApp({super.key});

  void _resetUserScopedProviders(WidgetRef ref) {
    final roomState = ref.read(roomControllerProvider).asData?.value;
    if (roomState != null &&
        roomState.connectionStatus != RoomConnectionStatus.disconnected) {
      unawaited(ref.read(roomControllerProvider.notifier).disconnect());
    }
    ref.read(meetingSessionProvider.notifier).resetForSignOut();
    ref.invalidate(upcomingMeetingsProvider);
    ref.invalidate(homeTabProvider);
    ref.invalidate(meetingPreviewProvider);
    ref.invalidate(meetingParticipantsProvider);
    ref.invalidate(waitingRequestsProvider);
    ref.invalidate(myParticipantRowProvider);
    ref.invalidate(meetingStatusProvider);
    ref.read(meetingChatControllerProvider.notifier).reset();
    ref.invalidate(meetingChatControllerProvider);
    ref.invalidate(pinnedParticipantControllerProvider);
    ref.invalidate(selfViewPositionControllerProvider);
    ref.invalidate(inCallUiControllerProvider);
    ref.invalidate(scheduleControllerProvider);
    ref.invalidate(roomControllerProvider);
    ref.invalidate(settingsProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen<AsyncValue<Profile?>>(
      authControllerProvider,
      (previous, next) {
        final wasSignedIn = previous?.asData?.value != null;
        final isSignedOut =
            next.hasValue && !next.isLoading && next.asData?.value == null;
        if (wasSignedIn && isSignedOut) {
          _resetUserScopedProviders(ref);
        }
      },
    );

    final router = ref.watch(appRouterProvider);
    final themeMode = ref.watch(themeModeProvider);
    return MaterialApp.router(
      title: AppConstants.appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: themeMode,
      routerConfig: router,
    );
  }
}
