import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

sealed class ApiException implements Exception {
  const ApiException({
    required this.message,
    this.statusCode,
  });

  final String message;
  final int? statusCode;

  static const String googleConfigErrorMessage =
      'Google sign-in is not configured correctly.';

  static String friendlyMessage(Object error) {
    if (error is ApiException) {
      return error.message;
    }
    if (error is GoogleSignInException) {
      return ApiException.fromGoogleSignInException(error).message;
    }
    if (error is PlatformException) {
      return ApiException.fromPlatformException(error).message;
    }
    if (error is AuthException) {
      return ApiException.fromAuthException(error).message;
    }
    if (error is PostgrestException) {
      return ApiException.fromPostgrestException(error).message;
    }
    if (error is DioException) {
      final mapped = error.error;
      if (mapped is ApiException) {
        return mapped.message;
      }
      return ApiException.fromDioException(error).message;
    }
    return UnknownException.defaultMessage;
  }

  static bool isGoogleConfigurationError(Object error) {
    if (error is GoogleSignInException) {
      if (error.code == GoogleSignInExceptionCode.clientConfigurationError ||
          error.code == GoogleSignInExceptionCode.providerConfigurationError) {
        return true;
      }
      return _matchesGoogleConfigText(
        '${error.description ?? ''} ${error.details ?? ''}',
      );
    }
    if (error is PlatformException) {
      return _matchesGoogleConfigText(
        '${error.code} ${error.message ?? ''} ${error.details ?? ''}',
      );
    }
    return _matchesGoogleConfigText(error.toString());
  }

  static bool _matchesGoogleConfigText(String raw) {
    final normalized = raw.toLowerCase();
    return normalized.contains('developer_error') ||
        normalized.contains('developer error') ||
        normalized.contains('code: 10') ||
        normalized.contains('code=10') ||
        normalized.contains('status=10') ||
        normalized.contains('status code: 10') ||
        normalized.contains('[10]') ||
        normalized.contains('10:') ||
        normalized.contains('28444') ||
        normalized.contains('sha-1') ||
        normalized.contains('sha1') ||
        normalized.contains('serverclientid') ||
        normalized.contains('reauth failed') ||
        normalized.contains('cannot find a matching credential') ||
        normalized.contains('misconfigured');
  }

  static bool _matchesNetworkText(String raw) {
    final normalized = raw.toLowerCase();
    return normalized.contains('network') ||
        normalized.contains('offline') ||
        normalized.contains('internet') ||
        normalized.contains('timeout') ||
        normalized.contains('timed out') ||
        normalized.contains('socketexception') ||
        normalized.contains('failed host lookup') ||
        normalized.contains('unable to resolve host') ||
        normalized.contains('connection') ||
        normalized.contains('unreachable') ||
        normalized.contains('status=7') ||
        normalized.contains('network_error');
  }

  factory ApiException.fromGoogleSignInException(GoogleSignInException error) {
    final raw = '${error.description ?? ''} ${error.details ?? ''}';
    if (_matchesNetworkText(raw)) {
      return const NetworkException();
    }
    if (isGoogleConfigurationError(error)) {
      return const ServerException(message: googleConfigErrorMessage);
    }
    if (error.code == GoogleSignInExceptionCode.uiUnavailable) {
      return const ServerException(
        message: 'Google sign-in is temporarily unavailable.',
      );
    }
    if (error.code == GoogleSignInExceptionCode.interrupted) {
      return const UnknownException(
        message: 'Google sign-in was interrupted. Please try again.',
      );
    }
    return const ServerException(
      message: 'Unable to sign in with Google. Please try again.',
    );
  }

  factory ApiException.fromPlatformException(PlatformException error) {
    final raw = '${error.code} ${error.message ?? ''} ${error.details ?? ''}';
    if (_matchesNetworkText(raw)) {
      return const NetworkException();
    }
    if (isGoogleConfigurationError(error)) {
      return const ServerException(message: googleConfigErrorMessage);
    }
    return const ServerException();
  }

