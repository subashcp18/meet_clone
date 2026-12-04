abstract final class RouteNames {
  // region: ROUTE NAMES
  static const String splash = 'splash';
  static const String login = 'login';
  static const String home = 'home';
  static const String join = 'join';
  static const String scanQr = 'scan-qr';
  static const String schedule = 'schedule';
  static const String lobby = 'lobby';
  static const String meeting = 'meeting';
  static const String settings = 'settings';
  static const String privacy = 'privacy';
  static const String help = 'help';
  // endregion

  // region: ROUTE PATHS
  static const String splashPath = '/';
  static const String loginPath = '/login';
  static const String homePath = '/home';
  static const String joinPath = '/join';
  static const String scanQrPath = '/join/scan';
  static const String schedulePath = '/schedule';
  static const String lobbyPath = '/lobby/:code';
  static const String meetingPath = '/meeting/:code';
  static const String settingsPath = '/settings';
  static const String privacyPath = '/privacy';
  static const String helpPath = '/help';
  // endregion

  // region: PATH BUILDERS
  static String lobbyLocation(String code) => '/lobby/$code';
  static String meetingLocation(String code) => '/meeting/$code';
  // endregion
}
