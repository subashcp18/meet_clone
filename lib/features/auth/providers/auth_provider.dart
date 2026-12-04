import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/network/api_result.dart';
import '../data/models/profile.dart';
import '../data/repositories/auth_repository.dart';

part 'auth_provider.g.dart';

@immutable
class LoginState {
  const LoginState({
    this.isLoading = false,
    this.errorMessage,
  });

  final bool isLoading;
  final String? errorMessage;
}

@Riverpod(keepAlive: true)
class AuthController extends _$AuthController {
  StreamSubscription<Profile?>? _authSubscription;
  bool _holdSignedOutRedirect = false;

  @override
  Future<Profile?> build() async {
    final repository = ref.watch(authRepositoryProvider);

    await _authSubscription?.cancel();
    _authSubscription = repository.authStateChanges.listen(
      (profile) {
        if (_holdSignedOutRedirect && profile == null) {
          return;
        }
        state = AsyncData(profile);
      },
      onError: (Object error, StackTrace stackTrace) {
        if (_holdSignedOutRedirect) {
          return;
        }
        state = AsyncError(error, stackTrace);
      },
    );
    ref.onDispose(() {
      _authSubscription?.cancel();
      _authSubscription = null;
    });

    final result = await repository.getCurrentUser();
    return result.when(
      success: (user) => user,
      failure: (exception) => throw exception,
    );
  }

  Future<Result<void>> signOut({VoidCallback? beforeRedirect}) async {
    _holdSignedOutRedirect = true;
    try {
      final result = await ref.read(authRepositoryProvider).signOut();
      return result.when(
        success: (_) {
          beforeRedirect?.call();
          _holdSignedOutRedirect = false;
          state = const AsyncData(null);
          return const Success(null);
        },
        failure: (exception) {
          _holdSignedOutRedirect = false;
          return Failure(exception);
        },
      );
    } catch (error) {
      _holdSignedOutRedirect = false;
      rethrow;
    }
  }

  void retrySessionRestore() {
    ref.invalidateSelf();
  }
}

@riverpod
class LoginController extends _$LoginController {
  @override
  LoginState build() => const LoginState();

  void clearError() {
    if (state.errorMessage != null) {
      state = LoginState(isLoading: state.isLoading);
    }
  }

  Future<String?> signInWithGoogle() async {
    if (state.isLoading) {
      return null;
    }
    state = const LoginState(isLoading: true);
    final result = await ref.read(authRepositoryProvider).signInWithGoogle();
    return result.when(
      success: (_) {
        state = const LoginState();
        return null;
      },
      failure: (exception) {
        state = LoginState(errorMessage: exception.message);
        return exception.message;
      },
    );
  }
}
