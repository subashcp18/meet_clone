import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:livekit_client/livekit_client.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/network/supabase_provider.dart';
import '../data/repositories/livekit_token_repository.dart';

part 'room_provider.g.dart';

enum RoomConnectionStatus {
  disconnected,
  connecting,
  connected,
  reconnecting,
}

enum CallAudioRoute {
  speaker,
  earpiece,
  bluetooth,
}

@immutable
class ParticipantTrackInfo {
  const ParticipantTrackInfo({
    required this.identity,
    this.videoTrack,
    this.isVideoMuted = true,
    this.isAudioMuted = true,
    this.isScreenShare = false,
    this.isSpeaking = false,
  });

  final String identity;
  final VideoTrack? videoTrack;
  final bool isVideoMuted;
  final bool isAudioMuted;
  final bool isScreenShare;
  final bool isSpeaking;
}

@immutable
class RoomControllerState {
  const RoomControllerState({
    this.room,
    this.meetingId = '',
    this.code = '',
    this.connectionStatus = RoomConnectionStatus.disconnected,
    this.localParticipant,
    this.remoteParticipants = const <String, RemoteParticipant>{},
    this.activeSpeakerIds = const <String>{},
    this.tracksByIdentity = const <String, ParticipantTrackInfo>{},
    this.hasConnectedOnce = false,
    this.isMicrophoneEnabled = false,
    this.isCameraEnabled = false,
    this.remoteMuteSequence = 0,
    this.disconnectReason,
    this.errorMessage,
    this.isMockMode = true,
  });

  final Room? room;
  final String meetingId;
  final String code;
  final RoomConnectionStatus connectionStatus;
  final LocalParticipant? localParticipant;
  final Map<String, RemoteParticipant> remoteParticipants;
  final Set<String> activeSpeakerIds;
  final Map<String, ParticipantTrackInfo> tracksByIdentity;
  final bool hasConnectedOnce;
  final bool isMicrophoneEnabled;
  final bool isCameraEnabled;
  final int remoteMuteSequence;
  final DisconnectReason? disconnectReason;
  final String? errorMessage;
  final bool isMockMode;

  bool get isConnected => connectionStatus == RoomConnectionStatus.connected;

  RoomControllerState copyWith({
    Room? room,
    bool clearRoom = false,
    String? meetingId,
    String? code,
    RoomConnectionStatus? connectionStatus,
    LocalParticipant? localParticipant,
    bool clearLocalParticipant = false,
    Map<String, RemoteParticipant>? remoteParticipants,
    Set<String>? activeSpeakerIds,
    Map<String, ParticipantTrackInfo>? tracksByIdentity,
    bool? hasConnectedOnce,
    bool? isMicrophoneEnabled,
    bool? isCameraEnabled,
    int? remoteMuteSequence,
    DisconnectReason? disconnectReason,
    bool clearDisconnectReason = false,
    String? errorMessage,
    bool clearErrorMessage = false,
    bool? isMockMode,
  }) {
    return RoomControllerState(
      room: clearRoom ? null : (room ?? this.room),
      meetingId: meetingId ?? this.meetingId,
      code: code ?? this.code,
      connectionStatus: connectionStatus ?? this.connectionStatus,
      localParticipant: clearLocalParticipant
          ? null
          : (localParticipant ?? this.localParticipant),
      remoteParticipants: remoteParticipants ?? this.remoteParticipants,
      activeSpeakerIds: activeSpeakerIds ?? this.activeSpeakerIds,
      tracksByIdentity: tracksByIdentity ?? this.tracksByIdentity,
      hasConnectedOnce: hasConnectedOnce ?? this.hasConnectedOnce,
      isMicrophoneEnabled: isMicrophoneEnabled ?? this.isMicrophoneEnabled,
      isCameraEnabled: isCameraEnabled ?? this.isCameraEnabled,
      remoteMuteSequence: remoteMuteSequence ?? this.remoteMuteSequence,
      disconnectReason: clearDisconnectReason
          ? null
          : (disconnectReason ?? this.disconnectReason),
      errorMessage: clearErrorMessage
          ? null
          : (errorMessage ?? this.errorMessage),
      isMockMode: isMockMode ?? this.isMockMode,
    );
  }
}

