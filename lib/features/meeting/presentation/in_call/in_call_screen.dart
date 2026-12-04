import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:livekit_client/livekit_client.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../../../core/router/route_names.dart';
import '../../../../core/services/sound_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/date_time_utils.dart';
import '../../../../core/utils/extensions.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/utils/route_transition_runner.dart';
import '../../../../core/widgets/app_empty_state.dart';
import '../../../../core/widgets/app_error_state.dart';
import '../../../../core/widgets/app_loading_indicator.dart';
import '../../../../core/widgets/app_sheet_action_tile.dart';
import '../../../../core/widgets/app_status_pill.dart';
import '../../../../core/widgets/app_user_avatar.dart';
import '../../../../core/widgets/draggable_self_view.dart';
import '../../../../core/widgets/media_toggle_button.dart';
import '../../../auth/providers/auth_provider.dart';
import '../../data/models/meeting.dart';
import '../../data/models/meeting_participant.dart';
import '../../providers/in_call_ui_provider.dart';
import '../../providers/meeting_chat_provider.dart';
import '../../providers/meeting_session_provider.dart';
import '../../providers/room_provider.dart';
import '../chat/in_call_chat_sheet.dart';
import '../participants/participants_sheet.dart';
import '../widgets/meeting_qr_sheet.dart';
import 'widgets/participant_video_tile.dart';

class InCallScreen extends ConsumerStatefulWidget {
  const InCallScreen({
    super.key,
    required this.code,
  });

  final String code;

  @override
  ConsumerState<InCallScreen> createState() => _InCallScreenState();
}

