import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:livekit_client/livekit_client.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../../../core/network/api_exception.dart';
import '../../../../core/network/supabase_provider.dart';
import '../../../../core/router/route_names.dart';
import '../../../../core/utils/date_time_utils.dart';
import '../../../../core/utils/extensions.dart';
import '../../../../core/utils/route_transition_runner.dart';
import '../../../../core/widgets/app_error_banner.dart';
import '../../../../core/widgets/app_loading_indicator.dart';
import '../../../../core/widgets/app_user_avatar.dart';
import '../../../../core/widgets/media_toggle_button.dart';
import '../../../auth/providers/auth_provider.dart';
import '../../data/models/meeting.dart';
import '../../data/models/meeting_participant.dart';
import '../../data/models/meeting_preview.dart';
import '../../providers/meeting_session_provider.dart';
import '../widgets/meeting_qr_sheet.dart';

class LobbyScreen extends ConsumerStatefulWidget {
  const LobbyScreen({
    super.key,
    required this.code,
    this.initialPreview,
  });

  final String code;
  final MeetingPreview? initialPreview;

  @override
  ConsumerState<LobbyScreen> createState() => _LobbyScreenState();
}

class _LobbyScreenState extends ConsumerState<LobbyScreen> {
  // region: STATE & LIFECYCLE
  bool _isWaitingInLobby = false;
  bool _isJoiningAsHost = false;
  bool _hostCancelled = false;
  String? _inlineError;
  MeetingPreview? _cachedPreview;

  LocalVideoTrack? _previewTrack;
  bool _isCreatingPreview = false;
  bool _cameraPermissionDenied = false;
  bool _micPermissionDenied = false;
  bool _hasPermanentlyDeniedPermission = false;
  bool _transitionCompleted = false;
  bool _didScheduleTransitionInit = false;
  VoidCallback? _cancelTransitionInit;