@Riverpod(keepAlive: true)
class RoomController extends _$RoomController {
  Room? _room;
  EventsListener<RoomEvent>? _roomListener;
  String? _pinnedIdentity;
  bool _isDisconnecting = false;
  bool _isLocalMuteInFlight = false;
  bool _cameraWasOnBeforeBackground = false;
  bool _connectInFlight = false;

  @override
  FutureOr<RoomControllerState> build() {
    ref.onDispose(() {
      unawaited(_cleanupRoom());
    });
    final isMock = ref.watch(useMockApiProvider);
    return RoomControllerState(isMockMode: isMock);
  }

  RoomControllerState get _current =>
      state.asData?.value ?? RoomControllerState(isMockMode: ref.read(useMockApiProvider));

  void _emit(RoomControllerState next) {
    state = AsyncData(next);
  }

  Future<({bool micEnabled, bool cameraEnabled})> connectToMeeting({
    required String code,
    required String meetingId,
    required bool initialMicOn,
    required bool initialCameraOn,
    required bool isFrontCamera,
    required CallAudioRoute audioRoute,
  }) async {
    final useMock = ref.read(useMockApiProvider);
    if (useMock) {
      _emit(
        RoomControllerState(
          meetingId: meetingId,
          code: code,
          connectionStatus: RoomConnectionStatus.connected,
          hasConnectedOnce: true,
          isMicrophoneEnabled: initialMicOn,
          isCameraEnabled: initialCameraOn,
          isMockMode: true,
        ),
      );
      return (micEnabled: initialMicOn, cameraEnabled: initialCameraOn);
    }

    if (_connectInFlight) {
      return (
        micEnabled: _current.isMicrophoneEnabled,
        cameraEnabled: _current.isCameraEnabled,
      );
    }
    if (_room != null &&
        _current.meetingId == meetingId &&
        (_current.connectionStatus == RoomConnectionStatus.connected ||
            _current.connectionStatus == RoomConnectionStatus.connecting)) {
      return (
        micEnabled: _current.isMicrophoneEnabled,
        cameraEnabled: _current.isCameraEnabled,
      );
    }

    _connectInFlight = true;
    _isDisconnecting = false;
    _pinnedIdentity = null;

    try {
      await _cleanupRoom();

      _emit(
        RoomControllerState(
          meetingId: meetingId,
          code: code,
          connectionStatus: RoomConnectionStatus.connecting,
          isMockMode: false,
        ),
      );

      final tokenResult = await ref
          .read(liveKitTokenRepositoryProvider)
          .fetchToken(code);

      final tokenData = tokenResult.when(
        success: (value) => value,
        failure: (exception) {
          _emit(
            _current.copyWith(
              connectionStatus: RoomConnectionStatus.disconnected,
              errorMessage: exception.message,
            ),
          );
          return null;
        },
      );

      if (tokenData == null) {
        return (micEnabled: false, cameraEnabled: false);
      }

      final room = Room(
        roomOptions: RoomOptions(
          adaptiveStream: true,
          dynacast: true,
          defaultCameraCaptureOptions: CameraCaptureOptions(
            cameraPosition:
                isFrontCamera ? CameraPosition.front : CameraPosition.back,
            params: VideoParametersPresets.h360_169,
          ),
          defaultVideoPublishOptions: const VideoPublishOptions(
            simulcast: true,
          ),
          defaultAudioCaptureOptions: const AudioCaptureOptions(
            echoCancellation: true,
            noiseSuppression: true,
            autoGainControl: true,
          ),
          defaultAudioOutputOptions: AudioOutputOptions(
            speakerOn: audioRoute == CallAudioRoute.speaker,
          ),
        ),
      );

      _room = room;
      _attachRoomListeners(room);

      await room.connect(
        tokenData.url,
        tokenData.token,
        connectOptions: const ConnectOptions(autoSubscribe: true),
      );

      await applyAudioRoute(audioRoute);

      var micEnabled = false;
      var cameraEnabled = false;

      if (initialMicOn) {
        micEnabled = await _safeSetMicEnabled(room, true);
      }
      if (initialCameraOn) {
        cameraEnabled = await _safeSetCameraEnabled(
          room,
          true,
          isFrontCamera: isFrontCamera,
        );
      }

      _refreshRoomSnapshot(
        connectionStatus: RoomConnectionStatus.connected,
        hasConnectedOnce: true,
        isMicrophoneEnabled: micEnabled,
        isCameraEnabled: cameraEnabled,
        clearDisconnectReason: true,
        clearErrorMessage: true,
      );

      return (micEnabled: micEnabled, cameraEnabled: cameraEnabled);
    } catch (error) {
      await _cleanupRoom();
      _emit(
        _current.copyWith(
          clearRoom: true,
          clearLocalParticipant: true,
          connectionStatus: RoomConnectionStatus.disconnected,
          errorMessage: error.toString(),
        ),
      );
      return (micEnabled: false, cameraEnabled: false);
    } finally {
      _connectInFlight = false;
    }
  }