  factory ApiException.fromAuthException(AuthException error) {
    if (error is AuthRetryableFetchException) {
      return const NetworkException();
    }
    final normalized = error.message.toLowerCase();
    final code = error.code?.toLowerCase() ?? '';
    if (error.statusCode == '429' ||
        code.contains('rate_limit') ||
        normalized.contains('rate limit') ||
        normalized.contains('too many requests') ||
        normalized.contains('for security purposes')) {
      return const ServerException(
        message: 'Too many attempts. Please wait a moment and try again.',
        statusCode: 429,
      );
    }
    if (_matchesNetworkText(normalized)) {
      return const NetworkException();
    }
    if (normalized.contains('id_token') ||
        normalized.contains('nonce') ||
        normalized.contains('unacceptable audience')) {
      return const ServerException(message: googleConfigErrorMessage);
    }
    return ServerException(
      message: error.message.isNotEmpty
          ? error.message
          : ServerException.defaultMessage,
      statusCode: int.tryParse(error.statusCode ?? ''),
    );
  }

  factory ApiException.fromPostgrestException(PostgrestException error) {
    final normalized = error.message.toLowerCase();
    final code = error.code?.toUpperCase() ?? '';
    if (code == '42501' || normalized.contains('permission denied')) {
      return const UnauthorizedException(
        message: 'Permission denied.',
        statusCode: 403,
      );
    }
    if (code == '42P17') {
      return const ServerException(
        message: 'Policy configuration error.',
        statusCode: 500,
      );
    }
    if (code == 'PGRST116') {
      return const ServerException(
        message: 'Not found.',
        statusCode: 404,
      );
    }
    if (normalized.contains('meeting_not_found') ||
        normalized.contains('meeting not found')) {
      return const ServerException(
        message: 'Meeting not found. Check the code and try again.',
        statusCode: 404,
      );
    }
    if (normalized.contains('meeting_ended') ||
        normalized.contains('meeting ended')) {
      return const ValidationException(
        message: 'This meeting has ended.',
      );
    }
    if (normalized.contains('meeting_full') ||
        normalized.contains('meeting full')) {
      return const ValidationException(
        message: 'This meeting is full (maximum 5 participants).',
      );
    }
    if (normalized.contains('not_host') || normalized.contains('not host')) {
      return const UnauthorizedException(
        message: 'Only the host can do that.',
        statusCode: 403,
      );
    }
    if (normalized.contains('not signed in')) {
      return const UnauthorizedException();
    }
    if (_matchesNetworkText(normalized)) {
      return const NetworkException();
    }
    return const ServerException();
  }

  factory ApiException.fromDioException(DioException error) {
    switch (error.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.transformTimeout:
        return const TimeoutException();
      case DioExceptionType.connectionError:
        return const NetworkException();
      case DioExceptionType.badCertificate:
        return const NetworkException(
          message: 'Unable to establish a secure connection.',
        );
      case DioExceptionType.cancel:
        return const UnknownException(message: 'The request was cancelled.');
      case DioExceptionType.badResponse:
        return _fromStatusCode(error.response);
      case DioExceptionType.unknown:
        return UnknownException(
          message: error.message ?? UnknownException.defaultMessage,
        );
    }
  }