  @override
  void initState() {
    super.initState();
    _cachedPreview = widget.initialPreview;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_didScheduleTransitionInit) {
      _didScheduleTransitionInit = true;
      _cancelTransitionInit = runAfterRouteTransition(context, () {
        if (!mounted) {
          return;
        }
        setState(() {
          _transitionCompleted = true;
        });
        ref.read(meetingSessionProvider.notifier).clearJoinError();
        if (widget.initialPreview == null ||
            widget.initialPreview!.previewParticipants.isEmpty) {
          ref.invalidate(meetingPreviewProvider(widget.code));
        }
        unawaited(_initPermissionsAndPreview());
      });
    }
  }

  @override
  void dispose() {
    _cancelTransitionInit?.call();
    _cancelTransitionInit = null;
    unawaited(_releasePreviewTrack(notify: false));
    super.dispose();
  }
  // endregion

  // region: PERMISSIONS & PREVIEW TRACK
  Future<void> _initPermissionsAndPreview() async {
    final useMock = ref.read(useMockApiProvider);
    if (useMock || kIsWeb) {
      return;
    }

    bool cameraGranted = false;
    bool micGranted = false;
    bool cameraPermanent = false;
    bool micPermanent = false;

    try {
      final statuses = await [
        Permission.camera,
        Permission.microphone,
        if (defaultTargetPlatform == TargetPlatform.android)
          Permission.bluetoothConnect,
      ].request();

      final camStatus = statuses[Permission.camera];
      final micStatus = statuses[Permission.microphone];

      cameraGranted = camStatus?.isGranted == true || camStatus?.isLimited == true;
      micGranted = micStatus?.isGranted == true || micStatus?.isLimited == true;
      cameraPermanent = camStatus?.isPermanentlyDenied == true;
      micPermanent = micStatus?.isPermanentlyDenied == true;
    } catch (_) {
      cameraGranted = true;
      micGranted = true;
    }

    if (!mounted) {
      return;
    }

    final session = ref.read(meetingSessionProvider);
    final nextCameraOn = session.isCameraOn && cameraGranted;
    final nextMicOn = session.isMicOn && micGranted;

    ref.read(meetingSessionProvider.notifier).setDefaults(
      micOn: nextMicOn,
      cameraOn: nextCameraOn,
    );

    setState(() {
      _cameraPermissionDenied = !cameraGranted;
      _micPermissionDenied = !micGranted;
      _hasPermanentlyDeniedPermission = cameraPermanent || micPermanent;
    });

    if (nextCameraOn) {
      await _startPreviewTrack(isFrontCamera: session.isFrontCamera);
    }
  }

  Future<void> _startPreviewTrack({required bool isFrontCamera}) async {
    final useMock = ref.read(useMockApiProvider);
    if (useMock || _isCreatingPreview || _previewTrack != null) {
      return;
    }
    _isCreatingPreview = true;
    try {
      final track = await LocalVideoTrack.createCameraTrack(
        CameraCaptureOptions(
          cameraPosition:
              isFrontCamera ? CameraPosition.front : CameraPosition.back,
          params: VideoParametersPresets.h720_169,
        ),
      );
      await track.start();
      if (!mounted || !ref.read(meetingSessionProvider).isCameraOn) {
        await track.stop();
        await track.dispose();
        return;
      }
      setState(() {
        _previewTrack = track;
      });
    } catch (_) {
      if (mounted) {
        ref.read(meetingSessionProvider.notifier).setDefaults(
          micOn: ref.read(meetingSessionProvider).isMicOn,
          cameraOn: false,
        );
      }
    } finally {
      _isCreatingPreview = false;
    }
  }

  Future<void> _releasePreviewTrack({bool notify = true}) async {
    final track = _previewTrack;
    _previewTrack = null;
    if (notify && mounted) {
      setState(() {});
    }
    if (track != null) {
      try {
        await track.stop();
      } catch (_) {}
      try {
        await track.dispose();
      } catch (_) {}
    }
  }

  Future<void> _toggleLobbyMic() async {
    final session = ref.read(meetingSessionProvider);
    if (!session.isMicOn && _micPermissionDenied) {
      try {
        final status = await Permission.microphone.request();
        final granted = status.isGranted || status.isLimited;
        if (!mounted) {
          return;
        }
        setState(() {
          _micPermissionDenied = !granted;
          _hasPermanentlyDeniedPermission =
              _hasPermanentlyDeniedPermission || status.isPermanentlyDenied;
        });
        if (!granted) {
          return;
        }
      } catch (_) {}
    }
    await ref.read(meetingSessionProvider.notifier).toggleMic();
  }

  Future<void> _toggleLobbyCamera() async {
    final session = ref.read(meetingSessionProvider);
    if (!session.isCameraOn) {
      if (_cameraPermissionDenied) {
        try {
          final status = await Permission.camera.request();
          final granted = status.isGranted || status.isLimited;
          if (!mounted) {
            return;
          }
          setState(() {
            _cameraPermissionDenied = !granted;
            _hasPermanentlyDeniedPermission =
                _hasPermanentlyDeniedPermission || status.isPermanentlyDenied;
          });
          if (!granted) {
            return;
          }
        } catch (_) {}
      }
      await ref.read(meetingSessionProvider.notifier).toggleCamera();
      if (mounted && ref.read(meetingSessionProvider).isCameraOn) {
        await _startPreviewTrack(
          isFrontCamera: ref.read(meetingSessionProvider).isFrontCamera,
        );
      }
      return;
    }

    await ref.read(meetingSessionProvider.notifier).toggleCamera();
    await _releasePreviewTrack();
  }

  Future<void> _toggleCameraFacing() async {
    await ref.read(meetingSessionProvider.notifier).toggleCameraFacing();
    final track = _previewTrack;
    if (track != null) {
      final isFront = ref.read(meetingSessionProvider).isFrontCamera;
      try {
        await track.setCameraPosition(
          isFront ? CameraPosition.front : CameraPosition.back,
        );
        if (mounted) {
          setState(() {});
        }
      } catch (_) {}
    }
  }
  // endregion

  // region: ACTIONS
  Future<void> _requestOrJoin(String title, {required bool isHost}) async {
    setState(() {
      _inlineError = null;
      _hostCancelled = false;
      _isJoiningAsHost = isHost;
      _isWaitingInLobby = !isHost;
    });

    final status = await ref
        .read(meetingSessionProvider.notifier)
        .requestJoin(code: widget.code, title: title);

    if (!mounted) {
      return;
    }

    if (isHost && _hostCancelled) {
      await ref.read(meetingSessionProvider.notifier).leaveCall();
      return;
    }

    if (status == null) {
      final error = ref.read(meetingSessionProvider).errorMessage;
      setState(() {
        _isJoiningAsHost = false;
        _isWaitingInLobby = false;
        _inlineError = error ?? UnknownException.defaultMessage;
      });
      return;
    }

    if (status == 'admitted') {
      setState(() {
        _isJoiningAsHost = false;
        _isWaitingInLobby = false;
      });
      await _releasePreviewTrack();
      if (!mounted) {
        return;
      }
      context.pushReplacement(RouteNames.meetingLocation(widget.code));
      return;
    }

    setState(() {
      _isJoiningAsHost = false;
      _isWaitingInLobby = true;
    });
  }

  Future<void> _cancelJoin() async {
    if (_isJoiningAsHost) {
      setState(() {
        _hostCancelled = true;
        _isJoiningAsHost = false;
      });
      return;
    }
    if (_isWaitingInLobby) {
      setState(() {
        _isWaitingInLobby = false;
      });
      await ref.read(meetingSessionProvider.notifier).cancelJoinRequest();
    }
  }

  Future<void> _enterAdmittedCall(String meetingId) async {
    await ref
        .read(meetingSessionProvider.notifier)
        .activateAdmittedCall(meetingId);
    await _releasePreviewTrack();
    if (!mounted) {
      return;
    }
    context.pushReplacement(RouteNames.meetingLocation(widget.code));
  }

  Future<void> _showDeviceSettingsSheet() {
    return showModalBottomSheet<void>(
      context: context,
      builder: (_) => _DeviceSettingsSheet(
        onSelectAudio: (device) {
          ref.read(meetingSessionProvider.notifier).setAudioOutput(device);
        },
        onToggleCameraFacing: _toggleCameraFacing,
      ),
    );
  }

  String? get _permissionBannerMessage {
    if (_cameraPermissionDenied && _micPermissionDenied) {
      return 'Camera and microphone access denied. You can still join with audio and video off.';
    }
    if (_cameraPermissionDenied) {
      return 'Camera access denied. You can still join with camera off.';
    }
    if (_micPermissionDenied) {
      return 'Microphone access denied. You can still join muted.';
    }
    return null;
  }
  // endregion

  // region: BUILD
  @override
  Widget build(BuildContext context) {
    final isMicOn = ref.watch(
      meetingSessionProvider.select((s) => s.isMicOn),
    );
    final isCameraOn = ref.watch(
      meetingSessionProvider.select((s) => s.isCameraOn),
    );
    final isFrontCamera = ref.watch(
      meetingSessionProvider.select((s) => s.isFrontCamera),
    );
    final audioOutput = ref.watch(
      meetingSessionProvider.select((s) => s.audioOutput),
    );
    final sessionMeetingId = ref.watch(
      meetingSessionProvider.select((s) => s.meetingId),
    );

    if (_transitionCompleted) {
      ref.listen<AsyncValue<MeetingPreview>>(
        meetingPreviewProvider(widget.code),
        (_, next) {
          final loaded = next.asData?.value;
          if (loaded != null && mounted) {
            _cachedPreview = loaded;
          }
        },
      );
    }

    final watchedPreviewAsync = _transitionCompleted
        ? ref.watch(meetingPreviewProvider(widget.code))
        : (_cachedPreview != null
              ? AsyncData(_cachedPreview!)
              : const AsyncLoading<MeetingPreview>());
    final previewAsync = watchedPreviewAsync.isLoading && _cachedPreview != null
        ? AsyncData(_cachedPreview!)
        : watchedPreviewAsync;
    final authUser = ref.watch(authControllerProvider).asData?.value;
    final authEmail = authUser?.email ?? authUser?.displayName ?? 'You';
    final useMock = ref.watch(useMockApiProvider);
    final colors = context.colors;
    final colorScheme = context.colorScheme;
    final textStyles = context.textStyles;

    if (_isWaitingInLobby && sessionMeetingId.isNotEmpty) {
      ref.listen<AsyncValue<MeetingParticipant?>>(
        myParticipantRowProvider(sessionMeetingId),
        (_, next) {
          final row = next.asData?.value;
          if (!_isWaitingInLobby || row == null) {
            return;
          }
          if (row.isAdmitted) {
            setState(() => _isWaitingInLobby = false);
            _enterAdmittedCall(sessionMeetingId);
          } else if (row.isDenied) {
            setState(() {
              _isWaitingInLobby = false;
              _inlineError = 'The host denied your request';
            });
          }
        },
      );

      ref.listen<AsyncValue<Meeting?>>(
        meetingStatusProvider(sessionMeetingId),
        (_, next) {
          final liveMeeting = next.asData?.value;
          if (_isWaitingInLobby && liveMeeting != null && liveMeeting.isEnded) {
            setState(() {
              _isWaitingInLobby = false;
            });
            ref.invalidate(meetingPreviewProvider(widget.code));
          }
        },
      );
    }

    final preview = previewAsync.asData?.value ?? _cachedPreview;
    final meetingTitle = preview?.title ?? 'Meeting';
    final isHost =
        preview != null && authUser != null && preview.hostId == authUser.id;
    final isBusyJoining = _isJoiningAsHost || _isWaitingInLobby;
    final previewError = previewAsync.hasError
        ? ApiException.friendlyMessage(previewAsync.error!)
        : null;
    final isEndedError = previewError == 'This meeting has ended.';
    final permissionMessage = _permissionBannerMessage;

    return PopScope(
      canPop: !isBusyJoining,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && isBusyJoining) {
          _cancelJoin();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                meetingTitle,
                style: textStyles.titleMedium,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      widget.code,
                      style: textStyles.caption,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (!isEndedError)
                    IconButton(
                      onPressed: () => MeetingQrSheet.show(
                        context,
                        code: widget.code,
                        title: meetingTitle,
                      ),
                      tooltip: 'Show QR code',
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.only(left: 6),
                      constraints: const BoxConstraints(
                        minWidth: 28,
                        minHeight: 24,
                      ),
                      icon: const Icon(Icons.qr_code_rounded, size: 18),
                    ),
                ],
              ),
            ],
          ),
          actions: [
            IconButton(
              onPressed: _toggleCameraFacing,
              tooltip: isFrontCamera
                  ? 'Switch to rear camera'
                  : 'Switch to front camera',
              icon: const Icon(Icons.cameraswitch_outlined),
            ),
            IconButton(
              onPressed: _showDeviceSettingsSheet,
              tooltip: 'Device settings',
              icon: const Icon(Icons.tune_rounded),
            ),
          ],
        ),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: isEndedError
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const SizedBox(height: 36),
                          Icon(
                            Icons.event_busy_rounded,
                            size: 56,
                            color: colors.onSurfaceVariant,
                          ),
                          const SizedBox(height: 16),
                          Text(
                            'This meeting has ended',
                            style: textStyles.titleLarge,
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            widget.code,
                            style: textStyles.caption,
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 24),
                          ElevatedButton(
                            onPressed: () => context.goNamed(RouteNames.home),
                            child: const Text('Back to Home'),
                          ),
                        ],
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (preview != null &&
                              !preview.hostInCall &&
                              !isHost) ...[
                            Text(
                              "The host hasn't joined yet",
                              style: textStyles.bodyMedium.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 12),
                          ],
                          _CameraPreviewCard(
                            userEmail: authEmail,
                            userAvatarUrl: authUser?.avatarUrl,
                            isMicOn: isMicOn,
                            isCameraOn: isCameraOn,
                            isFrontCamera: isFrontCamera,
                            previewTrack: useMock ? null : _previewTrack,
                            overlayText: _isJoiningAsHost
                                ? 'Joining the meeting...'
                                : _isWaitingInLobby
                                ? 'Asking to join. Waiting for the host to let you in...'
                                : null,
                            onToggleMic: _toggleLobbyMic,
                            onToggleCamera: _toggleLobbyCamera,
                          ),
                          if (permissionMessage != null) ...[
                            const SizedBox(height: 12),
                            _PermissionNoticeBanner(
                              message: permissionMessage,
                              showSettingsButton:
                                  _hasPermanentlyDeniedPermission ||
                                  _cameraPermissionDenied ||
                                  _micPermissionDenied,
                              onOpenSettings: () => openAppSettings(),
                            ),
                          ],
                          const SizedBox(height: 16),
                          _DeviceSettingsStrip(
                            audioOutput: audioOutput,
                            isFrontCamera: isFrontCamera,
                            onTapAudio: _showDeviceSettingsSheet,
                            onTapCameraSwitch: _toggleCameraFacing,
                          ),
                          const SizedBox(height: 20),
                          _LobbyParticipantsSection(
                            previewAsync: previewAsync,
                            onRetry: () => ref.invalidate(
                              meetingPreviewProvider(widget.code),
                            ),
                          ),
                          if (_inlineError != null) ...[
                            const SizedBox(height: 16),
                            AppErrorBanner(message: _inlineError!),
                          ],
                          const SizedBox(height: 24),
                          if (isBusyJoining)
                            SizedBox(
                              height: 52,
                              child: OutlinedButton(
                                onPressed: _cancelJoin,
                                child: const Text('Cancel'),
                              ),
                            )
                          else
                            SizedBox(
                              height: 52,
                              child: ElevatedButton.icon(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: colors.joinGreen,
                                  foregroundColor: colorScheme.onSecondary,
                                ),
                                onPressed: previewAsync.hasError ||
                                        previewAsync.isLoading
                                    ? null
                                    : () => _requestOrJoin(
                                          meetingTitle,
                                          isHost: isHost,
                                        ),
                                icon: const Icon(
                                  Icons.videocam_rounded,
                                  size: 20,
                                ),
                                label: Text(
                                  isHost ? 'Join now' : 'Ask to join',
                                ),
                              ),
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
  // endregion
}

