import 'package:freezed_annotation/freezed_annotation.dart';

import '../../../../core/utils/date_time_utils.dart';

part 'profile.freezed.dart';
part 'profile.g.dart';

@freezed
abstract class Profile with _$Profile {
  const factory Profile({
    required String id,
    required String displayName,
    String? avatarUrl,
    @NullableLocalDateTimeConverter() DateTime? createdAt,
    String? email,
  }) = _Profile;

  factory Profile.fromJson(Map<String, dynamic> json) =>
      _$ProfileFromJson(json);
}