  Future<bool> setMicrophoneEnabled(bool enabled) async {
    if (_current.isMockMode) {
      _emit(_current.copyWith(isMicrophoneEnabled: enabled));
      return enabled;
    }
    final room = _room;
    if (room == null || room.connectionState == ConnectionState.disconnected) {
      _emit(_current.copyWith(isMicrophoneEnabled: false));
      return false;
    }
    final actual = await _safeSetMicEnabled(room, enabled);
    _refreshRoomSnapshot(isMicrophoneEnabled: actual);
    return actual;
  }

  Future<bool> setCameraEnabled(
    bool enabled, {
    required bool isFrontCamera,
  }) async {
    if (_current.isMockMode) {
      _emit(_current.copyWith(isCameraEnabled: enabled));
      return enabled;
    }
    final room = _room;
    if (room == null || room.connectionState == ConnectionState.disconnected) {
      _emit(_current.copyWith(isCameraEnabled: false));
      return false;
    }
    final actual = await _safeSetCameraEnabled(
      room,
      enabled,
      isFrontCamera: isFrontCamera,
    );
    _refreshRoomSnapshot(isCameraEnabled: actual);
    return actual;
  }

  Future<void> setCameraPosition({required bool isFrontCamera}) async {
    if (_current.isMockMode) {
      return;
    }
    final pub = _room?.localParticipant?.getTrackPublicationBySource(
      TrackSource.camera,
    );
    final track = pub?.track;
    if (track is LocalVideoTrack) {
      try {
        await track.setCameraPosition(
          isFrontCamera ? CameraPosition.front : CameraPosition.back,
        );
        _refreshRoomSnapshot();
      } catch (_) {}
    }
  }

  Future<void> applyAudioRoute(CallAudioRoute route) async {
    if (_current.isMockMode) {
      return;
    }
    try {
      if (Hardware.instance.canSwitchSpeakerphone) {
        await Hardware.instance.setSpeakerphoneOn(
          route == CallAudioRoute.speaker,
        );
      }
    } catch (_) {}
  }

  void applyPinFilter(String? pinnedIdentity) {
    if (_pinnedIdentity == pinnedIdentity && _room == null) {
      return;
    }
    _pinnedIdentity = pinnedIdentity;
    final room = _room;
    if (room == null || _current.isMockMode) {
      return;
    }
    for (final participant in room.remoteParticipants.values) {
      final keepVideo =
          pinnedIdentity == null || participant.identity == pinnedIdentity;
      for (final pub in participant.videoTrackPublications) {
        if (pub.isScreenShare) {
          continue;
        }
        if (keepVideo) {
          unawaited(pub.enable());
        } else {
          unawaited(pub.disable());
        }
      }
    }
  }

  Future<void> handleAppLifecyclePaused({required bool isCameraOn}) async {
    _cameraWasOnBeforeBackground = isCameraOn;
    if (_current.isMockMode || !isCameraOn) {
      return;
    }
    final room = _room;
    if (room != null && room.connectionState == ConnectionState.connected) {
      await _safeSetCameraEnabled(room, false, isFrontCamera: true);
      _refreshRoomSnapshot(isCameraEnabled: false);
    }
  }

  Future<bool> handleAppLifecycleResumed({
    required bool isFrontCamera,
  }) async {
    if (!_cameraWasOnBeforeBackground) {
      return false;
    }
    _cameraWasOnBeforeBackground = false;
    if (_current.isMockMode) {
      return true;
    }
    final room = _room;
    if (room == null || room.connectionState != ConnectionState.connected) {
      return false;
    }
    final actual = await _safeSetCameraEnabled(
      room,
      true,
      isFrontCamera: isFrontCamera,
    );
    _refreshRoomSnapshot(isCameraEnabled: actual);
    return actual;
  }

