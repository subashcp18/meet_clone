import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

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
  // region: STATE & BUILD
  StreamSubscription<Profile?>? _authSubscription;

  @override
  Future<Profile?> build() async {
    final repository = ref.watch(authRepositoryProvider);

    await _authSubscription?.cancel();
    _authSubscription = repository.authStateChanges.listen(
      (profile) {
        state = AsyncData(profile);
      },
      onError: (Object error, StackTrace stackTrace) {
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
  // endregion

  // region: ACTIONS
  Future<void> signOut() async {
    state = const AsyncLoading();
    await ref.read(authRepositoryProvider).signOut();
    state = const AsyncData(null);
  }

  void retrySessionRestore() {
    ref.invalidateSelf();
  }
  // endregion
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
