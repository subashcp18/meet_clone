import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:dio/dio.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:meet_clone/app.dart';
import 'package:meet_clone/core/config/app_env.dart';
import 'package:meet_clone/core/constants/app_constants.dart';
import 'package:meet_clone/core/constants/app_constants.dart';
import 'package:meet_clone/core/constants/asset_paths.dart';
import 'package:meet_clone/core/network/api_exception.dart';
import 'package:meet_clone/core/network/api_result.dart';
import 'package:meet_clone/core/router/app_router.dart';
import 'package:meet_clone/core/router/route_names.dart';
import 'package:meet_clone/core/services/app_info_service.dart';
import 'package:meet_clone/core/router/app_router.dart';
import 'package:meet_clone/core/router/route_names.dart';
import 'package:meet_clone/core/services/app_info_service.dart';
import 'package:meet_clone/core/services/sound_service.dart';
import 'package:meet_clone/core/theme/app_colors.dart';
import 'package:meet_clone/core/theme/app_theme.dart';
import 'package:meet_clone/core/theme/theme_provider.dart';
import 'package:meet_clone/core/utils/date_time_utils.dart';
import 'package:meet_clone/core/utils/formatters.dart';
import 'package:meet_clone/core/utils/qr_payload.dart';
import 'package:meet_clone/core/utils/validators.dart';
import 'package:meet_clone/features/auth/data/models/profile.dart';
import 'package:meet_clone/features/auth/data/repositories/auth_repository.dart';
import 'package:meet_clone/features/auth/presentation/screens/login_screen.dart';
import 'package:meet_clone/features/auth/providers/auth_provider.dart';
import 'package:meet_clone/features/home/presentation/screens/home_screen.dart';
import 'package:meet_clone/features/home/presentation/screens/join_with_code_screen.dart';
import 'package:meet_clone/features/home/providers/home_provider.dart';
import 'package:meet_clone/features/meeting/data/models/chat_message.dart';
import 'package:meet_clone/features/meeting/data/models/meeting.dart';
import 'package:meet_clone/features/meeting/data/models/meeting_participant.dart';
import 'package:meet_clone/features/meeting/data/models/meeting_preview.dart';
import 'package:meet_clone/features/meeting/data/models/open_meeting.dart';
import 'package:meet_clone/features/meeting/data/models/scheduled_meeting.dart';
import 'package:meet_clone/features/meeting/data/repositories/chat_repository.dart';
import 'package:meet_clone/features/meeting/data/repositories/meeting_repository.dart';
import 'package:meet_clone/features/meeting/data/repositories/mock_call_store.dart';
import 'package:meet_clone/features/meeting/data/repositories/moderation_repository.dart';
import 'package:meet_clone/features/meeting/presentation/chat/in_call_chat_sheet.dart';
import 'package:meet_clone/features/meeting/presentation/in_call/in_call_screen.dart';
import 'package:meet_clone/features/meeting/presentation/in_call/widgets/participant_video_tile.dart';
import 'package:meet_clone/features/meeting/presentation/lobby/lobby_screen.dart';
import 'package:meet_clone/features/meeting/presentation/participants/participants_sheet.dart';
import 'package:meet_clone/features/meeting/presentation/widgets/meeting_qr_sheet.dart';
import 'package:meet_clone/features/meeting/providers/in_call_ui_provider.dart';
import 'package:meet_clone/features/meeting/providers/meeting_chat_provider.dart';
import 'package:meet_clone/features/meeting/providers/meeting_session_provider.dart';
import 'package:meet_clone/features/settings/presentation/screens/help_feedback_screen.dart';
import 'package:meet_clone/features/settings/presentation/screens/privacy_screen.dart';
import 'package:meet_clone/features/settings/presentation/screens/help_feedback_screen.dart';
import 'package:meet_clone/features/settings/presentation/screens/privacy_screen.dart';
import 'package:meet_clone/features/settings/presentation/screens/settings_screen.dart';
import 'package:meet_clone/features/settings/providers/settings_provider.dart';