  Future<void> disconnect() async {
    _isDisconnecting = true;
    _pinnedIdentity = null;
    _cameraWasOnBeforeBackground = false;
    await _cleanupRoom();
    _emit(RoomControllerState(isMockMode: ref.read(useMockApiProvider)));
  }

  Future<bool> _safeSetMicEnabled(Room room, bool enabled) async {
    if (enabled) {
      final granted = await _hasPermission(Permission.microphone);
      if (!granted) {
        _emit(
          _current.copyWith(
            errorMessage: 'Microphone permission is required to unmute.',
          ),
        );
        return false;
      }
    }
    _isLocalMuteInFlight = true;
    try {
      await room.localParticipant?.setMicrophoneEnabled(enabled);
      return enabled;
    } catch (_) {
      return false;
    } finally {
      _isLocalMuteInFlight = false;
    }
  }

  Future<bool> _safeSetCameraEnabled(
    Room room,
    bool enabled, {
    required bool isFrontCamera,
  }) async {
    if (enabled) {
      final granted = await _hasPermission(Permission.camera);
      if (!granted) {
        _emit(
          _current.copyWith(
            errorMessage: 'Camera permission is required to turn on video.',
          ),
        );
        return false;
      }
    }
    try {
      await room.localParticipant?.setCameraEnabled(
        enabled,
        cameraCaptureOptions: CameraCaptureOptions(
          cameraPosition:
              isFrontCamera ? CameraPosition.front : CameraPosition.back,
          params: VideoParametersPresets.h360_169,
        ),
      );
      return enabled;
    } catch (_) {
      return false;
    }
  }

  Future<bool> _hasPermission(Permission permission) async {
    try {
      var status = await permission.status;
      if (status.isGranted || status.isLimited) {
        return true;
      }
      if (status.isDenied) {
        status = await permission.request();
        return status.isGranted || status.isLimited;
      }
      return false;
    } catch (_) {
      return true;
    }
  }

  void _attachRoomListeners(Room room) {
    _roomListener?.dispose();
    final listener = room.createListener();
    _roomListener = listener;

    listener
      ..on<ParticipantConnectedEvent>((_) {
        applyPinFilter(_pinnedIdentity);
        _refreshRoomSnapshot();
      })
      ..on<ParticipantDisconnectedEvent>((_) {
        _refreshRoomSnapshot();
      })
      ..on<TrackPublishedEvent>((_) {
        applyPinFilter(_pinnedIdentity);
        _refreshRoomSnapshot();
      })
      ..on<TrackUnpublishedEvent>((_) {
        _refreshRoomSnapshot();
      })
      ..on<TrackSubscribedEvent>((_) {
        applyPinFilter(_pinnedIdentity);
        _refreshRoomSnapshot();
      })
      ..on<TrackUnsubscribedEvent>((_) {
        _refreshRoomSnapshot();
      })
      ..on<LocalTrackPublishedEvent>((_) {
        _refreshRoomSnapshot();
      })
      ..on<LocalTrackUnpublishedEvent>((_) {
        _refreshRoomSnapshot();
      })
      ..on<TrackMutedEvent>((event) {
        if (event.participant.sid == _room?.localParticipant?.sid &&
            event.publication.kind == TrackType.AUDIO &&
            !_isLocalMuteInFlight) {
          _refreshRoomSnapshot(
            isMicrophoneEnabled: false,
            remoteMuteSequence: _current.remoteMuteSequence + 1,
          );
          return;
        }
        _refreshRoomSnapshot();
      })
      ..on<TrackUnmutedEvent>((_) {
        _refreshRoomSnapshot();
      })
      ..on<ActiveSpeakersChangedEvent>((event) {
        final speakerIds = event.speakers.map((p) => p.identity).toSet();
        _refreshRoomSnapshot(activeSpeakerIdsOverride: speakerIds);
      })
      ..on<RoomReconnectingEvent>((_) {
        _refreshRoomSnapshot(
          connectionStatus: RoomConnectionStatus.reconnecting,
        );
      })
      ..on<RoomReconnectedEvent>((_) {
        _refreshRoomSnapshot(
          connectionStatus: RoomConnectionStatus.connected,
        );
      })
      ..on<RoomDisconnectedEvent>((event) {
        if (_isDisconnecting) {
          return;
        }
        _emit(
          _current.copyWith(
            connectionStatus: RoomConnectionStatus.disconnected,
            disconnectReason: event.reason,
            remoteParticipants: const <String, RemoteParticipant>{},
            tracksByIdentity: const <String, ParticipantTrackInfo>{},
            activeSpeakerIds: const <String>{},
          ),
        );
      });
  }