class _PermissionNoticeBanner extends StatelessWidget {
  const _PermissionNoticeBanner({
    required this.message,
    required this.showSettingsButton,
    required this.onOpenSettings,
  });

  final String message;
  final bool showSettingsButton;
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final colorScheme = context.colorScheme;
    final textStyles = context.textStyles;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.outline.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          Icon(
            Icons.info_outline_rounded,
            size: 18,
            color: colors.warningAmber,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: textStyles.bodySmall,
            ),
          ),
          if (showSettingsButton)
            TextButton(
              onPressed: onOpenSettings,
              child: const Text('Settings'),
            ),
        ],
      ),
    );
  }
}

class _CameraPreviewCard extends StatelessWidget {
  const _CameraPreviewCard({
    required this.userEmail,
    required this.isMicOn,
    required this.isCameraOn,
    required this.isFrontCamera,
    required this.onToggleMic,
    required this.onToggleCamera,
    this.userAvatarUrl,
    this.previewTrack,
    this.overlayText,
  });

  final String userEmail;
  final String? userAvatarUrl;
  final bool isMicOn;
  final bool isCameraOn;
  final bool isFrontCamera;
  final LocalVideoTrack? previewTrack;
  final VoidCallback onToggleMic;
  final VoidCallback onToggleCamera;
  final String? overlayText;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final colorScheme = context.colorScheme;
    final textStyles = context.textStyles;
    final showLiveVideo = isCameraOn && previewTrack != null;
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final previewContent = showLiveVideo
        ? LayoutBuilder(
            key: const ValueKey<String>('preview'),
            builder: (context, constraints) {
              final snappedW = snapLogicalToPhysicalPixels(
                constraints.maxWidth,
                dpr,
              );
              final snappedH = snapLogicalToPhysicalPixels(
                constraints.maxHeight,
                dpr,
              );
              if (snappedW <= 0 || snappedH <= 0) {
                return const SizedBox.shrink();
              }
              return ColoredBox(
                color: colors.callBackground,
                child: Center(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(24),
                    clipBehavior: Clip.hardEdge,
                    child: RepaintBoundary(
                      child: SizedBox(
                        width: snappedW,
                        height: snappedH,
                        child: VideoTrackRenderer(
                          previewTrack!,
                          fit: VideoViewFit.cover,
                          mirrorMode: isFrontCamera
                              ? VideoViewMirrorMode.mirror
                              : VideoViewMirrorMode.off,
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          )
        : Center(
            key: ValueKey<String>(
              'placeholder_${isCameraOn ? 'on' : 'off'}_$isFrontCamera',
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AppUserAvatar(
                  nameOrEmail: userEmail,
                  avatarUrl: userAvatarUrl,
                  radius: 44,
                  backgroundColor: isCameraOn
                      ? colors.primary
                      : colorScheme.surfaceContainer,
                  foregroundColor: isCameraOn
                      ? Colors.white
                      : colors.onSurfaceVariant,
                ),
                const SizedBox(height: 14),
                Text(
                  isCameraOn
                      ? 'Camera preview (${isFrontCamera ? 'Front' : 'Rear'})'
                      : 'Camera is off',
                  style: textStyles.bodyMedium.copyWith(
                    color: isCameraOn ? Colors.white : colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          );

    return AspectRatio(
      aspectRatio: 3 / 4,
      child: Container(
        clipBehavior: showLiveVideo ? Clip.hardEdge : Clip.antiAlias,
        decoration: BoxDecoration(
          color: isCameraOn
              ? colors.callBackground
              : colorScheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(24),
          border: showLiveVideo
              ? null
              : Border.all(color: colors.outline.withValues(alpha: 0.4)),
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              switchInCurve: Curves.easeOut,
              switchOutCurve: Curves.easeIn,
              child: previewContent,
            ),
            if (overlayText != null)
              Positioned.fill(
                child: Container(
                  color: colors.callBackground.withValues(alpha: 0.62),
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const CircularProgressIndicator(color: Colors.white),
                      const SizedBox(height: 16),
                      Text(
                        overlayText!,
                        style: textStyles.bodyMedium.copyWith(
                          color: Colors.white,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
              ),
            Positioned(
              left: 16,
              right: 16,
              bottom: 18,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  MediaToggleButton(
                    isActive: isMicOn,
                    activeIcon: Icons.mic_rounded,
                    inactiveIcon: Icons.mic_off_rounded,
                    tooltip: isMicOn
                        ? 'Turn off microphone'
                        : 'Turn on microphone',
                    onPressed: onToggleMic,
                  ),
                  const SizedBox(width: 20),
                  MediaToggleButton(
                    isActive: isCameraOn,
                    activeIcon: Icons.videocam_rounded,
                    inactiveIcon: Icons.videocam_off_rounded,
                    tooltip: isCameraOn ? 'Turn off camera' : 'Turn on camera',
                    onPressed: onToggleCamera,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DeviceSettingsStrip extends StatelessWidget {
  const _DeviceSettingsStrip({
    required this.audioOutput,
    required this.isFrontCamera,
    required this.onTapAudio,
    required this.onTapCameraSwitch,
  });

  final AudioOutputDevice audioOutput;
  final bool isFrontCamera;
  final VoidCallback onTapAudio;
  final VoidCallback onTapCameraSwitch;

  @override
  Widget build(BuildContext context) {
    final audioIcon = switch (audioOutput) {
      AudioOutputDevice.speaker => Icons.volume_up_rounded,
      AudioOutputDevice.earpiece => Icons.phone_in_talk_rounded,
      AudioOutputDevice.bluetooth => Icons.bluetooth_audio_rounded,
    };

    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 10,
      runSpacing: 8,
      children: [
        ActionChip(
          avatar: Icon(audioIcon, size: 18),
          label: Text(audioOutput.label),
          onPressed: onTapAudio,
        ),
        ActionChip(
          avatar: const Icon(Icons.cameraswitch_outlined, size: 18),
          label: Text(isFrontCamera ? 'Front camera' : 'Rear camera'),
          onPressed: onTapCameraSwitch,
        ),
      ],
    );
  }
}

class _LobbyParticipantsSection extends StatelessWidget {
  const _LobbyParticipantsSection({
    required this.previewAsync,
    required this.onRetry,
  });

  final AsyncValue<MeetingPreview> previewAsync;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final textStyles = context.textStyles;

    return previewAsync.when(
      loading: () => const Padding(
        padding: EdgeInsets.symmetric(vertical: 12),
        child: AppLoadingIndicator(size: 20),
      ),
      error: (error, _) {
        return Column(
          children: [
            AppErrorBanner(message: ApiException.friendlyMessage(error)),
            const SizedBox(height: 8),
            TextButton(
              onPressed: onRetry,
              child: const Text('Retry'),
            ),
          ],
        );
      },
      data: (preview) {
        final participants = preview.previewParticipants;
        if (participants.isEmpty) {
          return Text(
            'No one else is here yet',
            style: textStyles.bodyMedium.copyWith(
              color: colors.onSurfaceVariant,
            ),
            textAlign: TextAlign.center,
          );
        }
        return Column(
          children: [
            _AvatarStack(participants: participants),
            const SizedBox(height: 8),
            Text(
              _summaryText(participants),
              style: textStyles.bodyMedium.copyWith(
                color: colors.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        );
      },
    );
  }

  String _summaryText(List<MeetingPreviewParticipant> participants) {
    if (participants.length == 1) {
      return '${participants.first.displayName} is in this call';
    }
    if (participants.length == 2) {
      return '${participants[0].displayName} and ${participants[1].displayName} are in this call';
    }
    final remaining = participants.length - 2;
    final suffix = remaining == 1 ? 'other' : 'others';
    return '${participants[0].displayName}, ${participants[1].displayName}, and $remaining $suffix are in this call';
  }
}

class _AvatarStack extends StatelessWidget {
  const _AvatarStack({required this.participants});

  final List<MeetingPreviewParticipant> participants;

  @override
  Widget build(BuildContext context) {
    final visible = participants.take(4).toList();
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (int i = 0; i < visible.length; i++)
          Padding(
            padding: EdgeInsets.only(left: i == 0 ? 0 : 6),
            child: AppUserAvatar(
              nameOrEmail: visible[i].displayName,
              radius: 18,
            ),
          ),
      ],
    );
  }
}

class _DeviceSettingsSheet extends ConsumerWidget {
  const _DeviceSettingsSheet({
    required this.onSelectAudio,
    required this.onToggleCameraFacing,
  });

  final ValueChanged<AudioOutputDevice> onSelectAudio;
  final VoidCallback onToggleCameraFacing;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(meetingSessionProvider);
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
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              child: Text(
                'Device settings',
                style: textStyles.titleMedium,
              ),
            ),
            const SizedBox(height: 8),
            for (final device in AudioOutputDevice.values)
              ListTile(
                onTap: () {
                  onSelectAudio(device);
                  Navigator.of(context).pop();
                },
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                leading: Icon(
                  switch (device) {
                    AudioOutputDevice.speaker => Icons.volume_up_rounded,
                    AudioOutputDevice.earpiece => Icons.phone_in_talk_rounded,
                    AudioOutputDevice.bluetooth => Icons.bluetooth_audio_rounded,
                  },
                  color: session.audioOutput == device
                      ? colors.primary
                      : colors.onSurfaceVariant,
                ),
                title: Text(device.label, style: textStyles.bodyLarge),
                trailing: session.audioOutput == device
                    ? Icon(Icons.check_rounded, color: colors.primary)
                    : null,
              ),
            const Divider(),
            ListTile(
              onTap: () {
                onToggleCameraFacing();
                Navigator.of(context).pop();
              },
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              leading: const Icon(Icons.cameraswitch_outlined),
              title: const Text('Camera facing'),
              trailing: Text(
                session.isFrontCamera ? 'Front' : 'Rear',
                style: textStyles.labelMedium.copyWith(color: colors.primary),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