class _InCallScreenState extends ConsumerState<InCallScreen>
    with WidgetsBindingObserver {
  // region: CONSTANTS & LIFECYCLE
  static const Duration _animDuration = Duration(milliseconds: 250);
  static const Curve _animCurve = Curves.easeInOut;
  static const double _portraitTopBarHeight = 64;
  static const double _portraitBottomBarHeight = 76;
  static const double _landscapeRightRailWidth = 70;
  static const double _landscapeTopOverlayHeight = 52;
  static const double _snapMargin = 12;

  Timer? _heartbeatTimer;
  Timer? _debugStatsTimer;
  MeetingSessionNotifier? _sessionNotifier;
  SoundService? _soundService;
  String _activeMeetingId = '';
  String _connectedRoomMeetingId = '';
  bool _didExitCall = false;
  DateTime? _lastRemoteMuteSnackAt;
  bool _hasMutedByHostBaseline = false;
  DateTime? _lastSeenMutedByHostAt;
  bool _hasWaitingBaseline = false;
  Set<String> _knownWaitingUserIds = const <String>{};
  bool _showDebugStats = false;
  CallDebugStatsSnapshot? _debugStats;
  bool _didScheduleTransitionStart = false;
  VoidCallback? _cancelTransitionStart;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _sessionNotifier = ref.read(meetingSessionProvider.notifier);
    _soundService = ref.read(soundServiceProvider);
    unawaited(_setWakelock(true));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_didScheduleTransitionStart) {
      _didScheduleTransitionStart = true;
      _cancelTransitionStart = runAfterRouteTransition(context, () {
        if (!mounted || _didExitCall) {
          return;
        }
        final initialSession = ref.read(meetingSessionProvider);
        if (initialSession.meetingId.isNotEmpty) {
          ref
              .read(meetingChatControllerProvider.notifier)
              .ensureSubscribed(initialSession.meetingId);
        }
        unawaited(
          _soundService?.preload(
            isSpeakerOn: initialSession.audioOutput == AudioOutputDevice.speaker,
          ),
        );
        _heartbeatTimer ??= Timer.periodic(const Duration(seconds: 30), (_) {
          if (mounted && !_didExitCall) {
            ref.read(meetingSessionProvider.notifier).sendHeartbeat();
          }
        });
        unawaited(_initializeCallConnection());
      });
    }
  }

  @override
  void dispose() {
    _cancelTransitionStart?.call();
    _cancelTransitionStart = null;
    WidgetsBinding.instance.removeObserver(this);
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
    _debugStatsTimer?.cancel();
    _debugStatsTimer = null;
    unawaited(_soundService?.disposePlayers());
    unawaited(_setWakelock(false));
    if (!_didExitCall && _activeMeetingId.isNotEmpty) {
      _sessionNotifier?.leaveSilentlyIfActive(_activeMeetingId);
    }
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!mounted || _didExitCall) {
      return;
    }
    if (state == AppLifecycleState.paused) {
      final session = ref.read(meetingSessionProvider);
      unawaited(
        ref
            .read(roomControllerProvider.notifier)
            .handleAppLifecyclePaused(isCameraOn: session.isCameraOn),
      );
    } else if (state == AppLifecycleState.resumed) {
      final session = ref.read(meetingSessionProvider);
      unawaited(_restoreCameraOnResume(session.isFrontCamera));
    }
  }

  Future<void> _restoreCameraOnResume(bool isFrontCamera) async {
    final restored = await ref
        .read(roomControllerProvider.notifier)
        .handleAppLifecycleResumed(isFrontCamera: isFrontCamera);
    if (!mounted) {
      return;
    }
    if (restored) {
      ref.read(meetingSessionProvider.notifier).syncCameraFromLifecycle(true);
    }
  }

  Future<void> _setWakelock(bool enabled) async {
    try {
      if (enabled) {
        await WakelockPlus.enable();
      } else {
        await WakelockPlus.disable();
      }
    } catch (_) {}
  }

  Future<void> _initializeCallConnection() async {
    await ref.read(meetingSessionProvider.notifier).ensureJoined(widget.code);
    if (!mounted || _didExitCall) {
      return;
    }
    await _connectRoomForSession();
  }

  Future<void> _connectRoomForSession({bool force = false}) async {
    final session = ref.read(meetingSessionProvider);
    if (session.meetingId.isEmpty) {
      return;
    }
    if (!force && _connectedRoomMeetingId == session.meetingId) {
      return;
    }
    _connectedRoomMeetingId = session.meetingId;
    final actual = await ref.read(roomControllerProvider.notifier).connectToMeeting(
          code: session.code.isNotEmpty ? session.code : widget.code,
          meetingId: session.meetingId,
          initialMicOn: session.isMicOn,
          initialCameraOn: session.isCameraOn,
          isFrontCamera: session.isFrontCamera,
          audioRoute: session.audioOutput.toCallAudioRoute(),
        );
    if (!mounted) {
      return;
    }
    ref.read(meetingSessionProvider.notifier).syncHardwareMediaState(
          micOn: actual.micEnabled,
          cameraOn: actual.cameraEnabled,
        );
  }
  // endregion

  // region: ACTIONS
  Future<void> _handleEndCallPressed(MeetingSessionState session) async {
    if (session.isHost) {
      final choice = await _openModalKeepControls(
        () => showDialog<String>(
          context: context,
          barrierDismissible: true,
          builder: (dialogContext) => Theme(
            data: AppTheme.callTheme,
            child: AlertDialog(
              title: const Text('End this meeting?'),
              content: const Text(
                'Ending closes the meeting for everyone. '
                'If you just leave, the meeting stays open and you can rejoin from Home.',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop('leave'),
                  child: const Text('Just leave'),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: dialogContext.colors.endCallRed,
                    foregroundColor: dialogContext.colorScheme.onError,
                  ),
                  onPressed: () => Navigator.of(dialogContext).pop('end'),
                  child: const Text('End meeting'),
                ),
              ],
            ),
          ),
        ),
      );
      if (!mounted) {
        return;
      }
      if (choice == 'end') {
        await _endForEveryone();
      } else if (choice == 'leave') {
        await _leaveCall();
      }
      return;
    }

    await _leaveCall();
  }

  Future<void> _leaveCall() async {
    _didExitCall = true;
    _heartbeatTimer?.cancel();
    _debugStatsTimer?.cancel();
    unawaited(_soundService?.disposePlayers());
    await _setWakelock(false);
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    await ref.read(meetingSessionProvider.notifier).leaveCall();
    if (!mounted) {
      return;
    }
    context.goNamed(RouteNames.home);
  }

  Future<void> _endForEveryone() async {
    _didExitCall = true;
    _heartbeatTimer?.cancel();
    _debugStatsTimer?.cancel();
    unawaited(_soundService?.disposePlayers());
    await _setWakelock(false);
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    final warning = await ref.read(meetingSessionProvider.notifier).endCall();
    if (!mounted) {
      return;
    }
    if (warning != null) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(warning)));
    }
    context.goNamed(RouteNames.home);
  }

  void _exitWithBanner(String message) {
    if (_didExitCall) {
      return;
    }
    _didExitCall = true;
    _heartbeatTimer?.cancel();
    _debugStatsTimer?.cancel();
    unawaited(_soundService?.disposePlayers());
    unawaited(_setWakelock(false));
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    ref.read(meetingSessionProvider.notifier).clearAfterRemoteEnd();
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
    context.goNamed(RouteNames.home);
  }

  void _showRemoteMuteSnackBar() {
    final now = DateTime.now();
    if (_lastRemoteMuteSnackAt != null &&
        now.difference(_lastRemoteMuteSnackAt!) < const Duration(seconds: 2)) {
      return;
    }
    _lastRemoteMuteSnackAt = now;
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('The host muted you')));
  }

  void _toggleMic() {
    unawaited(HapticFeedback.selectionClick());
    unawaited(ref.read(meetingSessionProvider.notifier).toggleMic());
  }

  void _toggleCamera() {
    unawaited(HapticFeedback.selectionClick());
    unawaited(ref.read(meetingSessionProvider.notifier).toggleCamera());
  }

  void _toggleHandRaised() {
    unawaited(HapticFeedback.selectionClick());
    ref.read(meetingSessionProvider.notifier).toggleHandRaised();
  }

  void _togglePin(String userId) {
    unawaited(HapticFeedback.selectionClick());
    ref.read(pinnedParticipantControllerProvider.notifier).toggle(userId);
  }

  void _toggleDebugStats() {
    if (!kDebugMode) {
      return;
    }
    final nextVisible = !_showDebugStats;
    _debugStatsTimer?.cancel();
    _debugStatsTimer = null;
    setState(() {
      _showDebugStats = nextVisible;
      if (!nextVisible) {
        _debugStats = null;
      }
    });
    if (nextVisible) {
      unawaited(_refreshDebugStats());
      _debugStatsTimer = Timer.periodic(
        const Duration(seconds: 2),
        (_) => unawaited(_refreshDebugStats()),
      );
    }
  }

  Future<void> _refreshDebugStats() async {
    if (!kDebugMode || !mounted || !_showDebugStats) {
      return;
    }
    final stats = await ref
        .read(roomControllerProvider.notifier)
        .collectDebugStats();
    if (!mounted || !_showDebugStats) {
      return;
    }
    setState(() {
      _debugStats = stats;
    });
  }

  Future<void> _admit(String userId) async {
    final error = await ref
        .read(meetingSessionProvider.notifier)
        .admitParticipant(userId);
    if (!mounted || error == null) {
      return;
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(error)));
  }

  Future<void> _deny(String userId) async {
    final error = await ref
        .read(meetingSessionProvider.notifier)
        .denyParticipant(userId);
    if (!mounted || error == null) {
      return;
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(error)));
  }

  Future<void> _admitAll() async {
    final error = await ref
        .read(meetingSessionProvider.notifier)
        .admitAllWaiting();
    if (!mounted || error == null) {
      return;
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(error)));
  }

  Future<T?> _openModalKeepControls<T>(Future<T?> Function() openModal) async {
    final uiController = ref.read(inCallUiControllerProvider.notifier);
    uiController.keepVisible(true);
    try {
      return await openModal();
    } finally {
      if (mounted) {
        ref.read(inCallUiControllerProvider.notifier).keepVisible(false);
      }
    }
  }

  Future<void> _showWaitingRequestsSheet() {
    return _openModalKeepControls(() {
      return showModalBottomSheet<void>(
        context: context,
        builder: (sheetContext) => Theme(
          data: AppTheme.callTheme,
          child: Consumer(
            builder: (context, sheetRef, _) {
              final waiting = sheetRef.watch(
                meetingSessionProvider.select((s) => s.waitingRequests),
              );
              final textStyles = context.textStyles;

              if (waiting.isEmpty) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (Navigator.of(sheetContext).canPop()) {
                    Navigator.of(sheetContext).pop();
                  }
                });
              }

              return SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Waiting to join (${waiting.length})',
                              style: textStyles.titleMedium,
                            ),
                          ),
                          if (waiting.length > 1)
                            TextButton(
                              onPressed: _admitAll,
                              child: const Text('Admit all'),
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      for (final person in waiting)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: AppUserAvatar(
                            nameOrEmail: person.name,
                            avatarUrl: person.avatarUrl,
                          ),
                          title: Text(person.name, style: textStyles.titleSmall),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              TextButton(
                                onPressed: () => _deny(person.userId),
                                child: const Text('Deny'),
                              ),
                              const SizedBox(width: 4),
                              FilledButton(
                                onPressed: () => _admit(person.userId),
                                child: const Text('Admit'),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      );
    });
  }

  Future<void> _showAudioOutputSheet() {
    return _openModalKeepControls(() {
      return showModalBottomSheet<void>(
        context: context,
        builder: (sheetContext) => Theme(
          data: AppTheme.callTheme,
          child: Consumer(
            builder: (context, sheetRef, _) {
              final current = sheetRef.watch(meetingSessionProvider).audioOutput;
              final colors = context.colors;
              final textStyles = context.textStyles;

              return SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 4,
                        ),
                        child: Text(
                          'Audio output',
                          style: textStyles.titleMedium,
                        ),
                      ),
                      const SizedBox(height: 8),
                      for (final device in AudioOutputDevice.values)
                        ListTile(
                          onTap: () {
                            sheetRef
                                .read(meetingSessionProvider.notifier)
                                .setAudioOutput(device);
                            Navigator.of(sheetContext).pop();
                          },
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          leading: Icon(
                            _audioIcon(device),
                            color: current == device
                                ? colors.primary
                                : colors.onSurfaceVariant,
                          ),
                          title: Text(device.label),
                          trailing: current == device
                              ? Icon(Icons.check_rounded, color: colors.primary)
                              : null,
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      );
    });
  }

  Future<void> _showMoreOptionsSheet(MeetingSessionState session) {
    final waitingCount = session.isHost ? session.waitingRequests.length : 0;
    return _openModalKeepControls(() {
      return showModalBottomSheet<void>(
        context: context,
        builder: (sheetContext) => Theme(
          data: AppTheme.callTheme,
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    AppSheetActionTile(
                      icon: Icons.people_outline_rounded,
                      title: 'Participants (${session.participants.length})',
                      subtitle: waitingCount > 0
                          ? '$waitingCount waiting to join'
                          : 'View and manage attendees',
                      onTap: () {
                        Navigator.of(sheetContext).pop();
                        _openModalKeepControls(
                          () => ParticipantsSheet.show(context),
                        );
                      },
                    ),
                    AppSheetActionTile(
                      icon: Icons.cameraswitch_outlined,
                      title: 'Switch camera',
                      subtitle: session.isFrontCamera
                          ? 'Currently using front camera'
                          : 'Currently using rear camera',
                      onTap: () {
                        Navigator.of(sheetContext).pop();
                        ref
                            .read(meetingSessionProvider.notifier)
                            .toggleCameraFacing();
                      },
                    ),
                    AppSheetActionTile(
                      icon: _audioIcon(session.audioOutput),
                      title: 'Audio output',
                      subtitle: session.audioOutput.label,
                      onTap: () {
                        Navigator.of(sheetContext).pop();
                        _showAudioOutputSheet();
                      },
                    ),
                    AppSheetActionTile(
                      icon: Icons.qr_code_rounded,
                      title: 'Show QR code',
                      subtitle: 'Share a code guests can scan to join',
                      onTap: () {
                        final meetingCode = session.code.isNotEmpty
                            ? session.code
                            : widget.code;
                        final meetingTitle = session.title.isNotEmpty
                            ? session.title
                            : meetingCode;
                        Navigator.of(sheetContext).pop();
                        _openModalKeepControls(
                          () => MeetingQrSheet.show(
                            context,
                            code: meetingCode,
                            title: meetingTitle,
                            theme: AppTheme.callTheme,
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    });
  }

  IconData _audioIcon(AudioOutputDevice device) {
    return switch (device) {
      AudioOutputDevice.speaker => Icons.volume_up_rounded,
      AudioOutputDevice.earpiece => Icons.phone_in_talk_rounded,
      AudioOutputDevice.bluetooth => Icons.bluetooth_audio_rounded,
    };
  }
  // endregion

  // region: BOUNDS & LAYOUT HELPERS
  Rect _computeSelfViewBounds({
    required BoxConstraints constraints,
    required EdgeInsets safePadding,
    required bool isLandscape,
    required bool controlsVisible,
  }) {
    final left = safePadding.left + _snapMargin;
    if (isLandscape) {
      final top =
          safePadding.top +
          (controlsVisible ? _landscapeTopOverlayHeight : 0) +
          _snapMargin;
      final right =
          constraints.maxWidth -
          safePadding.right -
          (controlsVisible ? _landscapeRightRailWidth : 0) -
          _snapMargin;
      final bottom = constraints.maxHeight - safePadding.bottom - _snapMargin;
      return Rect.fromLTRB(
        left,
        top,
        right < left ? left : right,
        bottom < top ? top : bottom,
      );
    }

    final top =
        safePadding.top +
        (controlsVisible ? _portraitTopBarHeight : 0) +
        _snapMargin;
    final right = constraints.maxWidth - safePadding.right - _snapMargin;
    final bottom =
        constraints.maxHeight -
        safePadding.bottom -
        (controlsVisible ? _portraitBottomBarHeight : 0) -
        _snapMargin;
    return Rect.fromLTRB(
      left,
      top,
      right < left ? left : right,
      bottom < top ? top : bottom,
    );
  }

  Size _selfViewSize({
    required bool isLandscape,
    required bool isExpanded,
  }) {
    if (isLandscape) {
      return isExpanded ? const Size(200, 112) : const Size(160, 90);
    }
    return isExpanded ? const Size(144, 196) : const Size(110, 150);
  }
  // endregion

  // region: BUILD
  @override
  Widget build(BuildContext context) {
    final session = ref.watch(meetingSessionProvider);
    _activeMeetingId = session.meetingId;
    final uiState = ref.watch(inCallUiControllerProvider);
    final selfCorner = ref.watch(selfViewPositionControllerProvider);
    final pinnedUserId = ref.watch(pinnedParticipantControllerProvider);
    final roomState =
        ref.watch(roomControllerProvider).asData?.value ??
        const RoomControllerState();
    final uiNotifier = ref.read(inCallUiControllerProvider.notifier);

    ref.listen<bool>(
      inCallUiControllerProvider.select((s) => s.controlsVisible),
      (_, visible) {
        SystemChrome.setEnabledSystemUIMode(
          visible ? SystemUiMode.edgeToEdge : SystemUiMode.immersiveSticky,
        );
      },
    );

    ref.listen<String?>(pinnedParticipantControllerProvider, (_, nextPin) {
      ref.read(roomControllerProvider.notifier).applyPinFilter(nextPin);
    });

    ref.listen<String>(
      meetingSessionProvider.select((s) => s.meetingId),
      (_, nextId) {
        if (nextId.isNotEmpty) {
          ref.read(meetingChatControllerProvider.notifier).ensureSubscribed(nextId);
        }
        if (nextId.isNotEmpty && _connectedRoomMeetingId != nextId) {
          _hasMutedByHostBaseline = false;
          _lastSeenMutedByHostAt = null;
          _hasWaitingBaseline = false;
          _knownWaitingUserIds = const <String>{};
          unawaited(_connectRoomForSession());
        }
      },
    );

    ref.listen<RoomControllerState?>(
      roomControllerProvider.select((a) => a.asData?.value),
      (previous, next) {
        if (next == null || _didExitCall) {
          return;
        }
        if (next.silentMicMuteSequence >
            (previous?.silentMicMuteSequence ?? 0)) {
          unawaited(
            ref
                .read(meetingSessionProvider.notifier)
                .syncMicMutedFromRemote(muted: true),
          );
        }
        if (next.errorMessage != null &&
            next.errorMessage != previous?.errorMessage &&
            next.hasConnectedOnce &&
            mounted) {
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(SnackBar(content: Text(next.errorMessage!)));
        }
        if (!next.isMockMode &&
            next.connectionStatus == RoomConnectionStatus.disconnected) {
          if (next.disconnectReason == DisconnectReason.participantRemoved) {
            _exitWithBanner('You were removed from the meeting');
          } else if (next.disconnectReason == DisconnectReason.roomDeleted) {
            _exitWithBanner('The host ended the meeting');
          }
        }
      },
    );

    final authUserId = ref.watch(authControllerProvider).asData?.value?.id;
    final liveMeeting = session.meetingId.isNotEmpty
        ? ref.watch(meetingStatusProvider(session.meetingId)).asData?.value
        : null;
    final effectiveHostId =
        liveMeeting != null && liveMeeting.hostId.isNotEmpty
        ? liveMeeting.hostId
        : session.hostId;
    final isHost = (authUserId != null && authUserId.isNotEmpty)
        ? effectiveHostId == authUserId
        : session.isHost;

    if (session.meetingId.isNotEmpty) {
      ref.listen<AsyncValue<Meeting?>>(
        meetingStatusProvider(session.meetingId),
        (_, next) {
          final live = next.asData?.value;
          if (live != null && live.isEnded && !_didExitCall) {
            _exitWithBanner('The host ended the meeting');
          }
        },
      );

      if (isHost) {
        ref.listen<AsyncValue<List<MeetingParticipant>>>(
          waitingRequestsProvider(session.meetingId),
          (_, next) {
            final waitingList = next.asData?.value;
            if (waitingList == null || _didExitCall) {
              return;
            }
            final currentIds = waitingList.map((p) => p.userId).toSet();
            if (!_hasWaitingBaseline) {
              _hasWaitingBaseline = true;
              _knownWaitingUserIds = currentIds;
              return;
            }
            final hasNewRequest = currentIds.any(
              (id) => !_knownWaitingUserIds.contains(id),
            );
            _knownWaitingUserIds = currentIds;
            if (hasNewRequest) {
              uiNotifier.show();
              unawaited(HapticFeedback.mediumImpact());
              unawaited(ref.read(soundServiceProvider).playJoinRequest());
            }
          },
        );
      }

      ref.listen<AsyncValue<MeetingParticipant?>>(
        myParticipantRowProvider(session.meetingId),
        (previous, next) {
          final prevRow = previous?.asData?.value;
          final nextRow = next.asData?.value;
          if (nextRow == null || _didExitCall) {
            return;
          }
          if (!_hasMutedByHostBaseline) {
            _hasMutedByHostBaseline = true;
            _lastSeenMutedByHostAt = nextRow.mutedByHostAt;
          } else {
            final nextMutedAt = nextRow.mutedByHostAt;
            final hasNewHostMute =
                nextMutedAt != null &&
                (_lastSeenMutedByHostAt == null ||
                    nextMutedAt.isAfter(_lastSeenMutedByHostAt!));
            if (hasNewHostMute) {
              _lastSeenMutedByHostAt = nextMutedAt;
              unawaited(
                ref
                    .read(meetingSessionProvider.notifier)
                    .syncMicMutedFromRemote(muted: true),
              );
              if (!session.isHost) {
                _showRemoteMuteSnackBar();
              }
            } else if (prevRow?.isMuted != nextRow.isMuted) {
              unawaited(
                ref
                    .read(meetingSessionProvider.notifier)
                    .syncMicMutedFromRemote(muted: nextRow.isMuted),
              );
            }
          }
          if (nextRow.isDenied && (prevRow?.isAdmitted ?? true)) {
            _exitWithBanner('You were removed from the meeting');
          }
        },
      );
    }

    final isAlone = session.participants.length <= 1;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        uiNotifier.setAlone(isAlone);
      }
    });

    final colors = context.colors;
    final colorScheme = context.colorScheme;
    final isLandscape =
        MediaQuery.orientationOf(context) == Orientation.landscape;
    final safePadding = MediaQuery.paddingOf(context);
    final controlsVisible = uiState.controlsVisible || isAlone;

    final selfParticipant = session.participants
        .where((p) => p.isSelf)
        .firstOrNull;
    final remoteParticipants = session.participants
        .where((p) => !p.isSelf)
        .toList();
    final pinnedParticipant = pinnedUserId == null
        ? null
        : remoteParticipants.where((p) => p.userId == pinnedUserId).firstOrNull;

    if (pinnedUserId != null && pinnedParticipant == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          ref.read(pinnedParticipantControllerProvider.notifier).unpin();
        }
      });
    }

    final showFloatingSelf =
        selfParticipant != null && remoteParticipants.isNotEmpty;
    final waitingRequests = isHost
        ? (session.meetingId.isNotEmpty
              ? ref
                        .watch(waitingRequestsProvider(session.meetingId))
                        .asData
                        ?.value ??
                    session.waitingRequests
              : session.waitingRequests)
        : const <MeetingParticipant>[];
    final waitingCount = waitingRequests.length;
    final unreadChatCount = ref.watch(
      meetingChatControllerProvider.select((s) => s.unreadCount),
    );

    final meetingTitle = session.title.isNotEmpty
        ? session.title
        : widget.code;

    final tracksByIdentity = roomState.tracksByIdentity;
    final selfTrackInfo = selfParticipant != null
        ? tracksByIdentity[selfParticipant.userId]
        : null;
    final showReconnectingBanner =
        !roomState.isMockMode &&
        roomState.connectionStatus == RoomConnectionStatus.reconnecting;
    final showConnectionLost =
        !roomState.isMockMode &&
        !_didExitCall &&
        roomState.connectionStatus == RoomConnectionStatus.disconnected &&
        (roomState.hasConnectedOnce || roomState.errorMessage != null);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_didExitCall) {
          unawaited(_handleEndCallPressed(session));
        }
      },
      child: Theme(
        data: AppTheme.callTheme,
        child: Scaffold(
          backgroundColor: colors.callBackground,
        body: Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: (_) => uiNotifier.recordInteraction(),
          onPointerMove: (_) => uiNotifier.recordInteraction(),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final selfBounds = _computeSelfViewBounds(
                constraints: constraints,
                safePadding: safePadding,
                isLandscape: isLandscape,
                controlsVisible: controlsVisible,
              );
              final selfSize = _selfViewSize(
                isLandscape: isLandscape,
                isExpanded: uiState.isSelfExpanded,
              );

              return Stack(
                fit: StackFit.expand,
                children: [
                  Positioned.fill(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: uiNotifier.toggle,
                      child: SafeArea(
                        top: controlsVisible || isLandscape,
                        bottom: controlsVisible || isLandscape,
                        child: AnimatedPadding(
                          duration: _animDuration,
                          curve: _animCurve,
                          padding: isLandscape
                              ? EdgeInsets.fromLTRB(
                                  12,
                                  12,
                                  controlsVisible
                                      ? _landscapeRightRailWidth + 8
                                      : 12,
                                  12,
                                )
                              : EdgeInsets.fromLTRB(
                                  12,
                                  controlsVisible
                                      ? _portraitTopBarHeight + 4
                                      : 12,
                                  12,
                                  controlsVisible
                                      ? _portraitBottomBarHeight + 8
                                      : 12,
                                ),
                          child: showConnectionLost
                              ? AppErrorState(
                                  title: 'Connection lost',
                                  message: roomState.errorMessage ??
                                      'Disconnected from the call.',
                                  retryLabel: 'Rejoin',
                                  onRetry: () =>
                                      _connectRoomForSession(force: true),
                                )
                              : _CallStage(
                                  session: session,
                                  remoteParticipants: remoteParticipants,
                                  pinnedParticipant: pinnedParticipant,
                                  tracksByIdentity: tracksByIdentity,
                                  activeSpeakerIds: roomState.activeSpeakerIds,
                                  showTileMenu: controlsVisible,
                                  isLandscape: isLandscape,
                                  isFrontCamera: session.isFrontCamera,
                                  onTogglePin: _togglePin,
                                  onTileMenuOpened: () =>
                                      uiNotifier.keepVisible(true),
                                  onTileMenuClosed: () =>
                                      uiNotifier.keepVisible(false),
                                  onRetryJoin: () => _initializeCallConnection(),
                                ),
                        ),
                      ),
                    ),
                  ),
                  if (showReconnectingBanner)
                    Positioned(
                      top: safePadding.top +
                          (controlsVisible && !isLandscape
                              ? _portraitTopBarHeight + 4
                              : 12),
                      left: safePadding.left + 16,
                      right: safePadding.right +
                          (controlsVisible && isLandscape
                              ? _landscapeRightRailWidth + 12
                              : 16),
                      child: Center(
                        child: AppStatusPill(
                          icon: Icons.wifi_tethering_error_rounded,
                          label: 'Reconnecting...',
                          backgroundColor: colors.warningAmber,
                          foregroundColor: colorScheme.onSecondary,
                        ),
                      ),
                    ),
                  if (waitingRequests.isNotEmpty)
                    _WaitingRequestsBanner(
                      waitingRequests: waitingRequests,
                      visible: controlsVisible,
                      duration: _animDuration,
                      curve: _animCurve,
                      topOffset: safePadding.top +
                          (isLandscape
                              ? _landscapeTopOverlayHeight + 4
                              : _portraitTopBarHeight + 4),
                      rightInset: safePadding.right +
                          (isLandscape ? _landscapeRightRailWidth + 12 : 16),
                      leftInset: safePadding.left + 16,
                      onAdmit: _admit,
                      onDeny: _deny,
                      onOpenSheet: _showWaitingRequestsSheet,
                    ),
                  if (showFloatingSelf && !showConnectionLost)
                    DraggableSelfView(
                      corner: selfCorner,
                      bounds: selfBounds,
                      tileSize: selfSize,
                      onCornerChanged: (corner) {
                        ref
                            .read(selfViewPositionControllerProvider.notifier)
                            .setCorner(corner);
                      },
                      onTap: uiNotifier.toggleSelfExpanded,
                      child: ParticipantVideoTile(
                        participant: selfParticipant,
                        videoTrack: selfTrackInfo?.videoTrack,
                        mirrorVideo: session.isFrontCamera,
                        isSpeaking:
                            selfTrackInfo?.isSpeaking ?? false,
                        isCompact: true,
                      ),
                    ),
                  if (kDebugMode && _showDebugStats)
                    _DebugStatsOverlay(
                      snapshot: _debugStats,
                      topOffset:
                          safePadding.top +
                          (isLandscape
                              ? _landscapeTopOverlayHeight + 4
                              : _portraitTopBarHeight + 4),
                      leftInset: safePadding.left + 12,
                      rightInset:
                          safePadding.right +
                          (isLandscape ? _landscapeRightRailWidth + 12 : 12),
                      onClose: _toggleDebugStats,
                    ),
                  if (isLandscape) ...[
                    _LandscapeTopOverlay(
                      title: meetingTitle,
                      elapsed: uiState.elapsed,
                      visible: controlsVisible,
                      duration: _animDuration,
                      curve: _animCurve,
                      onTitleLongPress: kDebugMode ? _toggleDebugStats : null,
                    ),
                    _LandscapeRightControlRail(
                      visible: controlsVisible,
                      duration: _animDuration,
                      curve: _animCurve,
                      isMicOn: session.isMicOn,
                      isCameraOn: session.isCameraOn,
                      unreadChatCount: unreadChatCount,
                      isHandRaised: session.isHandRaised,
                      waitingBadgeCount: waitingCount,
                      onToggleMic: _toggleMic,
                      onToggleCamera: _toggleCamera,
                      onOpenChat: () => _openModalKeepControls(
                        () => InCallChatSheet.show(context, code: widget.code),
                      ),
                      onToggleHandRaised: _toggleHandRaised,
                      onMore: () => _showMoreOptionsSheet(session),
                      onEndCall: () => _handleEndCallPressed(session),
                    ),
                  ] else ...[
                    _PortraitTopBarOverlay(
                      title: meetingTitle,
                      elapsed: uiState.elapsed,
                      participantCount: session.participants.length,
                      waitingBadgeCount: waitingCount,
                      isFrontCamera: session.isFrontCamera,
                      audioIcon: _audioIcon(session.audioOutput),
                      audioTooltip: session.audioOutput.label,
                      visible: controlsVisible,
                      duration: _animDuration,
                      curve: _animCurve,
                      onTitleLongPress: kDebugMode ? _toggleDebugStats : null,
                      onSwitchCamera: () => ref
                          .read(meetingSessionProvider.notifier)
                          .toggleCameraFacing(),
                      onAudioOutput: _showAudioOutputSheet,
                      onOpenParticipants: () => _openModalKeepControls(
                        () => ParticipantsSheet.show(context),
                      ),
                    ),
                    _PortraitBottomBarOverlay(
                      visible: controlsVisible,
                      duration: _animDuration,
                      curve: _animCurve,
                      isMicOn: session.isMicOn,
                      isCameraOn: session.isCameraOn,
                      unreadChatCount: unreadChatCount,
                      isHandRaised: session.isHandRaised,
                      waitingBadgeCount: waitingCount,
                      onToggleMic: _toggleMic,
                      onToggleCamera: _toggleCamera,
                      onOpenChat: () => _openModalKeepControls(
                        () => InCallChatSheet.show(context, code: widget.code),
                      ),
                      onToggleHandRaised: _toggleHandRaised,
                      onMore: () => _showMoreOptionsSheet(session),
                      onEndCall: () => _handleEndCallPressed(session),
                    ),
                  ],
                ],
              );
            },
          ),
        ),
      ),
      ),
    );
  }
  // endregion
}

