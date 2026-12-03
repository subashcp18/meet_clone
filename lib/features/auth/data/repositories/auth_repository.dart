import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../core/network/api_exception.dart';
import '../../../../core/network/api_result.dart';
import '../../../../core/network/base_repository.dart';
import '../../../../core/network/supabase_provider.dart';
import '../../../../core/services/google_auth_service.dart';
import '../../../../core/theme/theme_provider.dart';
import '../models/profile.dart';

part 'auth_repository.g.dart';

abstract interface class AuthRepository {
  Profile? get currentUser;

  Stream<Profile?> get authStateChanges;

  Future<Result<Profile?>> signInWithGoogle();

  Future<Result<void>> signOut();

  Future<Result<Profile?>> getCurrentUser();
}

class MockAuthRepository implements AuthRepository {
  MockAuthRepository(this._prefs) {
    final storedEmail = _prefs.getString(_mockUserEmailKey);
    if (storedEmail != null && storedEmail.isNotEmpty) {
      _current = _buildMockProfile(
        email: storedEmail,
        displayName: _prefs.getString(_mockUserNameKey),
      );
    }
  }

  static const String _mockUserEmailKey = 'mock_user_email';
  static const String _mockUserNameKey = 'mock_user_name';
  static const String _defaultMockEmail = 'alex.morgan@gmail.com';
  static const String _defaultMockName = 'Alex Morgan';

  final SharedPreferences _prefs;
  final StreamController<Profile?> _controller =
      StreamController<Profile?>.broadcast();
  Profile? _current;

  @override
  Profile? get currentUser => _current;

  @override
  Stream<Profile?> get authStateChanges => _controller.stream;

  @override
  Future<Result<Profile?>> signInWithGoogle() async {
    await Future<void>.delayed(const Duration(milliseconds: 200));
    const profile = Profile(
      id: 'u-mock',
      displayName: _defaultMockName,
      email: _defaultMockEmail,
    );
    await _prefs.setString(_mockUserEmailKey, _defaultMockEmail);
    await _prefs.setString(_mockUserNameKey, _defaultMockName);
    _current = profile;
    _controller.add(profile);
    return const Success(profile);
  }

  @override
  Future<Result<void>> signOut() async {
    await Future<void>.delayed(const Duration(milliseconds: 120));
    await _prefs.remove(_mockUserEmailKey);
    await _prefs.remove(_mockUserNameKey);
    _current = null;
    _controller.add(null);
    return const Success(null);
  }

  @override
  Future<Result<Profile?>> getCurrentUser() async {
    return Success(_current);
  }

  void dispose() {
    _controller.close();
  }

  Profile _buildMockProfile({required String email, String? displayName}) {
    final resolvedName = (displayName != null && displayName.isNotEmpty)
        ? displayName
        : _defaultMockName;
    return Profile(
      id: 'u-mock',
      displayName: resolvedName,
      email: email,
    );
  }
}

class SupabaseAuthRepository extends BaseRepository implements AuthRepository {
  SupabaseAuthRepository(this._client, this._googleAuthService);

  final SupabaseClient _client;
  final GoogleAuthService _googleAuthService;
  final Map<String, Future<Profile>> _inFlightLoads = {};

  @override
  Profile? get currentUser {
    final user = _client.auth.currentUser;
    if (user == null) {
      return null;
    }
    return _fallbackProfile(user);
  }

  @override
  Stream<Profile?> get authStateChanges {
    return _client.auth.onAuthStateChange.asyncMap((event) async {
      final user = event.session?.user;
      if (user == null) {
        return null;
      }
      return _loadProfile(user);
    });
  }

  @override
  Future<Result<Profile?>> signInWithGoogle() {
    return guard(() async {
      final response = await _googleAuthService.signInWithSupabase(_client);
      if (response == null) {
        return null;
      }
      final user = response.user ?? _client.auth.currentUser;
      if (user == null) {
        throw const UnauthorizedException();
      }
      return _loadProfile(user);
    });
  }

  @override
  Future<Result<void>> signOut() {
    return guard(() async {
      await _client.auth.signOut();
      await _googleAuthService.signOut();
    });
  }