void main() {
  test('Validators cover email and meeting code rules', () {
    expect(Validators.email('user@example.com'), isNull);
    expect(Validators.email('bad'), isNotNull);

    expect(Validators.meetingCode('abc-defg-hij'), isNull);
    expect(Validators.meetingCode('https://meet.clone/abc-defg-hij'), isNull);
    expect(Validators.meetingCode('ab-defg-hij'), isNotNull);
    expect(Validators.meetingCode('invalid'), isNotNull);
  });

  test('AppEnv validates GOOGLE_WEB_CLIENT_ID format', () {
    expect(
      AppEnv.isValidGoogleWebClientId('12345-abc.apps.googleusercontent.com'),
      isTrue,
    );
    expect(AppEnv.isValidGoogleWebClientId(''), isFalse);
    expect(AppEnv.isValidGoogleWebClientId('.apps.googleusercontent.com'), isFalse);
    expect(AppEnv.isValidGoogleWebClientId('12345.example.com'), isFalse);

    expect(
      AppEnv.validateGoogleWebClientId(' 123-xyz.apps.googleusercontent.com '),
      '123-xyz.apps.googleusercontent.com',
    );
    expect(
      () => AppEnv.validateGoogleWebClientId(''),
      throwsA(
        isA<StateError>().having(
          (e) => e.message,
          'message',
          contains('GOOGLE_WEB_CLIENT_ID'),
        ),
      ),
    );
  });

  test('ApiException maps GoogleSignInException, AuthException, PostgrestException, and Edge Function codes', () {
    expect(const NetworkException().message, isNotEmpty);
    expect(const TimeoutException().message, isNotEmpty);
    expect(const UnauthorizedException().message, isNotEmpty);
    expect(const ServerException().message, isNotEmpty);
    expect(const ValidationException().message, isNotEmpty);
    expect(const UnknownException().message, isNotEmpty);

    expect(
      ApiException.fromGoogleSignInException(
        const GoogleSignInException(
          code: GoogleSignInExceptionCode.clientConfigurationError,
          description: 'DEVELOPER_ERROR code: 10',
        ),
      ).message,
      ApiException.googleConfigErrorMessage,
    );
    expect(
      ApiException.fromGoogleSignInException(
        const GoogleSignInException(
          code: GoogleSignInExceptionCode.unknownError,
          description: '10: Developer error reauth failed',
        ),
      ).message,
      ApiException.googleConfigErrorMessage,
    );
    expect(
      ApiException.fromGoogleSignInException(
        const GoogleSignInException(
          code: GoogleSignInExceptionCode.unknownError,
          description: '7: NETWORK_ERROR Unable to resolve host',
        ),
      ),
      isA<NetworkException>(),
    );
    expect(
      ApiException.fromAuthException(
        AuthRetryableFetchException(message: 'Connection failed'),
      ),
      isA<NetworkException>(),
    );
    expect(
      ApiException.fromAuthException(
        const AuthException(
          'Rate limit exceeded',
          statusCode: '429',
          code: 'over_request_rate_limit',
        ),
      ).statusCode,
      429,
    );
    expect(
      ApiException.fromPostgrestException(
        const PostgrestException(message: 'permission denied', code: '42501'),
      ),
      isA<UnauthorizedException>().having(
        (e) => e.message,
        'message',
        'Permission denied.',
      ),
    );
    expect(
      ApiException.fromPostgrestException(
        const PostgrestException(message: 'infinite recursion', code: '42P17'),
      ),
      isA<ServerException>().having(
        (e) => e.message,
        'message',
        'Policy configuration error.',
      ),
    );
    expect(
      ApiException.fromPostgrestException(
        const PostgrestException(message: '0 rows', code: 'PGRST116'),
      ),
      isA<ServerException>().having((e) => e.message, 'message', 'Not found.'),
    );
    expect(
      ApiException.fromPostgrestException(
        const PostgrestException(message: 'raw sql error', code: 'XX000'),
      ).message,
      ServerException.defaultMessage,
    );
    expect(
      ApiException.fromPostgrestException(
        const PostgrestException(message: 'MEETING_NOT_FOUND'),
      ).statusCode,
      404,
    );
    expect(
      ApiException.fromPostgrestException(
        const PostgrestException(message: 'MEETING_ENDED'),
      ).message,
      'This meeting has ended.',
    );
    expect(
      ApiException.fromPostgrestException(
        const PostgrestException(message: 'MEETING_FULL'),
      ),
      isA<ValidationException>(),
    );
    expect(
      ApiException.fromPostgrestException(
        const PostgrestException(message: 'NOT_HOST'),
      ).statusCode,
      403,
    );

    final requestOptions = RequestOptions(path: '/livekit-token');
    expect(
      ApiException.fromDioException(
        DioException(
          requestOptions: requestOptions,
          type: DioExceptionType.badResponse,
          response: Response<dynamic>(
            requestOptions: requestOptions,
            statusCode: 404,
            data: {'code': 'MEETING_NOT_FOUND', 'message': 'Not found'},
          ),
        ),
      ).message,
      'Meeting not found. Check the code and try again.',
    );
    expect(
      ApiException.fromDioException(
        DioException(
          requestOptions: requestOptions,
          type: DioExceptionType.badResponse,
          response: Response<dynamic>(
            requestOptions: requestOptions,
            statusCode: 410,
            data: {'code': 'MEETING_ENDED', 'message': 'Ended'},
          ),
        ),
      ).message,
      'This meeting has ended.',
    );
    expect(
      ApiException.fromDioException(
        DioException(
          requestOptions: requestOptions,
          type: DioExceptionType.badResponse,
          response: Response<dynamic>(
            requestOptions: requestOptions,
            statusCode: 403,
            data: {'code': 'NOT_HOST', 'message': 'Forbidden'},
          ),
        ),
      ).message,
      'Only the host can do that.',
    );
  });

  testWidgets(
    'Google auth flow: sign in -> Home -> Settings name/email -> sign out -> session restore',
    (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
        ],
      );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MeetCloneApp(),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 450));

      expect(container.read(authControllerProvider).value, isNull);
      expect(find.text('Continue with Google'), findsOneWidget);
      expect(find.text('Video meetings, anywhere'), findsOneWidget);

      await tester.tap(find.text('Continue with Google'));
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 250));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      expect(
        container.read(authControllerProvider).value?.displayName,
        'Alex Morgan',
      );
      expect(find.text('Product Design Sync'), findsOneWidget);

      await tester.tap(find.byTooltip('Menu'));
      await tester.tap(find.byTooltip('Menu'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('Settings'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('Settings'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('Alex Morgan'), findsOneWidget);
      expect(find.text('alex.morgan@gmail.com'), findsOneWidget);

      await tester.tap(find.widgetWithText(OutlinedButton, 'Sign out'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.widgetWithText(ElevatedButton, 'Sign out'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pump(const Duration(milliseconds: 400));

      expect(container.read(authControllerProvider).value, isNull);
      expect(find.text('Continue with Google'), findsOneWidget);

      await tester.tap(find.text('Continue with Google'));
      await tester.pumpAndSettle();

      expect(find.text('Product Design Sync'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      container.dispose();

      final restoredContainer = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
        ],
      );
      addTearDown(restoredContainer.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: restoredContainer,
          child: const MeetCloneApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Product Design Sync'), findsOneWidget);
    },
  );

  testWidgets(
    'LoginScreen handles cancel silently, shows error SnackBar, stays dark, and adapts without overflow',
    (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final fakeRepo = _FakeAuthRepository();
      addTearDown(fakeRepo.dispose);

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          authRepositoryProvider.overrideWithValue(fakeRepo),
        ],
      );
      addTearDown(container.dispose);

      for (final size in const [
        Size(390, 844),
        Size(844, 390),
        Size(1024, 768),
      ]) {
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: MediaQuery(
                data: MediaQueryData(
                  size: size,
                  disableAnimations: true,
                ),
                child: const LoginScreen(),
              ),
            ),
          ),
        );
        await tester.pump();
        expect(tester.takeException(), isNull);
        final scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
        expect(scaffold.backgroundColor, AppColors.darkSurface);
        expect(find.text('Meet Clone'), findsOneWidget);
        expect(find.text('Video meetings, anywhere'), findsOneWidget);
        expect(find.text('Continue with Google'), findsOneWidget);
      }

      fakeRepo.nextResult = const Success(null);
      await tester.tap(find.text('Continue with Google'));
      await tester.pump();
      await tester.pump();
      expect(find.byType(SnackBar), findsNothing);

      fakeRepo.nextResult = const Failure(NetworkException());
      await tester.tap(find.text('Continue with Google'));
      await tester.pump();
      await tester.pump();
      expect(find.text(NetworkException.defaultMessage), findsOneWidget);
    },
  );

  testWidgets(
    'InCallScreen renders without overflow and supports local tile pin',
    (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
        ],
      );

      container.read(meetingSessionProvider.notifier).state =
          const MeetingSessionState(
            meetingId: 'm-1',
            code: 'abc-defg-hij',
            title: 'Design Review',
            participants: [
              MeetingParticipant(
                meetingId: 'm-1',
                userId: 'p-self',
                status: 'admitted',
                displayName: 'You',
                email: 'you@example.com',
                isSelf: true,
              ),
              MeetingParticipant(
                meetingId: 'm-1',
                userId: 'p-1',
                status: 'admitted',
                displayName: 'Alex Morgan',
                email: 'alex@example.com',
                isSpeaking: true,
              ),
              MeetingParticipant(
                meetingId: 'm-1',
                userId: 'p-2',
                status: 'admitted',
                displayName: 'Sam Rivera',
                email: 'sam@example.com',
              ),
            ],
          );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: InCallScreen(code: 'abc-defg-hij'),
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.text('Camera off'), findsNothing);
      expect(find.text('Alex Morgan'), findsOneWidget);
      expect(find.text('Sam Rivera'), findsOneWidget);

      container.read(pinnedParticipantControllerProvider.notifier).pin('p-1');
      await tester.pump();
      expect(find.text('Alex Morgan'), findsOneWidget);
      expect(find.text('Sam Rivera'), findsNothing);
      expect(find.byIcon(Icons.push_pin_rounded), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 100));
      container.dispose();
    },
  );

  testWidgets('HomeScreen renders empty state when listOpenMeetings returns empty', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();

    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        meetingRepositoryProvider.overrideWithValue(_EmptyMeetingRepository()),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: HomeScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('No upcoming meetings'), findsOneWidget);
  });

  test('MockCallStore enforces lifecycle, host mute/remove, and waiting room', () {
    final store = MockCallStore();
    final hostMeeting = store.createInstantMeeting(
      hostId: 'host-1',
      hostName: 'Host User',
    );

    final previewBeforeJoin = store.getPreview(
      hostMeeting.code,
      currentUserId: 'guest-1',
    );
    expect(previewBeforeJoin.hostInCall, isFalse);
    expect(previewBeforeJoin.previewParticipants, isEmpty);

    final hostJoin = store.requestJoin(
      hostMeeting.code,
      userId: 'host-1',
      displayName: 'Host User',
      email: 'host@example.com',
    );
    expect(hostJoin.isAdmitted, isTrue);

    final guestReq = store.requestJoin(
      hostMeeting.code,
      userId: 'guest-1',
      displayName: 'Guest User',
      email: 'guest@example.com',
    );
    expect(guestReq.isWaiting, isTrue);

    store.admit(hostMeeting.id, 'guest-1', callerUserId: 'host-1');
    expect(store.admittedFor(hostMeeting.id, 'host-1').length, 2);

    store.updateMyState(hostMeeting.id, 'guest-1', isMuted: true);
    expect(store.myRowFor(hostMeeting.id, 'guest-1')?.isMuted, isTrue);
    expect(
      store.myRowFor(hostMeeting.id, 'guest-1')?.mutedByHostAt,
      isNull,
    );

    store.updateMyState(hostMeeting.id, 'guest-1', isMuted: false);
    store.hostMute(hostMeeting.id, 'guest-1', callerUserId: 'host-1');
    expect(
      store.myRowFor(hostMeeting.id, 'guest-1')?.isMuted,
      isTrue,
    );
    expect(
      store.myRowFor(hostMeeting.id, 'guest-1')?.mutedByHostAt,
      isNotNull,
    );

    final parsedParticipant = MeetingParticipant.fromJson({
      'meeting_id': 'm-json',
      'user_id': 'u-json',
      'muted_by_host_at': '2026-01-01T00:00:00Z',
    });
    expect(parsedParticipant.mutedByHostAt, isNotNull);

    store.removeParticipant(hostMeeting.id, 'guest-1', callerUserId: 'host-1');
    expect(store.myRowFor(hostMeeting.id, 'guest-1')?.isDenied, isTrue);

    store.leaveMeeting(hostMeeting.id, 'host-1');
    expect(
      store
          .listOpenMeetings(currentUserId: 'host-1')
          .any((m) => m.id == hostMeeting.id && m.isLive),
      isTrue,
    );

    store.endMeeting(hostMeeting.id);
    expect(
      store
          .listOpenMeetings(currentUserId: 'host-1')
          .any((m) => m.id == hostMeeting.id),
      isFalse,
    );
    expect(
      () => store.getPreview(hostMeeting.code, currentUserId: 'guest-1'),
      throwsA(isA<ValidationException>()),
    );
  });

  test('Moderation failure keeps database state in MeetingSessionNotifier', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        moderationRepositoryProvider.overrideWithValue(
          const _FailingModerationRepository(),
        ),
      ],
    );
    addTearDown(container.dispose);

    final store = container.read(mockCallStoreProvider);
    final meeting = store.createInstantMeeting(
      hostId: 'u-mock',
      hostName: 'Host',
    );
    store.requestJoin(
      meeting.code,
      userId: 'u-mock',
      displayName: 'Host',
      email: 'host@example.com',
    );
    store.requestJoin(
      meeting.code,
      userId: 'guest-2',
      displayName: 'Guest',
      email: 'guest2@example.com',
    );
    store.admit(meeting.id, 'guest-2', callerUserId: 'u-mock');

    final sessionNotifier = container.read(meetingSessionProvider.notifier);
    sessionNotifier.state = MeetingSessionState(
      meetingId: meeting.id,
      code: meeting.code,
      isHost: true,
    );

    final warning = await sessionNotifier.hostMuteParticipant('guest-2');
    expect(warning, isNotNull);
    expect(store.myRowFor(meeting.id, 'guest-2')?.isMuted, isTrue);
  });

  testWidgets(
    'ParticipantsSheet shows 3-dot menu only for host on non-self rows',
    (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      const participants = [
        MeetingParticipant(
          meetingId: 'm-1',
          userId: 'u-host',
          status: 'admitted',
          displayName: 'Host User',
          email: 'host@example.com',
          isHost: true,
        ),
        MeetingParticipant(
          meetingId: 'm-1',
          userId: 'u-guest',
          status: 'admitted',
          displayName: 'Guest User',
          email: 'guest@example.com',
        ),
      ];

      final hostContainer = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          authControllerProvider.overrideWith(
            () => _FixedAuthController(
              const Profile(id: 'u-host', displayName: 'Host User'),
            ),
          ),
          meetingStatusProvider('m-1').overrideWith(
            (ref) => Stream.value(
              const Meeting(
                id: 'm-1',
                code: 'abc-defg-hij',
                title: 'Sync',
                hostId: 'u-host',
              ),
            ),
          ),
          waitingRequestsProvider(
            'm-1',
          ).overrideWith((ref) => Stream.value(const <MeetingParticipant>[])),
        ],
      );
      addTearDown(hostContainer.dispose);
      await hostContainer.read(authControllerProvider.future);
      hostContainer.read(meetingSessionProvider.notifier).state =
          const MeetingSessionState(
            meetingId: 'm-1',
            code: 'abc-defg-hij',
            title: 'Sync',
            isHost: false,
            participants: participants,
          );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: hostContainer,
          child: const MaterialApp(
            home: Scaffold(body: ParticipantsSheet()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.more_vert_rounded), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();

      final guestContainer = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          authControllerProvider.overrideWith(
            () => _FixedAuthController(
              const Profile(id: 'u-guest', displayName: 'Guest User'),
            ),
          ),
          meetingStatusProvider('m-1').overrideWith(
            (ref) => Stream.value(
              const Meeting(
                id: 'm-1',
                code: 'abc-defg-hij',
                title: 'Sync',
                hostId: 'u-host',
              ),
            ),
          ),
          waitingRequestsProvider(
            'm-1',
          ).overrideWith((ref) => Stream.value(const <MeetingParticipant>[])),
        ],
      );
      addTearDown(guestContainer.dispose);
      await guestContainer.read(authControllerProvider.future);
      guestContainer.read(meetingSessionProvider.notifier).state =
          const MeetingSessionState(
            meetingId: 'm-1',
            code: 'abc-defg-hij',
            title: 'Sync',
            participants: participants,
          );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          key: const ValueKey('guest-scope'),
          container: guestContainer,
          child: const MaterialApp(
            home: Scaffold(body: ParticipantsSheet()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.more_vert_rounded), findsNothing);
    },
  );

  test('QrPayload encodes and parses payloads cleanly', () {
    expect(QrPayload.encode('abc-defg-hij'), 'meetclone://join/abc-defg-hij');
    expect(QrPayload.encode('  ABC-DEFG-HIJ '), 'meetclone://join/abc-defg-hij');

    expect(QrPayload.parse('meetclone://join/abc-defg-hij'), 'abc-defg-hij');
    expect(
      QrPayload.parse('  MEETCLONE://JOIN/ABC-DEFG-HIJ/  '),
      'abc-defg-hij',
    );
    expect(QrPayload.parse('  ABC-DEFG-HIJ  '), 'abc-defg-hij');
    expect(QrPayload.parse('abc-defg-hij'), 'abc-defg-hij');

    expect(QrPayload.parse(null), isNull);
    expect(QrPayload.parse(''), isNull);
    expect(QrPayload.parse('https://example.com'), isNull);
    expect(QrPayload.parse('https://example.com/abc-defg-hij'), isNull);
    expect(QrPayload.parse('tel:123-4567-890'), isNull);
    expect(QrPayload.parse('meetclone://other/abc-defg-hij'), isNull);
    expect(QrPayload.parse('meetclone://join/invalid'), isNull);
  });

  testWidgets(
    'MeetingQrSheet renders without overflow in portrait and landscape and JoinWithCodeScreen shows Scan QR code',
    (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final container = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      );
      addTearDown(container.dispose);

      for (final size in const [Size(390, 844), Size(844, 390)]) {
        await tester.pumpWidget(
          MediaQuery(
            data: MediaQueryData(size: size),
            child: const MaterialApp(
              home: Scaffold(
                body: MeetingQrSheet(
                  code: 'abc-defg-hij',
                  title: 'Design Sync',
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        expect(tester.takeException(), isNull);
        expect(find.text('Scan this to join'), findsOneWidget);
        expect(find.text('Design Sync'), findsOneWidget);
        expect(find.text('abc-defg-hij'), findsOneWidget);
        expect(find.text('Copy code'), findsOneWidget);
        expect(find.text('Share'), findsOneWidget);
      }

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: JoinWithCodeScreen()),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.text('Scan QR code'), findsOneWidget);
    },
  );

  test('SoundService preloads, configures non-exclusive audio context, rate-limits, and respects toggle', () async {
    var enabled = true;
    var now = DateTime(2026, 1, 1, 12, 0, 0);
    final backend = _FakeSoundBackend();
    final service = SoundService(
      isEnabled: () => enabled,
      backend: backend,
      clock: () => now,
    );

    await service.playParticipantChange();
    expect(backend.played, isEmpty);

    await service.preload(isSpeakerOn: true);
    expect(service.isActive, isTrue);
    expect(
      backend.prepared[CallSoundEffect.participantChange]?.assetPath,
      AssetPaths.soundParticipantChange,
    );
    expect(
      backend.prepared[CallSoundEffect.participantChange]?.volume,
      SoundService.participantChangeVolume,
    );
    expect(
      backend.prepared[CallSoundEffect.joinRequest]?.assetPath,
      AssetPaths.soundJoinRequest,
    );
    expect(
      backend.prepared[CallSoundEffect.joinRequest]?.volume,
      SoundService.joinRequestVolume,
    );

    final ctx = SoundService.buildCallAudioContext(isSpeakerOn: true);
    expect(ctx.android.audioFocus, AndroidAudioFocus.none);
    expect(
      ctx.android.usageType,
      AndroidUsageType.voiceCommunicationSignalling,
    );
    expect(ctx.iOS.category, AVAudioSessionCategory.playAndRecord);
    expect(ctx.iOS.options, contains(AVAudioSessionOptions.mixWithOthers));

    await service.playParticipantChange();
    now = now.add(const Duration(milliseconds: 200));
    await service.playParticipantChange();
    await service.playJoinRequest();
    expect(backend.played, [
      CallSoundEffect.participantChange,
      CallSoundEffect.joinRequest,
    ]);

    now = now.add(const Duration(milliseconds: 500));
    await service.playParticipantChange();
    expect(backend.played, [
      CallSoundEffect.participantChange,
      CallSoundEffect.joinRequest,
      CallSoundEffect.participantChange,
    ]);

    enabled = false;
    now = now.add(const Duration(seconds: 1));
    await service.playParticipantChange();
    expect(backend.played.length, 3);

    backend.throwOnPlay = true;
    enabled = true;
    now = now.add(const Duration(seconds: 1));
    await expectLater(service.playParticipantChange(), completes);

    await service.disposePlayers();
    expect(service.isActive, isFalse);
    expect(backend.disposedCount, 1);
  });

  testWidgets('SettingsScreen toggles and persists soundEffectsEnabled', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final container = ProviderContainer(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
    );
    addTearDown(container.dispose);

    expect(container.read(settingsProvider).soundEffectsEnabled, isTrue);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: SettingsScreen()),
      ),
    );
    await tester.pumpAndSettle();

    final switchTile = find.widgetWithText(SwitchListTile, 'Sound effects');
    expect(switchTile, findsOneWidget);
    expect(
      find.text('Play sounds when people join, leave, or ask to join'),
      findsOneWidget,
    );

    await tester.scrollUntilVisible(switchTile, 200);
    await tester.ensureVisible(switchTile);
    await tester.pumpAndSettle();
    await tester.tap(switchTile);
    await tester.pumpAndSettle();

    expect(container.read(settingsProvider).soundEffectsEnabled, isFalse);
    expect(prefs.getBool('settings_sound_effects_enabled'), isFalse);
  });

  testWidgets('InCallScreen plays joinRequest sound only for new waiting users on host', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final backend = _FakeSoundBackend();
    final soundService = SoundService(isEnabled: () => true, backend: backend);
    final waitingController =
        StreamController<List<MeetingParticipant>>.broadcast();
    addTearDown(waitingController.close);

    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        soundServiceProvider.overrideWithValue(soundService),
        waitingRequestsProvider('m-1').overrideWith((_) => waitingController.stream),
        meetingStatusProvider('m-1').overrideWith(
          (_) => Stream.value(
            const Meeting(
              id: 'm-1',
              code: 'abc-defg-hij',
              title: 'Design Review',
              hostId: 'u-host',
              status: 'live',
            ),
          ),
        ),
      ],
    );

    container.read(meetingSessionProvider.notifier).state =
        const MeetingSessionState(
          meetingId: 'm-1',
          code: 'abc-defg-hij',
          title: 'Design Review',
          hostId: 'u-host',
          isHost: true,
          participants: [
            MeetingParticipant(
              meetingId: 'm-1',
              userId: 'u-host',
              status: 'admitted',
              displayName: 'Host',
              isHost: true,
              isSelf: true,
            ),
          ],
        );

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: InCallScreen(code: 'abc-defg-hij')),
      ),
    );
    await tester.pump();

    waitingController.add(const [
      MeetingParticipant(
        meetingId: 'm-1',
        userId: 'w-existing',
        status: 'waiting',
        displayName: 'Existing Guest',
      ),
    ]);
    await tester.pump();
    expect(backend.played, isEmpty);

    waitingController.add(const [
      MeetingParticipant(
        meetingId: 'm-1',
        userId: 'w-existing',
        status: 'waiting',
        displayName: 'Existing Guest',
      ),
      MeetingParticipant(
        meetingId: 'm-1',
        userId: 'w-new',
        status: 'waiting',
        displayName: 'New Guest',
      ),
    ]);
    await tester.pump();
    expect(backend.played, [CallSoundEffect.joinRequest]);

    waitingController.add(const [
      MeetingParticipant(
        meetingId: 'm-1',
        userId: 'w-existing',
        status: 'waiting',
        displayName: 'Existing Guest',
      ),
    ]);
    await tester.pump();
    expect(backend.played, [CallSoundEffect.joinRequest]);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 100));
    container.dispose();
  });

  test('Themes configure CupertinoPageTransitionsBuilder for every platform', () {
    for (final theme in [AppTheme.lightTheme, AppTheme.darkTheme]) {
      for (final platform in TargetPlatform.values) {
        expect(
          theme.pageTransitionsTheme.builders[platform],
          isA<CupertinoPageTransitionsBuilder>(),
        );
      }
    }
  });

  testWidgets(
    'AccountPopup opens from Home avatar, handles Settings/pop without Home refetch, handles Sign out failure & reset',
    (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final countingRepo = _CountingMeetingRepository();
      final authRepo = _FakeAuthRepository();
      authRepo.nextResult = const Success(
        Profile(
          id: 'u-google',
          displayName: 'Alex Morgan',
          email: 'alex.morgan@gmail.com',
        ),
      );
      addTearDown(authRepo.dispose);

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          authRepositoryProvider.overrideWithValue(authRepo),
          meetingRepositoryProvider.overrideWithValue(countingRepo),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MeetCloneApp(),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      await tester.tap(find.text('Continue with Google'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pump();

      expect(countingRepo.listOpenMeetingsCalls, 1);

      final rootNav = tester.state<NavigatorState>(find.byType(Navigator).first);
      expect(
        rootNav.widget.pages.last,
        isA<CustomTransitionPage<dynamic>>().having(
          (p) => p.transitionDuration,
          'transitionDuration',
          const Duration(milliseconds: 250),
        ),
      );

      await tester.tap(find.text('Join with a code'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('Join with a code'), findsWidgets);
      expect(rootNav.widget.pages.last, isA<CupertinoPage<dynamic>>());

      rootNav.pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(countingRepo.listOpenMeetingsCalls, 1);

      container.read(meetingSessionProvider.notifier).state =
          const MeetingSessionState(meetingId: 'm-prev', code: 'abc-defg-hij');

      await tester.tap(find.byTooltip('Account'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Hi, Alex!'), findsOneWidget);
      expect(find.text('Alex Morgan'), findsOneWidget);
      expect(find.text('alex.morgan@gmail.com'), findsOneWidget);

      await tester.tap(find.text('Settings'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('Audio & Video Defaults'), findsOneWidget);
      expect(rootNav.widget.pages.last, isA<CupertinoPage<dynamic>>());

      tester.state<NavigatorState>(find.byType(Navigator).first).pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(countingRepo.listOpenMeetingsCalls, 1);

      await tester.tap(find.byTooltip('Account'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      authRepo.signOutResult = const Failure(NetworkException());
      await tester.tap(find.text('Sign out'));
      await tester.pump();
      await tester.pump();

      expect(find.text('Hi, Alex!'), findsOneWidget);
      expect(find.text(NetworkException.defaultMessage), findsOneWidget);

      authRepo.signOutResult = const Success(null);
      await tester.tap(find.text('Sign out'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text('Hi, Alex!'), findsNothing);
      expect(find.text('Continue with Google'), findsOneWidget);
      expect(container.read(meetingSessionProvider).meetingId, isEmpty);
      expect(
        container.read(upcomingMeetingsProvider).asData?.value ?? const [],
        isEmpty,
      );
    },
  );

  testWidgets('InCallScreen PopScope intercepts back and opens host leave/end dialog', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();

    final container = ProviderContainer(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
    );

    container.read(meetingSessionProvider.notifier).state =
        const MeetingSessionState(
          meetingId: 'm-1',
          code: 'abc-defg-hij',
          title: 'Design Review',
          isHost: true,
          participants: [
            MeetingParticipant(
              meetingId: 'm-1',
              userId: 'u-host',
              status: 'admitted',
              displayName: 'Host',
              isHost: true,
              isSelf: true,
            ),
          ],
        );

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: InCallScreen(code: 'abc-defg-hij')),
      ),
    );
    await tester.pump();

    await Navigator.of(tester.element(find.byType(Scaffold))).maybePop();
    await tester.pumpAndSettle();

    expect(find.text('End this meeting?'), findsOneWidget);
    await tester.tap(find.text('Just leave'));
    await tester.pump();

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 100));
    container.dispose();
  });

  testWidgets(
    'Home navigation drawer opens, closes on back, navigates to Settings/Privacy/Help with CupertinoPage, and renders cleanly in landscape and dark mode',
    (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      PackageInfo.setMockInitialValues(
        appName: 'Meet Clone',
        packageName: 'com.example.meet_clone',
        version: '2.4.1',
        buildNumber: '42',
        buildSignature: '',
      );

      final authRepo = _FakeAuthRepository();
      authRepo.nextResult = const Success(
        Profile(
          id: 'u-google',
          displayName: 'Alex Morgan',
          email: 'alex.morgan@gmail.com',
        ),
      );
      addTearDown(authRepo.dispose);

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          authRepositoryProvider.overrideWithValue(authRepo),
          meetingRepositoryProvider.overrideWithValue(_EmptyMeetingRepository()),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MeetCloneApp(),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      final router = container.read(appRouterProvider);
      router.go(RouteNames.privacyPath);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('Continue with Google'), findsOneWidget);

      await tester.tap(find.text('Continue with Google'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pump();

      final menuFinder = find.byTooltip('Menu');
      expect(menuFinder, findsOneWidget);
      expect(find.bySemanticsLabel('Menu'), findsWidgets);

      await tester.tap(menuFinder);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.byType(Drawer), findsOneWidget);
      expect(find.text('Version 2.4.1'), findsOneWidget);
      expect(find.text('Privacy'), findsOneWidget);
      expect(find.text('Help & feedback'), findsOneWidget);

      final scaffoldElement = tester.element(
        find.byWidgetPredicate((w) => w is Scaffold && w.drawer != null),
      );
      final scaffoldState = tester.state<ScaffoldState>(
        find.byElementPredicate((e) => e == scaffoldElement),
      );
      expect(scaffoldState.isDrawerOpen, isTrue);

      await Navigator.of(scaffoldElement).maybePop();
      await tester.pumpAndSettle();
      expect(scaffoldState.isDrawerOpen, isFalse);
      expect(find.text('No upcoming meetings'), findsOneWidget);

      final rootNav = tester.state<NavigatorState>(find.byType(Navigator).first);

      await tester.tap(menuFinder);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('Privacy'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 600));
      expect(rootNav.widget.pages.last, isA<CupertinoPage<dynamic>>());
      expect(find.text('Last updated: December 4, 2026'), findsOneWidget);
      expect(find.textContaining(AppConstants.feedbackEmail), findsWidgets);

      rootNav.pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(scaffoldState.isDrawerOpen, isFalse);

      await tester.tap(menuFinder);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('Help & feedback'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 600));
      expect(rootNav.widget.pages.last, isA<CupertinoPage<dynamic>>());
      expect(find.text('Frequently asked questions'), findsOneWidget);

      rootNav.pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(scaffoldState.isDrawerOpen, isFalse);

      await container
          .read(themeModeProvider.notifier)
          .setThemeMode(ThemeMode.dark);
      await tester.binding.setSurfaceSize(const Size(844, 390));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pump();
      await tester.tap(menuFinder);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.takeException(), isNull);
      expect(find.text('Version 2.4.1'), findsOneWidget);
    },
  );

  testWidgets(
    'PrivacyScreen renders content cleanly without overflow in light and dark modes',
    (WidgetTester tester) async {
      for (final theme in [AppTheme.lightTheme, AppTheme.darkTheme]) {
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: const PrivacyScreen(),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('Last updated: December 4, 2026'), findsOneWidget);
        expect(
          find.textContaining('automatically deleted 7 days'),
          findsOneWidget,
        );
        expect(
          find.text('Contact: ${AppConstants.feedbackEmail}'),
          findsOneWidget,
        );
      }
    },
  );

  testWidgets(
    'HelpFeedbackScreen expands all FAQs, formats mailto URI, and copies email on fallback',
    (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      PackageInfo.setMockInitialValues(
        appName: 'Meet Clone',
        packageName: 'com.example.meet_clone',
        version: '3.1.4',
        buildNumber: '12',
        buildSignature: '',
      );

      String? copiedText;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (MethodCall call) async {
          if (call.method == 'Clipboard.setData') {
            final args = call.arguments as Map<dynamic, dynamic>;
            copiedText = args['text'] as String?;
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );

      final launchedUris = <Uri>[];
      var shouldLaunchSucceed = true;

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          mailLauncherProvider.overrideWithValue((Uri uri) async {
            launchedUris.add(uri);
            return shouldLaunchSucceed;
          }),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const HelpFeedbackScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      const faqPairs = [
        (
          'How do I join a meeting?',
          'Tap Join with a code on Home, then type the meeting code or tap Scan QR code on the Join screen.',
        ),
        (
          'Why do I have to wait after I ask to join?',
          'The host must admit you before you enter the meeting.',
        ),
        (
          'What is the difference between leaving and ending a meeting?',
          'Leaving keeps the meeting open and the host can rejoin from Home under Ongoing. Ending closes the meeting for everyone.',
        ),
        (
          'How do I pin someone?',
          'Open the three-dot menu on their video tile and choose Pin. Only you see the pinned tile.',
        ),
        (
          'Camera or microphone is not working.',
          "Check camera and microphone permissions in your phone's settings, then rejoin the meeting.",
        ),
        (
          'How do I share my meeting?',
          'Copy the meeting code, share it, or show the QR code from the ongoing meeting menu on Home, the lobby, or the in-call menu.',
        ),
        (
          'How do I sign out?',
          'Tap your photo at the top right of Home, then tap Sign out.',
        ),
      ];
      for (final (question, answer) in faqPairs) {
        final qFinder = find.text(question);
        await tester.scrollUntilVisible(qFinder, 200);
        await tester.tap(qFinder);
        await tester.pumpAndSettle();
        expect(find.text(answer), findsOneWidget);
      }

      final buttonFinder = find.text('Send feedback by email');
      await tester.scrollUntilVisible(buttonFinder, 200);
      await tester.ensureVisible(buttonFinder);
      await tester.pumpAndSettle();

      await tester.tap(buttonFinder);
      await tester.pumpAndSettle();

      expect(launchedUris.length, 1);
      final uri = launchedUris.single;
      expect(uri.scheme, 'mailto');
      expect(uri.path, AppConstants.feedbackEmail);
      expect(uri.queryParameters['subject'], 'Feedback for Meet Clone');
      expect(uri.queryParameters['body'], contains('---'));
      expect(uri.queryParameters['body'], contains('3.1.4'));

      shouldLaunchSucceed = false;
      await tester.tap(buttonFinder);
      await tester.pumpAndSettle();

      expect(copiedText, AppConstants.feedbackEmail);
      expect(find.text('Email address copied'), findsOneWidget);
    },
  );

  testWidgets(
    'InCallScreen replaces Present with Chat button, shows unread badge capped at 9+, clears on open, and survives rotation',
    (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final chatRepo = _FakeChatRepository();
      addTearDown(chatRepo.dispose);

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          chatRepositoryProvider.overrideWithValue(chatRepo),
        ],
      );

      container.read(meetingSessionProvider.notifier).state =
          const MeetingSessionState(
            meetingId: 'm-chat',
            code: 'abc-defg-hij',
            title: 'Standup',
            participants: [
              MeetingParticipant(
                meetingId: 'm-chat',
                userId: 'p-self',
                status: 'admitted',
                displayName: 'You',
                isSelf: true,
              ),
            ],
          );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: InCallScreen(code: 'abc-defg-hij')),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      expect(find.byTooltip('Present screen'), findsNothing);
      expect(find.byTooltip('In-call messages'), findsOneWidget);

      await tester.tap(find.byTooltip('More options'));
      await tester.pumpAndSettle();
      expect(find.text('In-call messages'), findsNothing);
      await Navigator.of(tester.element(find.byType(Scaffold))).maybePop();
      await tester.pumpAndSettle();

      chatRepo.emit(const []);
      await tester.pump();

      final t0 = DateTime.utc(2026, 12, 4, 10, 0, 0);
      chatRepo.emit([
        ChatMessage(
          id: 'self-1',
          meetingId: 'm-chat',
          userId: 'p-self',
          body: 'My own message',
          createdAt: t0,
          isSelf: true,
        ),
      ]);
      await tester.pump();
      expect(container.read(meetingChatControllerProvider).unreadCount, 0);

      final incoming = List<ChatMessage>.generate(
        10,
        (i) => ChatMessage(
          id: 'r-$i',
          meetingId: 'm-chat',
          userId: 'p-other',
          senderName: 'Alex',
          body: 'Msg $i',
          createdAt: t0.add(Duration(seconds: i + 1)),
        ),
      );
      chatRepo.emit(incoming);
      await tester.pump();
      await tester.pump();

      expect(container.read(meetingChatControllerProvider).unreadCount, 10);
      expect(find.text('9+'), findsOneWidget);

      await tester.binding.setSurfaceSize(const Size(844, 390));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.text('9+'), findsOneWidget);

      await tester.tap(find.byTooltip('In-call messages'));
      await tester.pumpAndSettle();
      expect(container.read(meetingChatControllerProvider).unreadCount, 0);
      expect(find.text('Msg 0'), findsOneWidget);

      await Navigator.of(tester.element(find.byType(Scaffold))).maybePop();
      await tester.pumpAndSettle();

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 100));
      container.dispose();
    },
  );

  testWidgets(
    'InCallChatSheet sends optimistically, handles rapid send, dedupes by id, retries with same id, and deletes failed',
    (WidgetTester tester) async {
      await initializeDateFormatting();
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final chatRepo = _FakeChatRepository();
      addTearDown(chatRepo.dispose);

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          chatRepositoryProvider.overrideWithValue(chatRepo),
        ],
      );
      container.read(meetingSessionProvider.notifier).state =
          const MeetingSessionState(
            meetingId: 'm-opt',
            code: 'abc-defg-hij',
            title: 'Chat Test',
          );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: Scaffold(body: InCallChatSheet(code: 'abc-defg-hij')),
          ),
        ),
      );
      chatRepo.emit(const []);
      await tester.pump();

      final pendingSend1 = Completer<Result<ChatMessage>>();
      final pendingSend2 = Completer<Result<ChatMessage>>();
      chatRepo.queuedResults.addAll([pendingSend1.future, pendingSend2.future]);

      await tester.enterText(find.byType(TextField), 'First fast msg');
      await tester.pump();
      await tester.tap(find.byTooltip('Send'));
      await tester.pump();

      final fieldAfterFirst = tester.widget<TextField>(find.byType(TextField));
      expect(fieldAfterFirst.controller?.text, isEmpty);
      expect(find.text('First fast msg'), findsOneWidget);
      expect(find.byIcon(Icons.access_time_rounded), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'Second fast msg');
      await tester.pump();
      await tester.tap(find.byTooltip('Send'));
      await tester.pump();
      expect(find.text('Second fast msg'), findsOneWidget);
      expect(find.byIcon(Icons.access_time_rounded), findsNWidgets(2));
      expect(chatRepo.sentIds.length, 2);
      final id1 = chatRepo.sentIds[0];
      final id2 = chatRepo.sentIds[1];

      final confirmed1 = ChatMessage(
        id: id1,
        meetingId: 'm-opt',
        userId: 'p-self',
        body: 'First fast msg',
        createdAt: DateTime.now(),
        senderName: 'You',
        isSelf: true,
      );
      chatRepo.emit([confirmed1]);
      pendingSend1.complete(Success(confirmed1));
      pendingSend2.complete(
        const Failure(NetworkException(message: 'Offline')),
      );
      await tester.pumpAndSettle();

      expect(
        container.read(meetingChatControllerProvider).messages.where((m) => m.id == id1).length,
        1,
      );
      expect(find.byIcon(Icons.check_rounded), findsOneWidget);
      expect(find.byIcon(Icons.error_outline_rounded), findsOneWidget);

      await tester.tap(find.text('Second fast msg'));
      await tester.pumpAndSettle();
      expect(find.text('Message not sent'), findsOneWidget);

      final retryCompleter = Completer<Result<ChatMessage>>();
      chatRepo.queuedResults.add(retryCompleter.future);
      await tester.tap(find.text('Retry'));
      await tester.pump();
      expect(chatRepo.sentIds.last, id2);
      retryCompleter.complete(const Failure(NetworkException(message: 'Offline')));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Second fast msg'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(find.text('Second fast msg'), findsNothing);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      container.dispose();
    },
  );

  test('Timezones convert UTC server timestamps to local DateTime and format Started / Scheduled times accurately', () async {
    await initializeDateFormatting();

    final parsedUtc = parseServerTimestamp('2026-12-04T14:30:00+00:00');
    expect(parsedUtc.isUtc, isFalse);
    expect(
      parsedUtc.millisecondsSinceEpoch,
      DateTime.utc(2026, 12, 4, 14, 30, 0).millisecondsSinceEpoch,
    );
    expect(serializeUtcTimestamp(parsedUtc), '2026-12-04T14:30:00.000Z');

    final preview = MeetingPreview.fromJson({
      'id': 'm-tz',
      'code': 'abc-defg-hij',
      'title': 'TZ Check',
      'status': 'live',
      'host_id': 'u-1',
      'created_at': '2026-12-04T09:15:00+00:00',
      'scheduled_at': null,
    });
    expect(preview.createdAt?.isUtc, isFalse);
    expect(
      preview.createdAt?.millisecondsSinceEpoch,
      DateTime.utc(2026, 12, 4, 9, 15, 0).millisecondsSinceEpoch,
    );

    final now = DateTime.now();
    final todayAt230PmLocal = DateTime(now.year, now.month, now.day, 14, 30);
    final instantMeeting = OpenMeeting.fromJson({
      'id': 'm-live',
      'code': 'abc-defg-hij',
      'title': 'Quick Sync',
      'status': 'live',
      'is_instant': true,
      'created_at': todayAt230PmLocal.toUtc().toIso8601String(),
      'host_id': 'u-1',
    });
    expect(instantMeeting.createdAt?.isUtc, isFalse);
    expect(
      Formatters.formatOpenMeetingTime(
        instantMeeting,
        use24Hour: false,
        locale: 'en_US',
      ),
      matches(RegExp(r'^Started 2:30[\s\u202f]PM$')),
    );
    expect(
      Formatters.formatOpenMeetingTime(
        instantMeeting,
        use24Hour: true,
        locale: 'en_US',
      ),
      'Started 14:30',
    );

    final tomorrowAt9AmLocal = DateTime(now.year, now.month, now.day + 1, 9, 5);
    final scheduledTomorrow = OpenMeeting(
      id: 'm-sched',
      code: 'xyz-abcd-efg',
      title: 'Morning Review',
      status: 'scheduled',
      isInstant: false,
      scheduledAt: tomorrowAt9AmLocal,
      hostId: 'u-1',
    );
    expect(
      Formatters.formatOpenMeetingTime(
        scheduledTomorrow,
        use24Hour: false,
        locale: 'en_US',
      ),
      matches(RegExp(r'^Tomorrow, 9:05[\s\u202f]AM$')),
    );
  });

  testWidgets(
    'ParticipantVideoTile uses callBackground without pale outline and LobbyScreen renders initialPreview immediately',
    (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final container = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.callTheme,
          home: const Scaffold(
            body: Center(
              child: SizedBox(
                width: 240,
                height: 320,
                child: ParticipantVideoTile(
                  participant: MeetingParticipant(
                    meetingId: 'm-1',
                    userId: 'p-1',
                    status: 'admitted',
                    displayName: 'Alex Morgan',
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      final containerWidget = tester.widget<Container>(
        find.descendant(
          of: find.byType(ParticipantVideoTile),
          matching: find.byType(Container),
        ).first,
      );
      expect(containerWidget.clipBehavior, Clip.hardEdge);
      final decoration = containerWidget.decoration! as BoxDecoration;
      expect(decoration.color, AppColors.callBackground);
      expect(decoration.border, isNull);

      const preview = MeetingPreview(
        id: 'm-lobby',
        code: 'abc-defg-hij',
        title: 'Instant Sync',
        status: 'live',
        hostId: 'u-mock',
        hostName: 'Alex Morgan',
      );
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: LobbyScreen(code: 'abc-defg-hij', initialPreview: preview),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Instant Sync'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      await tester.pump(const Duration(milliseconds: 150));
    },
  );
}

class _CountingMeetingRepository extends _EmptyMeetingRepository {
  int listOpenMeetingsCalls = 0;

  @override
  Future<Result<List<OpenMeeting>>> listOpenMeetings() async {
    listOpenMeetingsCalls++;
    return const Success(<OpenMeeting>[]);
  }
}

class _FakeAuthRepository implements AuthRepository {
  final StreamController<Profile?> _controller =
      StreamController<Profile?>.broadcast();
  Result<Profile?> nextResult = const Success(null);
  Result<void> signOutResult = const Success(null);
  Profile? _current;

  @override
  Profile? get currentUser => _current;

  @override
  Stream<Profile?> get authStateChanges => _controller.stream;

  @override
  Future<Result<Profile?>> signInWithGoogle() async {
    return nextResult.when(
      success: (profile) {
        if (profile != null) {
          _current = profile;
          _controller.add(profile);
        }
        return Success(profile);
      },
      failure: Failure.new,
    );
  }

  @override
  Future<Result<void>> signOut() async {
    return signOutResult.when(
      success: (_) {
        _current = null;
        _controller.add(null);
        return const Success(null);
      },
      failure: Failure.new,
    );
  }

  @override
  Future<Result<Profile?>> getCurrentUser() async => Success(_current);

  void dispose() {
    _controller.close();
  }
}

class _FakeSoundBackend implements SoundEffectBackend {
  final Map<CallSoundEffect, ({String assetPath, double volume})> prepared =
      {};
  final List<CallSoundEffect> played = [];
  int disposedCount = 0;
  bool throwOnPlay = false;

  @override
  Future<void> prepare(
    CallSoundEffect effect, {
    required String assetPath,
    required double volume,
    required AudioContext context,
  }) async {
    prepared[effect] = (assetPath: assetPath, volume: volume);
  }

  @override
  Future<void> updateContext(AudioContext context) async {}

  @override
  Future<void> play(CallSoundEffect effect) async {
    if (throwOnPlay) {
      throw StateError('Audio failure');
    }
    played.add(effect);
  }

  @override
  Future<void> dispose() async {
    disposedCount++;
  }
}

class _FixedAuthController extends AuthController {
  _FixedAuthController(this._profile);

  final Profile? _profile;

  @override
  Future<Profile?> build() async => _profile;
}

class _FailingModerationRepository implements ModerationRepository {
  const _FailingModerationRepository();

  @override
  Future<Result<void>> mute(String meetingId, String userId) async =>
      const Failure(ServerException(message: 'Edge unavailable'));

  @override
  Future<Result<void>> remove(String meetingId, String userId) async =>
      const Failure(ServerException(message: 'Edge unavailable'));

  @override
  Future<Result<void>> endRoom(String meetingId) async =>
      const Failure(ServerException(message: 'Edge unavailable'));
}

class _EmptyMeetingRepository implements MeetingRepository {
  @override
  Future<Result<List<OpenMeeting>>> listOpenMeetings() async =>
      const Success(<OpenMeeting>[]);

  @override
  Future<Result<List<Meeting>>> listUpcoming() async =>
      const Success(<Meeting>[]);

  @override
  Future<Result<Meeting>> createInstantMeeting() =>
      throw UnimplementedError();

  @override
  Future<Result<MeetingPreview>> getPreview(String code) =>
      throw UnimplementedError();

  @override
  Future<Result<JoinRequestResult>> requestJoin(String code) =>
      throw UnimplementedError();

  @override
  Future<Result<void>> cancelJoinRequest(String meetingId) async =>
      const Success(null);

  @override
  Future<Result<void>> endMeeting(String meetingId) async =>
      const Success(null);

  @override
  Future<Result<void>> leaveMeeting(String meetingId) async =>
      const Success(null);

  @override
  Future<Result<Meeting>> scheduleMeeting(ScheduledMeeting request) =>
      throw UnimplementedError();
}

class _FakeChatRepository implements ChatRepository {
  final StreamController<List<ChatMessage>> _controller =
      StreamController<List<ChatMessage>>.broadcast();
  final List<Future<Result<ChatMessage>>> queuedResults = [];
  final List<String> sentIds = [];

  void emit(List<ChatMessage> messages) {
    _controller.add(messages);
  }

  @override
  Stream<List<ChatMessage>> watchMessages(String meetingId) =>
      _controller.stream;

  @override
  Future<Result<ChatMessage>> send(
    String meetingId,
    String body, {
    String? id,
  }) async {
    sentIds.add(id ?? '');
    if (queuedResults.isNotEmpty) {
      return queuedResults.removeAt(0);
    }
    return Success(
      ChatMessage(
        id: id ?? 'server-id',
        meetingId: meetingId,
        userId: 'p-self',
        body: body,
        createdAt: DateTime.now(),
        senderName: 'You',
        isSelf: true,
      ),
    );
  }

  void dispose() {
    _controller.close();
  }
}
