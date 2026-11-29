import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../core/config/app_env.dart';
import '../../../../core/network/api_exception.dart';
import '../../../../core/network/api_result.dart';
import '../../../../core/network/base_repository.dart';
import '../../../../core/network/dio_client.dart';
import '../../../../core/network/supabase_provider.dart';

part 'livekit_token_repository.g.dart';

@immutable
class LiveKitTokenResponse {
  const LiveKitTokenResponse({
    required this.token,
    required this.url,
    required this.room,
  });

  factory LiveKitTokenResponse.fromJson(Map<String, dynamic> json) {
    final token = json['token'];
    final url = json['url'];
    final room = json['room'];
    if (token is! String ||
        token.isEmpty ||
        url is! String ||
        url.isEmpty ||
        room is! String ||
        room.isEmpty) {
      throw const ServerException();
    }
    return LiveKitTokenResponse(token: token, url: url, room: room);
  }

  final String token;
  final String url;
  final String room;
}

abstract interface class LiveKitTokenRepository {
  Future<Result<LiveKitTokenResponse>> fetchToken(String code);
}

class MockLiveKitTokenRepository implements LiveKitTokenRepository {
  const MockLiveKitTokenRepository();

  @override
  Future<Result<LiveKitTokenResponse>> fetchToken(String code) async {
    await Future<void>.delayed(const Duration(milliseconds: 80));
    final normalized = code.trim().toLowerCase();
    return Success(
      LiveKitTokenResponse(
        token: 'mock-livekit-token-$normalized',
        url: 'wss://mock.livekit.local',
        room: normalized,
      ),
    );
  }
}

class SupabaseLiveKitTokenRepository extends BaseRepository
    implements LiveKitTokenRepository {
  const SupabaseLiveKitTokenRepository(this._dio, this._client);

  final Dio _dio;
  final SupabaseClient _client;

  @override
  Future<Result<LiveKitTokenResponse>> fetchToken(String code) {
    return guard(() async {
      final session = _client.auth.currentSession;
      if (session == null || session.accessToken.isEmpty) {
        throw const UnauthorizedException();
      }
      final response = await _dio.post<Map<String, dynamic>>(
        '/livekit-token',
        data: {'code': code.trim().toLowerCase()},
        options: Options(
          headers: {
            'Authorization': 'Bearer ${session.accessToken}',
            if (AppEnv.supabaseAnonKey.isNotEmpty)
              'apikey': AppEnv.supabaseAnonKey,
          },
        ),
      );
      final data = response.data;
      if (data == null) {
        throw const ServerException();
      }
      return LiveKitTokenResponse.fromJson(data);
    });
  }
}

@Riverpod(keepAlive: true)
LiveKitTokenRepository liveKitTokenRepository(Ref ref) {
  final useMock = ref.watch(useMockApiProvider);
  if (useMock) {
    return const MockLiveKitTokenRepository();
  }
  return SupabaseLiveKitTokenRepository(
    ref.watch(dioClientProvider),
    ref.watch(supabaseClientProvider),
  );
}
