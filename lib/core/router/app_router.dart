import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/data/models/profile.dart';
import '../../features/auth/presentation/screens/login_screen.dart';
import '../../features/auth/presentation/screens/splash_screen.dart';
import '../../features/auth/providers/auth_provider.dart';
import '../../features/home/presentation/screens/home_screen.dart';
import '../../features/home/presentation/screens/join_with_code_screen.dart';
import '../../features/meeting/data/models/meeting_preview.dart';
import '../../features/meeting/presentation/in_call/in_call_screen.dart';
import '../../features/meeting/presentation/lobby/lobby_screen.dart';
import '../../features/meeting/presentation/scanner/qr_scanner_screen.dart';
import '../../features/schedule/presentation/screens/schedule_meeting_screen.dart';
import '../../features/settings/presentation/screens/help_feedback_screen.dart';
import '../../features/settings/presentation/screens/privacy_screen.dart';
import '../../features/settings/presentation/screens/settings_screen.dart';
import 'page_transitions.dart';
import 'route_names.dart';

class _RouterRefreshNotifier extends ChangeNotifier {
  _RouterRefreshNotifier(Ref ref) {
    _subscription = ref.listen<AsyncValue<Profile?>>(
      authControllerProvider,
      (_, _) => notifyListeners(),
    );
  }

  late final ProviderSubscription<AsyncValue<Profile?>> _subscription;

  @override
  void dispose() {
    _subscription.close();
    super.dispose();
  }
}

final appRouterProvider = Provider<GoRouter>((ref) {
  final refreshNotifier = _RouterRefreshNotifier(ref);
  ref.onDispose(refreshNotifier.dispose);

  return GoRouter(
    initialLocation: RouteNames.splashPath,
    refreshListenable: refreshNotifier,
    redirect: (context, state) {
      final authAsync = ref.read(authControllerProvider);
      final location = state.matchedLocation;

      if (location == RouteNames.splashPath) {
        if (authAsync.isLoading || authAsync.hasError) {
          return null;
        }
        return authAsync.value != null
            ? RouteNames.homePath
            : RouteNames.loginPath;
      }

      if (location == RouteNames.loginPath) {
        if (authAsync.hasValue && authAsync.value != null) {
          return RouteNames.homePath;
        }
        return null;
      }

      if (authAsync.isLoading && !authAsync.hasValue) {
        return RouteNames.splashPath;
      }

      if (authAsync.value == null) {
        return RouteNames.loginPath;
      }

      return null;
    },
    routes: [
      GoRoute(
        path: RouteNames.splashPath,
        name: RouteNames.splash,
        pageBuilder: (context, state) => fadePage(state, const SplashScreen()),
      ),
      GoRoute(
        path: RouteNames.loginPath,
        name: RouteNames.login,
        pageBuilder: (context, state) => fadePage(state, const LoginScreen()),
      ),
      GoRoute(
        path: RouteNames.homePath,
        name: RouteNames.home,
        pageBuilder: (context, state) => fadePage(state, const HomeScreen()),
      ),
      GoRoute(
        path: RouteNames.joinPath,
        name: RouteNames.join,
        pageBuilder: (context, state) =>
            cupertinoPage(state, const JoinWithCodeScreen()),
      ),
      GoRoute(
        path: RouteNames.scanQrPath,
        name: RouteNames.scanQr,
        pageBuilder: (context, state) =>
            cupertinoPage(state, const QrScannerScreen()),
      ),
      GoRoute(
        path: RouteNames.schedulePath,
        name: RouteNames.schedule,
        pageBuilder: (context, state) =>
            cupertinoPage(state, const ScheduleMeetingScreen()),
      ),
      GoRoute(
        path: RouteNames.lobbyPath,
        name: RouteNames.lobby,
        pageBuilder: (context, state) {
          final code = state.pathParameters['code'] ?? '';
          final initialPreview = state.extra is MeetingPreview
              ? state.extra as MeetingPreview
              : null;
          return cupertinoPage(
            state,
            LobbyScreen(code: code, initialPreview: initialPreview),
          );
        },
      ),
      GoRoute(
        path: RouteNames.meetingPath,
        name: RouteNames.meeting,
        pageBuilder: (context, state) {
          final code = state.pathParameters['code'] ?? '';
          return fadePage(state, InCallScreen(code: code));
        },
      ),
      GoRoute(
        path: RouteNames.settingsPath,
        name: RouteNames.settings,
        pageBuilder: (context, state) =>
            cupertinoPage(state, const SettingsScreen()),
      ),
      GoRoute(
        path: RouteNames.privacyPath,
        name: RouteNames.privacy,
        pageBuilder: (context, state) =>
            cupertinoPage(state, const PrivacyScreen()),
      ),
      GoRoute(
        path: RouteNames.helpPath,
        name: RouteNames.help,
        pageBuilder: (context, state) =>
            cupertinoPage(state, const HelpFeedbackScreen()),
      ),
    ],
  );
});