  static ApiException _fromStatusCode(Response<dynamic>? response) {
    final statusCode = response?.statusCode;
    final data = response?.data;
    final serverCode = _extractCode(data);
    final serverMessage = _extractMessage(data);

    if (serverCode == 'MEETING_NOT_FOUND') {
      return ServerException(
        message: 'Meeting not found. Check the code and try again.',
        statusCode: statusCode ?? 404,
      );
    }
    if (serverCode == 'MEETING_ENDED') {
      return ValidationException(
        message: 'This meeting has ended.',
        statusCode: statusCode ?? 410,
      );
    }
    if (serverCode == 'NOT_ADMITTED') {
      return UnauthorizedException(
        message: serverMessage ?? 'You are not admitted to this meeting.',
        statusCode: statusCode ?? 403,
      );
    }
    if (serverCode == 'NOT_HOST') {
      return UnauthorizedException(
        message: 'Only the host can do that.',
        statusCode: statusCode ?? 403,
      );
    }
    if (serverCode == 'UNAUTHORIZED') {
      return UnauthorizedException(
        message: serverMessage ?? UnauthorizedException.defaultMessage,
        statusCode: statusCode ?? 401,
      );
    }

    if (statusCode == 401) {
      return UnauthorizedException(
        message: serverMessage ?? UnauthorizedException.defaultMessage,
        statusCode: statusCode,
      );
    }
    if (statusCode == 403) {
      return UnauthorizedException(
        message: serverMessage ?? 'You do not have permission to do that.',
        statusCode: statusCode,
      );
    }
    if (statusCode == 404) {
      return ServerException(
        message:
            serverMessage ?? 'The requested meeting or resource was not found.',
        statusCode: statusCode,
      );
    }
    if (statusCode == 408) {
      return TimeoutException(
        message: serverMessage ?? TimeoutException.defaultMessage,
        statusCode: statusCode,
      );
    }
    if (statusCode == 410) {
      return ValidationException(
        message: serverMessage ?? 'This meeting has ended.',
        statusCode: statusCode,
      );
    }
    if (statusCode == 400 || statusCode == 422) {
      return ValidationException(
        message: serverMessage ?? ValidationException.defaultMessage,
        statusCode: statusCode,
        fieldErrors: _extractFieldErrors(data),
      );
    }
    if (statusCode == 429) {
      return ServerException(
        message:
            serverMessage ?? 'Too many requests. Please wait and try again.',
        statusCode: statusCode,
      );
    }
    return ServerException(
      message: serverMessage ?? ServerException.defaultMessage,
      statusCode: statusCode,
    );
  }

  static String? _extractCode(dynamic data) {
    if (data is Map<String, dynamic>) {
      final code = data['code'];
      if (code is String && code.trim().isNotEmpty) {
        return code.trim().toUpperCase();
      }
    }
    return null;
  }

  static String? _extractMessage(dynamic data) {
    if (data is Map<String, dynamic>) {
      final message = data['message'] ?? data['error'];
      if (message is String && message.trim().isNotEmpty) {
        return message.trim();
      }
    }
    return null;
  }

  static Map<String, List<String>>? _extractFieldErrors(dynamic data) {
    if (data is! Map<String, dynamic>) {
      return null;
    }
    final rawErrors = data['errors'];
    if (rawErrors is! Map<String, dynamic>) {
      return null;
    }
    final result = <String, List<String>>{};
    for (final entry in rawErrors.entries) {
      if (entry.value is List) {
        result[entry.key] = (entry.value as List).map((e) => '$e').toList();
      } else if (entry.value != null) {
        result[entry.key] = ['${entry.value}'];
      }
    }
    return result.isEmpty ? null : result;
  }

  @override
  String toString() => '$runtimeType(statusCode: $statusCode, message: $message)';
}

final class NetworkException extends ApiException {
  const NetworkException({
    super.message = defaultMessage,
    super.statusCode,
  });

  static const String defaultMessage =
      'No internet connection. Check your network and try again.';
}

final class TimeoutException extends ApiException {
  const TimeoutException({
    super.message = defaultMessage,
    super.statusCode,
  });

  static const String defaultMessage =
      'The request timed out. Please try again.';
}

final class UnauthorizedException extends ApiException {
  const UnauthorizedException({
    super.message = defaultMessage,
    super.statusCode = 401,
  });

  static const String defaultMessage =
      'Your session has expired. Please sign in again.';
}

final class ServerException extends ApiException {
  const ServerException({
    super.message = defaultMessage,
    super.statusCode,
  });

  static const String defaultMessage =
      'Something went wrong on our end. Please try again later.';
}

final class ValidationException extends ApiException {
  const ValidationException({
    super.message = defaultMessage,
    super.statusCode = 422,
    this.fieldErrors,
  });

  static const String defaultMessage =
      'Please check your input and try again.';

  final Map<String, List<String>>? fieldErrors;
}

final class UnknownException extends ApiException {
  const UnknownException({
    super.message = defaultMessage,
    super.statusCode,
  });

  static const String defaultMessage =
      'An unexpected error occurred. Please try again.';
}