  void _refreshRoomSnapshot({
    RoomConnectionStatus? connectionStatus,
    bool? hasConnectedOnce,
    bool? isMicrophoneEnabled,
    bool? isCameraEnabled,
    int? remoteMuteSequence,
    Set<String>? activeSpeakerIdsOverride,
    bool clearDisconnectReason = false,
    bool clearErrorMessage = false,
  }) {
    final room = _room;
    if (room == null) {
      return;
    }
    final activeIds =
        activeSpeakerIdsOverride ??
        room.activeSpeakers.map((p) => p.identity).toSet();
    final remoteMap = Map<String, RemoteParticipant>.unmodifiable(
      room.remoteParticipants,
    );

    final tracks = <String, ParticipantTrackInfo>{};
    final local = room.localParticipant;
    if (local != null) {
      tracks[local.identity] = _extractTrackInfo(local, activeIds);
    }
    for (final remote in remoteMap.values) {
      tracks[remote.identity] = _extractTrackInfo(remote, activeIds);
    }

    _emit(
      _current.copyWith(
        room: room,
        connectionStatus: connectionStatus ?? _mapConnectionState(room.connectionState),
        localParticipant: local,
        remoteParticipants: remoteMap,
        activeSpeakerIds: activeIds,
        tracksByIdentity: Map<String, ParticipantTrackInfo>.unmodifiable(tracks),
        hasConnectedOnce: hasConnectedOnce,
        isMicrophoneEnabled:
            isMicrophoneEnabled ?? local?.isMicrophoneEnabled() ?? false,
        isCameraEnabled: isCameraEnabled ?? local?.isCameraEnabled() ?? false,
        remoteMuteSequence: remoteMuteSequence,
        clearDisconnectReason: clearDisconnectReason,
        clearErrorMessage: clearErrorMessage,
      ),
    );
  }

  ParticipantTrackInfo _extractTrackInfo(
    Participant participant,
    Set<String> activeIds,
  ) {
    final videoPub = participant.getTrackPublicationBySource(TrackSource.camera);
    final audioPub = participant.getTrackPublicationBySource(
      TrackSource.microphone,
    );
    final rawTrack = videoPub?.track;
    final videoTrack = rawTrack is VideoTrack ? rawTrack : null;
    final isSubscribed = videoPub?.subscribed ?? false;
    final isVideoMuted =
        videoPub == null || videoPub.muted || !isSubscribed || videoTrack == null;
    final isAudioMuted = audioPub?.muted ?? true;

    return ParticipantTrackInfo(
      identity: participant.identity,
      videoTrack: isVideoMuted ? null : videoTrack,
      isVideoMuted: isVideoMuted,
      isAudioMuted: isAudioMuted,
      isScreenShare: participant.isScreenShareEnabled(),
      isSpeaking: activeIds.contains(participant.identity) || participant.isSpeaking,
    );
  }

  RoomConnectionStatus _mapConnectionState(ConnectionState value) {
    return switch (value) {
      ConnectionState.connected => RoomConnectionStatus.connected,
      ConnectionState.connecting => RoomConnectionStatus.connecting,
      ConnectionState.reconnecting => RoomConnectionStatus.reconnecting,
      ConnectionState.disconnected => RoomConnectionStatus.disconnected,
    };
  }

  Future<void> _cleanupRoom() async {
    final listener = _roomListener;
    _roomListener = null;
    if (listener != null) {
      try {
        await listener.dispose();
      } catch (_) {}
    }

    final room = _room;
    _room = null;
    if (room != null) {
      try {
        await room.disconnect();
      } catch (_) {}
      try {
        await room.dispose();
      } catch (_) {}
    }
  }
}
