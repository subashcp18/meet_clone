import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../features/settings/providers/settings_provider.dart';
import '../constants/asset_paths.dart';

part 'sound_service.g.dart';

enum CallSoundEffect {
  participantChange,
  joinRequest,
}

abstract interface class SoundEffectBackend {
  Future<void> prepare(
    CallSoundEffect effect, {
    required String assetPath,
    required double volume,
    required AudioContext context,
  });

  Future<void> updateContext(AudioContext context);

  Future<void> play(CallSoundEffect effect);

  Future<void> dispose();
}

class _AudioPlayersBackend implements SoundEffectBackend {
  final Map<CallSoundEffect, AudioPlayer> _players = {};

  @override
  Future<void> prepare(
    CallSoundEffect effect, {
    required String assetPath,
    required double volume,
    required AudioContext context,
  }) async {
    final existing = _players.remove(effect);
    if (existing != null) {
      await existing.dispose();
    }

    final player = AudioPlayer();
    _players[effect] = player;
    await player.setAudioContext(context);
    await player.setPlayerMode(PlayerMode.lowLatency);
    await player.setReleaseMode(ReleaseMode.stop);
    await player.setVolume(volume);
    await player.setSource(AssetSource(assetPath));
  }

  @override
  Future<void> updateContext(AudioContext context) async {
    for (final player in _players.values) {
      await player.setAudioContext(context);
    }
  }

  @override
  Future<void> play(CallSoundEffect effect) async {
    final player = _players[effect];
    if (player == null) {
      return;
    }
    await player.stop();
    await player.resume();
  }

  @override
  Future<void> dispose() async {
    final players = _players.values.toList();
    _players.clear();
    for (final player in players) {
      try {
        await player.stop();
      } catch (_) {}
      try {
        await player.dispose();
      } catch (_) {}
    }
  }
}

class SoundService {
  SoundService({
    required bool Function() isEnabled,
    SoundEffectBackend? backend,
    DateTime Function()? clock,
  }) : _isEnabled = isEnabled,
       _backend = backend ?? _AudioPlayersBackend(),
       _clock = clock ?? DateTime.now;

  static const double participantChangeVolume = 0.7;
  static const double joinRequestVolume = 0.8;
  static const Duration rateLimit = Duration(milliseconds: 400);

  final bool Function() _isEnabled;
  final SoundEffectBackend _backend;
  final DateTime Function() _clock;
  final Map<CallSoundEffect, DateTime> _lastPlayedAt = {};

  bool _isActive = false;
  bool _isSpeakerOn = true;

  bool get isActive => _isActive;

  static AudioContext buildCallAudioContext({required bool isSpeakerOn}) {
    return AudioContext(
      android: AudioContextAndroid(
        isSpeakerphoneOn: isSpeakerOn,
        stayAwake: false,
        contentType: AndroidContentType.sonification,
        usageType: AndroidUsageType.voiceCommunicationSignalling,
        audioFocus: AndroidAudioFocus.none,
        audioMode: AndroidAudioMode.inCommunication,
      ),
      iOS: AudioContextIOS(
        category: AVAudioSessionCategory.playAndRecord,
        options: {
          AVAudioSessionOptions.mixWithOthers,
          AVAudioSessionOptions.allowBluetooth,
          AVAudioSessionOptions.allowBluetoothA2DP,
          if (isSpeakerOn) AVAudioSessionOptions.defaultToSpeaker,
        },
      ),
    );
  }

  Future<void> preload({required bool isSpeakerOn}) async {
    _isActive = true;
    _isSpeakerOn = isSpeakerOn;
    _lastPlayedAt.clear();

    final audioContext = buildCallAudioContext(isSpeakerOn: isSpeakerOn);
    try {
      await _backend.prepare(
        CallSoundEffect.participantChange,
        assetPath: AssetPaths.soundParticipantChange,
        volume: participantChangeVolume,
        context: audioContext,
      );
      if (!_isActive) {
        await _backend.dispose();
        return;
      }
      await _backend.prepare(
        CallSoundEffect.joinRequest,
        assetPath: AssetPaths.soundJoinRequest,
        volume: joinRequestVolume,
        context: audioContext,
      );
      if (!_isActive) {
        await _backend.dispose();
      }
    } catch (error) {
      if (kDebugMode) {
        debugPrint('SoundService preload failed: $error');
      }
    }
  }

  Future<void> updateAudioRoute({required bool isSpeakerOn}) async {
    if (!_isActive || _isSpeakerOn == isSpeakerOn) {
      return;
    }
    _isSpeakerOn = isSpeakerOn;
    try {
      await _backend.updateContext(
        buildCallAudioContext(isSpeakerOn: isSpeakerOn),
      );
    } catch (error) {
      if (kDebugMode) {
        debugPrint('SoundService updateAudioRoute failed: $error');
      }
    }
  }

  Future<void> playParticipantChange() => play(CallSoundEffect.participantChange);

  Future<void> playJoinRequest() => play(CallSoundEffect.joinRequest);

  Future<void> play(CallSoundEffect effect) async {
    if (!_isActive || !_isEnabled()) {
      return;
    }
    final now = _clock();
    final previous = _lastPlayedAt[effect];
    if (previous != null && now.difference(previous) < rateLimit) {
      return;
    }
    _lastPlayedAt[effect] = now;

    try {
      await _backend.play(effect);
    } catch (error) {
      if (kDebugMode) {
        debugPrint('SoundService play($effect) failed: $error');
      }
    }
  }

  Future<void> disposePlayers() async {
    _isActive = false;
    _lastPlayedAt.clear();
    try {
      await _backend.dispose();
    } catch (error) {
      if (kDebugMode) {
        debugPrint('SoundService disposePlayers failed: $error');
      }
    }
  }
}

@Riverpod(keepAlive: true)
SoundService soundService(Ref ref) {
  final service = SoundService(
    isEnabled: () => ref.read(settingsProvider).soundEffectsEnabled,
  );
  ref.onDispose(() {
    unawaited(service.disposePlayers());
  });
  return service;
}