  @override
  Future<Result<Profile?>> getCurrentUser() {
    return guard(() async {
      final user = _client.auth.currentUser;
      if (user == null) {
        return null;
      }
      return _loadProfile(user);
    });
  }

  Future<Profile> _loadProfile(User user) {
    final existing = _inFlightLoads[user.id];
    if (existing != null) {
      return existing;
    }
    final future = _fetchAndSyncProfile(user).whenComplete(() {
      _inFlightLoads.remove(user.id);
    });
    _inFlightLoads[user.id] = future;
    return future;
  }

  Future<Profile> _fetchAndSyncProfile(User user) async {
    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        final row = await _client
            .from('profiles')
            .select()
            .eq('id', user.id)
            .maybeSingle();
        if (row != null) {
          var profile = Profile.fromJson(row).copyWith(email: user.email);
          profile = await _syncMetadataIfMissing(user, profile);
          return profile;
        }
      } on PostgrestException catch (error) {
        BaseRepository.logPostgrestException(error);
      } catch (_) {}
      if (attempt == 0) {
        await Future<void>.delayed(const Duration(milliseconds: 300));
      }
    }
    return _fallbackProfile(user);
  }

  Future<Profile> _syncMetadataIfMissing(User user, Profile profile) async {
    final needsName = profile.displayName.trim().isEmpty;
    final needsAvatar =
        profile.avatarUrl == null || profile.avatarUrl!.trim().isEmpty;
    if (!needsName && !needsAvatar) {
      return profile;
    }

    final metadataName = _metadataDisplayName(user);
    final metadataAvatar = _metadataAvatarUrl(user);
    final updates = <String, dynamic>{};
    if (needsName && metadataName != null) {
      updates['display_name'] = metadataName;
    }
    if (needsAvatar && metadataAvatar != null) {
      updates['avatar_url'] = metadataAvatar;
    }
    if (updates.isEmpty) {
      return profile;
    }

    try {
      final updated = await _client
          .from('profiles')
          .update(updates)
          .eq('id', user.id)
          .select()
          .maybeSingle();
      if (updated != null) {
        return Profile.fromJson(updated).copyWith(email: user.email);
      }
    } on PostgrestException catch (error) {
      BaseRepository.logPostgrestException(error);
    } catch (error) {
      if (kDebugMode) {
        debugPrint('Profile metadata sync failed: $error');
      }
    }

    return profile.copyWith(
      displayName: (updates['display_name'] as String?) ?? profile.displayName,
      avatarUrl: (updates['avatar_url'] as String?) ?? profile.avatarUrl,
    );
  }

  Profile _fallbackProfile(User user) {
    return Profile(
      id: user.id,
      displayName: _metadataDisplayName(user) ?? 'User',
      avatarUrl: _metadataAvatarUrl(user),
      email: user.email,
    );
  }

  String? _metadataDisplayName(User user) {
    final metadata = user.userMetadata;
    for (final key in const ['full_name', 'name', 'display_name']) {
      final raw = metadata?[key];
      if (raw is String && raw.trim().isNotEmpty) {
        return raw.trim();
      }
    }
    final emailPrefix = user.email?.split('@').first.trim();
    if (emailPrefix != null && emailPrefix.isNotEmpty) {
      return emailPrefix;
    }
    return null;
  }

  String? _metadataAvatarUrl(User user) {
    final metadata = user.userMetadata;
    for (final key in const ['avatar_url', 'picture']) {
      final raw = metadata?[key];
      if (raw is String && raw.trim().isNotEmpty) {
        return raw.trim();
      }
    }
    return null;
  }
}

@Riverpod(keepAlive: true)
AuthRepository authRepository(Ref ref) {
  final useMock = ref.watch(useMockApiProvider);
  if (useMock) {
    final repo = MockAuthRepository(ref.watch(sharedPreferencesProvider));
    ref.onDispose(repo.dispose);
    return repo;
  }
  return SupabaseAuthRepository(
    ref.watch(supabaseClientProvider),
    ref.watch(googleAuthServiceProvider),
  );
}
