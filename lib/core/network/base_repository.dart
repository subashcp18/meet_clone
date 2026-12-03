import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'api_exception.dart';
import 'api_result.dart';

abstract class BaseRepository {
  const BaseRepository();

  static void logPostgrestException(PostgrestException error) {
    if (kDebugMode) {
      debugPrint(
        'PostgrestException code=${error.code} message=${error.message} '
        'details=${error.details} hint=${error.hint}',
      );
    }
  }

  static void logGoogleSignInConfigurationError(Object error) {
    if (kDebugMode) {
      debugPrint(
        'Google sign-in configuration error: $error\n'
        'Hint: Verify the Android SHA-1 fingerprint, package name, '
        'GOOGLE_WEB_CLIENT_ID, and Supabase Google provider settings.',
      );
    }
  }

  Future<Result<T>> guard<T>(Future<T> Function() call) async {
    try {
      final data = await call();
      return Success(data);
    } on GoogleSignInException catch (error) {
      if (ApiException.isGoogleConfigurationError(error)) {
        logGoogleSignInConfigurationError(error);
      }
      return Failure(ApiException.fromGoogleSignInException(error));
    } on PlatformException catch (error) {
      if (ApiException.isGoogleConfigurationError(error)) {
        logGoogleSignInConfigurationError(error);
      }
      return Failure(ApiException.fromPlatformException(error));
    } on AuthException catch (error) {
      if (ApiException.isGoogleConfigurationError(error) ||
          error.message.toLowerCase().contains('audience')) {
        logGoogleSignInConfigurationError(error);
      }
      return Failure(ApiException.fromAuthException(error));
    } on PostgrestException catch (error) {
      logPostgrestException(error);
      return Failure(ApiException.fromPostgrestException(error));
    } on DioException catch (error) {
      final mapped = error.error;
      if (mapped is ApiException) {
        return Failure(mapped);
      }
      return Failure(ApiException.fromDioException(error));
    } on ApiException catch (error) {
      return Failure(error);
    } catch (error) {
      if (ApiException.isGoogleConfigurationError(error)) {
        logGoogleSignInConfigurationError(error);
        return const Failure(
          ServerException(message: ApiException.googleConfigErrorMessage),
        );
      }
      final text = error.toString().toLowerCase();
      if (text.contains('socketexception') ||
          text.contains('failed host lookup')) {
        return const Failure(NetworkException());
      }
      return Failure(UnknownException(message: error.toString()));
    }
  }
}
