import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/app_env.dart';
import '../network/api_exception.dart';

part 'google_auth_service.g.dart';

class GoogleAuthService {
  GoogleAuthService({
    GoogleSignIn? googleSignIn,
    String Function()? webClientIdProvider,
  }) : _googleSignIn = googleSignIn ?? GoogleSignIn.instance,
       _webClientIdProvider =
           webClientIdProvider ?? AppEnv.validateGoogleWebClientId;

  final GoogleSignIn _googleSignIn;
  final String Function() _webClientIdProvider;
  Future<void>? _initializeFuture;

  Future<void> initialize() {
    final existing = _initializeFuture;
    if (existing != null) {
      return existing;
    }
    final future = _initializeInternal().catchError((Object error) {
      _initializeFuture = null;
      throw error;
    });
    _initializeFuture = future;
    return future;
  }

  Future<void> _initializeInternal() async {
    final webClientId = _webClientIdProvider();
    await _googleSignIn.initialize(serverClientId: webClientId);
  }

  Future<AuthResponse?> signInWithSupabase(SupabaseClient client) async {
    await initialize();
    if (!_googleSignIn.supportsAuthenticate()) {
      throw const ServerException(
        message: 'Google sign-in is not supported on this platform.',
      );
    }

    final GoogleSignInAccount account;
    try {
      account = await _googleSignIn.authenticate();
    } on GoogleSignInException catch (error) {
      if (error.code == GoogleSignInExceptionCode.canceled) {
        return null;
      }
      rethrow;
    }

    final idToken = account.authentication.idToken;
    if (idToken == null || idToken.isEmpty) {
      throw const ServerException(
        message: 'Failed to retrieve Google ID token.',
      );
    }

    String? accessToken;
    try {
      final authorization = await account.authorizationClient
          .authorizationForScopes(const ['email', 'profile']);
      accessToken = authorization?.accessToken;
    } catch (error) {
      if (kDebugMode) {
        debugPrint('Google authorizationForScopes skipped: $error');
      }
    }

    return client.auth.signInWithIdToken(
      provider: OAuthProvider.google,
      idToken: idToken,
      accessToken: accessToken,
    );
  }

  Future<void> signOut() async {
    try {
      if (_initializeFuture == null && !AppEnv.hasValidGoogleWebClientId) {
        return;
      }
      await initialize();
      await _googleSignIn.signOut();
    } catch (error) {
      if (kDebugMode) {
        debugPrint('Google signOut failed: $error');
      }
    }
  }
}

@Riverpod(keepAlive: true)
GoogleAuthService googleAuthService(Ref ref) {
  return GoogleAuthService();
}
