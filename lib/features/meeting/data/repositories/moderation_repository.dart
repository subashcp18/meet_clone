import 'package:dio/dio.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../core/config/app_env.dart';
import '../../../../core/network/api_exception.dart';
import '../../../../core/network/api_result.dart';
import '../../../../core/network/base_repository.dart';
import '../../../../core/network/dio_client.dart';
import '../../../../core/network/supabase_provider.dart';

part 'moderation_repository.g.dart';

abstract interface class ModerationRepository {
  Future<Result<void>> mute(String meetingId, String userId);
  Future<Result<void>> remove(String meetingId, String userId);
  Future<Result<void>> endRoom(String meetingId);
}

class MockModerationRepository implements ModerationRepository {
  const MockModerationRepository();

  @override
  Future<Result<void>> mute(String meetingId, String userId) async {
    return const Success(null);
  }

  @override
  Future<Result<void>> remove(String meetingId, String userId) async {
    return const Success(null);
  }

  @override
  Future<Result<void>> endRoom(String meetingId) async {
    return const Success(null);
  }
}

class SupabaseModerationRepository extends BaseRepository
    implements ModerationRepository {
  const SupabaseModerationRepository(this._dio, this._client);

  final Dio _dio;
  final SupabaseClient _client;

  @override
  Future<Result<void>> mute(String meetingId, String userId) {
    return _invoke(
      action: 'mute',
      meetingId: meetingId,
      userId: userId,
    );
  }

  @override
  Future<Result<void>> remove(String meetingId, String userId) {
    return _invoke(
      action: 'remove',
      meetingId: meetingId,
      userId: userId,
    );
  }

  @override
  Future<Result<void>> endRoom(String meetingId) {
    return _invoke(
      action: 'end',
      meetingId: meetingId,
    );
  }

  Future<Result<void>> _invoke({
    required String action,
    required String meetingId,
    String? userId,
  }) {
    return guard(() async {
      final session = _client.auth.currentSession;
      if (session == null || session.accessToken.isEmpty) {
        throw const UnauthorizedException();
      }
      await _dio.post<Map<String, dynamic>>(
        '/livekit-moderation',
        data: {
          'action': action,
          'meetingId': meetingId,
          if (userId != null) 'userId': userId,
        },
        options: Options(
          headers: {
            'Authorization': 'Bearer ${session.accessToken}',
            if (AppEnv.supabaseAnonKey.isNotEmpty)
              'apikey': AppEnv.supabaseAnonKey,
          },
        ),
      );
    });
  }
}

@Riverpod(keepAlive: true)
ModerationRepository moderationRepository(Ref ref) {
  final useMock = ref.watch(useMockApiProvider);
  if (useMock) {
    return const MockModerationRepository();
  }
  return SupabaseModerationRepository(
    ref.watch(dioClientProvider),
    ref.watch(supabaseClientProvider),
  );
}