class _WaitingRequestsBanner extends StatelessWidget {
  const _WaitingRequestsBanner({
    required this.waitingRequests,
    required this.visible,
    required this.duration,
    required this.curve,
    required this.topOffset,
    required this.leftInset,
    required this.rightInset,
    required this.onAdmit,
    required this.onDeny,
    required this.onOpenSheet,
  });

  final List<MeetingParticipant> waitingRequests;
  final bool visible;
  final Duration duration;
  final Curve curve;
  final double topOffset;
  final double leftInset;
  final double rightInset;
  final ValueChanged<String> onAdmit;
  final ValueChanged<String> onDeny;
  final VoidCallback onOpenSheet;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final colorScheme = context.colorScheme;
    final textStyles = context.textStyles;
    final isSingle = waitingRequests.length == 1;
    final single = isSingle ? waitingRequests.first : null;

    return Positioned(
      top: topOffset,
      left: leftInset,
      right: rightInset,
      child: IgnorePointer(
        ignoring: !visible,
        child: AnimatedSlide(
          offset: visible ? Offset.zero : const Offset(0, -1),
          duration: duration,
          curve: curve,
          child: AnimatedOpacity(
            opacity: visible ? 1 : 0,
            duration: duration,
            curve: curve,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: Material(
                  color: colors.callControlSurface,
                  elevation: 4,
                  borderRadius: BorderRadius.circular(16),
                  child: InkWell(
                    onTap: isSingle ? null : onOpenSheet,
                    borderRadius: BorderRadius.circular(16),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.person_add_alt_1_rounded,
                            size: 18,
                            color: colorScheme.primary,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              isSingle
                                  ? '${single!.name} wants to join'
                                  : '${waitingRequests.length} people are waiting',
                              style: textStyles.bodyMedium,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (isSingle) ...[
                            TextButton(
                              onPressed: () => onDeny(single!.userId),
                              child: const Text('Deny'),
                            ),
                            const SizedBox(width: 4),
                            FilledButton(
                              onPressed: () => onAdmit(single!.userId),
                              child: const Text('Admit'),
                            ),
                          ] else
                            TextButton(
                              onPressed: onOpenSheet,
                              child: const Text('View'),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PortraitTopBarOverlay extends StatelessWidget {
  const _PortraitTopBarOverlay({
    required this.title,
    required this.elapsed,
    required this.participantCount,
    required this.waitingBadgeCount,
    required this.isFrontCamera,
    required this.audioIcon,
    required this.audioTooltip,
    required this.visible,
    required this.duration,
    required this.curve,
    required this.onSwitchCamera,
    required this.onAudioOutput,
    required this.onOpenParticipants,
    this.onTitleLongPress,
  });

  final String title;
  final Duration elapsed;
  final int participantCount;
  final int waitingBadgeCount;
  final bool isFrontCamera;
  final IconData audioIcon;
  final String audioTooltip;
  final bool visible;
  final Duration duration;
  final Curve curve;
  final VoidCallback onSwitchCamera;
  final VoidCallback onAudioOutput;
  final VoidCallback onOpenParticipants;
  final VoidCallback? onTitleLongPress;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final colorScheme = context.colorScheme;
    final textStyles = context.textStyles;

    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: IgnorePointer(
        ignoring: !visible,
        child: AnimatedSlide(
          offset: visible ? Offset.zero : const Offset(0, -1),
          duration: duration,
          curve: curve,
          child: AnimatedOpacity(
            opacity: visible ? 1 : 0,
            duration: duration,
            curve: curve,
            child: Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    colorScheme.scrim.withValues(alpha: 0.55),
                    colorScheme.scrim.withValues(alpha: 0),
                  ],
                ),
              ),
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 6, 12, 10),
                  child: Row(
                    children: [
                      Expanded(
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onLongPress: onTitleLongPress,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                title,
                                style: textStyles.titleMedium,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                Formatters.formatDuration(elapsed),
                                style: textStyles.callTimer,
                              ),
                            ],
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: onSwitchCamera,
                        tooltip: isFrontCamera
                            ? 'Switch to rear camera'
                            : 'Switch to front camera',
                        icon: const Icon(Icons.cameraswitch_outlined),
                      ),
                      IconButton(
                        onPressed: onAudioOutput,
                        tooltip: audioTooltip,
                        icon: Icon(audioIcon),
                      ),
                      const SizedBox(width: 4),
                      Badge.count(
                        isLabelVisible: waitingBadgeCount > 0,
                        count: waitingBadgeCount,
                        child: ActionChip(
                          backgroundColor: colors.callControlSurface,
                          side: BorderSide.none,
                          avatar: Icon(
                            Icons.people_outline_rounded,
                            size: 16,
                            color: colors.onSurface,
                          ),
                          label: Text('$participantCount'),
                          onPressed: onOpenParticipants,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PortraitBottomBarOverlay extends StatelessWidget {
  const _PortraitBottomBarOverlay({
    required this.visible,
    required this.duration,
    required this.curve,
    required this.isMicOn,
    required this.isCameraOn,
    required this.unreadChatCount,
    required this.isHandRaised,
    required this.waitingBadgeCount,
    required this.onToggleMic,
    required this.onToggleCamera,
    required this.onOpenChat,
    required this.onToggleHandRaised,
    required this.onMore,
    required this.onEndCall,
  });

  final bool visible;
  final Duration duration;
  final Curve curve;
  final bool isMicOn;
  final bool isCameraOn;
  final int unreadChatCount;
  final bool isHandRaised;
  final int waitingBadgeCount;
  final VoidCallback onToggleMic;
  final VoidCallback onToggleCamera;
  final VoidCallback onOpenChat;
  final VoidCallback onToggleHandRaised;
  final VoidCallback onMore;
  final VoidCallback onEndCall;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final colorScheme = context.colorScheme;

    return Positioned(
      left: 0,
      right: 0,
      bottom: 0,
      child: IgnorePointer(
        ignoring: !visible,
        child: AnimatedSlide(
          offset: visible ? Offset.zero : const Offset(0, 1),
          duration: duration,
          curve: curve,
          child: AnimatedOpacity(
            opacity: visible ? 1 : 0,
            duration: duration,
            curve: curve,
            child: Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.bottomCenter,
                  end: Alignment.topCenter,
                  colors: [
                    colorScheme.scrim.withValues(alpha: 0.55),
                    colorScheme.scrim.withValues(alpha: 0),
                  ],
                ),
              ),
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: colors.callControlSurface,
                      borderRadius: BorderRadius.circular(32),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        ..._buildControlButtons(
                          context: context,
                          isMicOn: isMicOn,
                          isCameraOn: isCameraOn,
                          unreadChatCount: unreadChatCount,
                          isHandRaised: isHandRaised,
                          waitingBadgeCount: waitingBadgeCount,
                          onToggleMic: onToggleMic,
                          onToggleCamera: onToggleCamera,
                          onOpenChat: onOpenChat,
                          onToggleHandRaised: onToggleHandRaised,
                          onMore: onMore,
                          buttonSize: 44,
                        ),
                        _EndCallButton(
                          width: 54,
                          height: 44,
                          onPressed: onEndCall,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _LandscapeTopOverlay extends StatelessWidget {
  const _LandscapeTopOverlay({
    required this.title,
    required this.elapsed,
    required this.visible,
    required this.duration,
    required this.curve,
    this.onTitleLongPress,
  });

  final String title;
  final Duration elapsed;
  final bool visible;
  final Duration duration;
  final Curve curve;
  final VoidCallback? onTitleLongPress;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final textStyles = context.textStyles;

    return Positioned(
      top: 0,
      left: 0,
      child: IgnorePointer(
        ignoring: !visible,
        child: AnimatedSlide(
          offset: visible ? Offset.zero : const Offset(0, -1),
          duration: duration,
          curve: curve,
          child: AnimatedOpacity(
            opacity: visible ? 1 : 0,
            duration: duration,
            curve: curve,
            child: Container(
              padding: const EdgeInsets.fromLTRB(16, 10, 28, 14),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    colorScheme.scrim.withValues(alpha: 0.52),
                    colorScheme.scrim.withValues(alpha: 0),
                  ],
                ),
              ),
              child: SafeArea(
                right: false,
                bottom: false,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 260),
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onLongPress: onTitleLongPress,
                        child: Text(
                          title,
                          style: textStyles.titleSmall,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      Formatters.formatDuration(elapsed),
                      style: textStyles.callTimer,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _LandscapeRightControlRail extends StatelessWidget {
  const _LandscapeRightControlRail({
    required this.visible,
    required this.duration,
    required this.curve,
    required this.isMicOn,
    required this.isCameraOn,
    required this.unreadChatCount,
    required this.isHandRaised,
    required this.waitingBadgeCount,
    required this.onToggleMic,
    required this.onToggleCamera,
    required this.onOpenChat,
    required this.onToggleHandRaised,
    required this.onMore,
    required this.onEndCall,
  });

  final bool visible;
  final Duration duration;
  final Curve curve;
  final bool isMicOn;
  final bool isCameraOn;
  final int unreadChatCount;
  final bool isHandRaised;
  final int waitingBadgeCount;
  final VoidCallback onToggleMic;
  final VoidCallback onToggleCamera;
  final VoidCallback onOpenChat;
  final VoidCallback onToggleHandRaised;
  final VoidCallback onMore;
  final VoidCallback onEndCall;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final colorScheme = context.colorScheme;

    return Positioned(
      top: 0,
      bottom: 0,
      right: 0,
      child: IgnorePointer(
        ignoring: !visible,
        child: AnimatedSlide(
          offset: visible ? Offset.zero : const Offset(1, 0),
          duration: duration,
          curve: curve,
          child: AnimatedOpacity(
            opacity: visible ? 1 : 0,
            duration: duration,
            curve: curve,
            child: Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.centerRight,
                  end: Alignment.centerLeft,
                  colors: [
                    colorScheme.scrim.withValues(alpha: 0.55),
                    colorScheme.scrim.withValues(alpha: 0),
                  ],
                ),
              ),
              child: SafeArea(
                left: false,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: colors.callControlSurface,
                        borderRadius: BorderRadius.circular(30),
                      ),
                      child: SingleChildScrollView(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (final button in _buildControlButtons(
                              context: context,
                              isMicOn: isMicOn,
                              isCameraOn: isCameraOn,
                              unreadChatCount: unreadChatCount,
                              isHandRaised: isHandRaised,
                              waitingBadgeCount: waitingBadgeCount,
                              onToggleMic: onToggleMic,
                              onToggleCamera: onToggleCamera,
                              onOpenChat: onOpenChat,
                              onToggleHandRaised: onToggleHandRaised,
                              onMore: onMore,
                              buttonSize: 38,
                            )) ...[
                              button,
                              const SizedBox(height: 6),
                            ],
                            _EndCallButton(
                              width: 42,
                              height: 38,
                              onPressed: onEndCall,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

List<Widget> _buildControlButtons({
  required BuildContext context,
  required bool isMicOn,
  required bool isCameraOn,
  required int unreadChatCount,
  required bool isHandRaised,
  required int waitingBadgeCount,
  required VoidCallback onToggleMic,
  required VoidCallback onToggleCamera,
  required VoidCallback onOpenChat,
  required VoidCallback onToggleHandRaised,
  required VoidCallback onMore,
  required double buttonSize,
}) {
  final colors = context.colors;
  final colorScheme = context.colorScheme;

  return [
    MediaToggleButton(
      isActive: isMicOn,
      activeIcon: Icons.mic_rounded,
      inactiveIcon: Icons.mic_off_rounded,
      tooltip: isMicOn ? 'Mute' : 'Unmute',
      activeBackgroundColor: colors.tileSurface,
      onPressed: onToggleMic,
      size: buttonSize,
    ),
    MediaToggleButton(
      isActive: isCameraOn,
      activeIcon: Icons.videocam_rounded,
      inactiveIcon: Icons.videocam_off_rounded,
      tooltip: isCameraOn ? 'Turn off camera' : 'Turn on camera',
      activeBackgroundColor: colors.tileSurface,
      onPressed: onToggleCamera,
      size: buttonSize,
    ),
    Badge(
      isLabelVisible: unreadChatCount > 0,
      label: Text(unreadChatCount > 9 ? '9+' : '$unreadChatCount'),
      child: MediaToggleButton(
        isActive: true,
        activeIcon: Icons.chat_bubble_outline_rounded,
        inactiveIcon: Icons.chat_bubble_outline_rounded,
        tooltip: 'In-call messages',
        activeBackgroundColor: colors.tileSurface,
        onPressed: onOpenChat,
        size: buttonSize,
      ),
    ),
    MediaToggleButton(
      isActive: !isHandRaised,
      activeIcon: Icons.back_hand_outlined,
      inactiveIcon: Icons.back_hand_rounded,
      tooltip: isHandRaised ? 'Lower hand' : 'Raise hand',
      activeBackgroundColor: colors.tileSurface,
      inactiveBackgroundColor: colors.warningAmber,
      inactiveForegroundColor: colorScheme.onSecondary,
      onPressed: onToggleHandRaised,
      size: buttonSize,
    ),
    Badge.count(
      isLabelVisible: waitingBadgeCount > 0,
      count: waitingBadgeCount,
      child: MediaToggleButton(
        isActive: true,
        activeIcon: Icons.more_vert_rounded,
        inactiveIcon: Icons.more_vert_rounded,
        tooltip: 'More options',
        activeBackgroundColor: colors.tileSurface,
        onPressed: onMore,
        size: buttonSize,
      ),
    ),
  ];
}

class _EndCallButton extends StatelessWidget {
  const _EndCallButton({
    required this.width,
    required this.height,
    required this.onPressed,
  });

  final double width;
  final double height;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final colorScheme = context.colorScheme;

    return Tooltip(
      message: 'Leave call',
      child: Material(
        color: colors.endCallRed,
        borderRadius: BorderRadius.circular(24),
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(24),
          child: SizedBox(
            width: width,
            height: height,
            child: Icon(
              Icons.call_end_rounded,
              color: colorScheme.onError,
              size: 20,
            ),
          ),
        ),
      ),
    );
  }
}

class _CallStage extends StatelessWidget {
  const _CallStage({
    required this.session,
    required this.remoteParticipants,
    required this.pinnedParticipant,
    required this.tracksByIdentity,
    required this.activeSpeakerIds,
    required this.showTileMenu,
    required this.isLandscape,
    required this.isFrontCamera,
    required this.onTogglePin,
    required this.onTileMenuOpened,
    required this.onTileMenuClosed,
    required this.onRetryJoin,
  });

  final MeetingSessionState session;
  final List<MeetingParticipant> remoteParticipants;
  final MeetingParticipant? pinnedParticipant;
  final Map<String, ParticipantTrackInfo> tracksByIdentity;
  final Set<String> activeSpeakerIds;
  final bool showTileMenu;
  final bool isLandscape;
  final bool isFrontCamera;
  final ValueChanged<String> onTogglePin;
  final VoidCallback onTileMenuOpened;
  final VoidCallback onTileMenuClosed;
  final VoidCallback onRetryJoin;

  @override
  Widget build(BuildContext context) {
    if (session.participants.isEmpty) {
      if (session.isJoining) {
        return const AppLoadingIndicator(message: 'Joining meeting...');
      }
      if (session.errorMessage != null) {
        return AppErrorState(
          message: session.errorMessage!,
          onRetry: onRetryJoin,
        );
      }
      return const AppEmptyState(
        icon: Icons.groups_outlined,
        title: 'Waiting for participants',
        subtitle: 'Others who join this meeting will appear here.',
      );
    }

    if (pinnedParticipant != null) {
      final trackInfo = tracksByIdentity[pinnedParticipant!.userId];
      final dpr = MediaQuery.devicePixelRatioOf(context);
      return LayoutBuilder(
        builder: (context, constraints) {
          final snappedW = snapLogicalToPhysicalPixels(
            constraints.maxWidth,
            dpr,
          );
          final snappedH = snapLogicalToPhysicalPixels(
            constraints.maxHeight,
            dpr,
          );
          return Center(
            child: SizedBox(
              width: snappedW > 0 ? snappedW : constraints.maxWidth,
              height: snappedH > 0 ? snappedH : constraints.maxHeight,
              child: ParticipantVideoTile(
                participant: pinnedParticipant!,
                videoTrack: trackInfo?.videoTrack,
                isSpeaking: activeSpeakerIds.contains(pinnedParticipant!.userId),
                isPinned: true,
                showMenuButton: showTileMenu,
                onTogglePin: () => onTogglePin(pinnedParticipant!.userId),
                onMenuOpened: onTileMenuOpened,
                onMenuClosed: onTileMenuClosed,
              ),
            ),
          );
        },
      );
    }

    final gridParticipants = remoteParticipants.isNotEmpty
        ? remoteParticipants
        : session.participants;

    return _ParticipantGrid(
      participants: gridParticipants,
      tracksByIdentity: tracksByIdentity,
      activeSpeakerIds: activeSpeakerIds,
      isLandscape: isLandscape,
      isFrontCamera: isFrontCamera,
      showTileMenu: showTileMenu,
      onTogglePin: onTogglePin,
      onTileMenuOpened: onTileMenuOpened,
      onTileMenuClosed: onTileMenuClosed,
    );
  }
}

class _ParticipantGrid extends StatelessWidget {
  const _ParticipantGrid({
    required this.participants,
    required this.tracksByIdentity,
    required this.activeSpeakerIds,
    required this.isLandscape,
    required this.isFrontCamera,
    required this.showTileMenu,
    required this.onTogglePin,
    required this.onTileMenuOpened,
    required this.onTileMenuClosed,
  });

  final List<MeetingParticipant> participants;
  final Map<String, ParticipantTrackInfo> tracksByIdentity;
  final Set<String> activeSpeakerIds;
  final bool isLandscape;
  final bool isFrontCamera;
  final bool showTileMenu;
  final ValueChanged<String> onTogglePin;
  final VoidCallback onTileMenuOpened;
  final VoidCallback onTileMenuClosed;

  Widget _buildTile(MeetingParticipant participant, {bool isCompact = false}) {
    final isRemote = !participant.isSelf;
    final trackInfo = tracksByIdentity[participant.userId];
    return ParticipantVideoTile(
      key: ValueKey<String>(participant.userId),
      participant: participant,
      videoTrack: trackInfo?.videoTrack,
      mirrorVideo: participant.isSelf && isFrontCamera,
      isSpeaking: activeSpeakerIds.contains(participant.userId),
      isCompact: isCompact,
      showMenuButton: showTileMenu && isRemote,
      onTogglePin: isRemote ? () => onTogglePin(participant.userId) : null,
      onMenuOpened: onTileMenuOpened,
      onMenuClosed: onTileMenuClosed,
    );
  }

  @override
  Widget build(BuildContext context) {
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final gap = snapLogicalToPhysicalPixels(8, dpr);

    return LayoutBuilder(
      builder: (context, constraints) {
        final totalW = snapLogicalToPhysicalPixels(constraints.maxWidth, dpr);
        final totalH = snapLogicalToPhysicalPixels(constraints.maxHeight, dpr);
        final count = participants.length;

        if (count == 1) {
          return Center(
            child: SizedBox(
              width: totalW > 0 ? totalW : constraints.maxWidth,
              height: totalH > 0 ? totalH : constraints.maxHeight,
              child: _buildTile(participants.first),
            ),
          );
        }

        if (count == 2) {
          if (isLandscape) {
            final tileW = snapLogicalToPhysicalPixels((totalW - gap) / 2, dpr);
            return Center(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: tileW,
                    height: totalH,
                    child: _buildTile(participants[0]),
                  ),
                  SizedBox(width: gap),
                  SizedBox(
                    width: tileW,
                    height: totalH,
                    child: _buildTile(participants[1]),
                  ),
                ],
              ),
            );
          }
          final tileH = snapLogicalToPhysicalPixels((totalH - gap) / 2, dpr);
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: totalW,
                  height: tileH,
                  child: _buildTile(participants[0]),
                ),
                SizedBox(height: gap),
                SizedBox(
                  width: totalW,
                  height: tileH,
                  child: _buildTile(participants[1]),
                ),
              ],
            ),
          );
        }

        if (count <= 4) {
          final tileW = snapLogicalToPhysicalPixels((totalW - gap) / 2, dpr);
          final tileH = snapLogicalToPhysicalPixels((totalH - gap) / 2, dpr);
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: tileW,
                      height: tileH,
                      child: _buildTile(participants[0], isCompact: isLandscape),
                    ),
                    SizedBox(width: gap),
                    SizedBox(
                      width: tileW,
                      height: tileH,
                      child: _buildTile(participants[1], isCompact: isLandscape),
                    ),
                  ],
                ),
                SizedBox(height: gap),
                if (count == 3)
                  SizedBox(
                    width: totalW,
                    height: tileH,
                    child: _buildTile(participants[2], isCompact: isLandscape),
                  )
                else
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: tileW,
                        height: tileH,
                        child: _buildTile(
                          participants[2],
                          isCompact: isLandscape,
                        ),
                      ),
                      SizedBox(width: gap),
                      SizedBox(
                        width: tileW,
                        height: tileH,
                        child: _buildTile(
                          participants[3],
                          isCompact: isLandscape,
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          );
        }

        final crossAxisCount = isLandscape ? 3 : 2;
        final aspectRatio = isLandscape ? 16 / 9 : 0.78;
        final tileW = snapLogicalToPhysicalPixels(
          (totalW - gap * (crossAxisCount - 1)) / crossAxisCount,
          dpr,
        );
        final tileH = snapLogicalToPhysicalPixels(tileW / aspectRatio, dpr);

        return GridView.builder(
          itemCount: participants.length,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: crossAxisCount,
            crossAxisSpacing: gap,
            mainAxisSpacing: gap,
            mainAxisExtent: tileH > 0 ? tileH : null,
            childAspectRatio: aspectRatio,
          ),
          itemBuilder: (context, index) {
            return _buildTile(participants[index], isCompact: isLandscape);
          },
        );
      },
    );
  }
}

class _DebugStatsOverlay extends StatelessWidget {
  const _DebugStatsOverlay({
    required this.snapshot,
    required this.topOffset,
    required this.leftInset,
    required this.rightInset,
    required this.onClose,
  });

  final CallDebugStatsSnapshot? snapshot;
  final double topOffset;
  final double leftInset;
  final double rightInset;
  final VoidCallback onClose;

  String _formatVideo(VideoTrackStatsEntry entry) {
    final res = entry.width != null && entry.height != null
        ? '${entry.width}x${entry.height}'
        : '--';
    final fps = entry.fps != null ? '${entry.fps}fps' : '--';
    final kbps = '${entry.bitrateKbps.toStringAsFixed(0)}kbps';
    final loss = 'loss:${entry.packetsLost}';
    final rtt = entry.rttMs != null ? ' rtt:${entry.rttMs}ms' : '';
    return '${entry.label}: $res $fps $kbps $loss$rtt';
  }

  String _formatAudio(AudioTrackStatsEntry entry) {
    final kbps = '${entry.bitrateKbps.toStringAsFixed(0)}kbps';
    return '${entry.label}: $kbps loss:${entry.packetsLost}';
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final textStyles = context.textStyles;
    final current = snapshot;

    return Positioned(
      top: topOffset,
      left: leftInset,
      right: rightInset,
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
        decoration: BoxDecoration(
          color: colors.callBackground.withValues(alpha: 0.85),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: colors.outline.withValues(alpha: 0.5)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Call Stats (Debug)',
                    style: textStyles.labelMedium.copyWith(
                      color: colors.primary,
                    ),
                  ),
                ),
                InkWell(
                  onTap: onClose,
                  child: Icon(
                    Icons.close_rounded,
                    size: 16,
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            if (current == null)
              Text('Collecting stats...', style: textStyles.caption)
            else ...[
              if (current.outgoingVideo != null)
                Text(
                  _formatVideo(current.outgoingVideo!),
                  style: textStyles.caption,
                ),
              for (final video in current.remoteVideos)
                Text(_formatVideo(video), style: textStyles.caption),
              for (final audio in current.audios)
                Text(_formatAudio(audio), style: textStyles.caption),
              if (current.outgoingVideo == null &&
                  current.remoteVideos.isEmpty &&
                  current.audios.isEmpty)
                Text('No active media tracks', style: textStyles.caption),
            ],
          ],
        ),
      ),
    );
  }
}
