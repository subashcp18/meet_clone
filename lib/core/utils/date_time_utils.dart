import 'package:json_annotation/json_annotation.dart';

DateTime parseServerTimestamp(Object value) {
  if (value is DateTime) {
    return value.toLocal();
  }
  final raw = value.toString().trim();
  final hasOffset = RegExp(
    r'(Z|[+-]\d{2}:?\d{2})$',
    caseSensitive: false,
  ).hasMatch(raw);
  final parsed = DateTime.parse(hasOffset ? raw : '${raw}Z');
  return parsed.toLocal();
}

DateTime? parseNullableServerTimestamp(Object? value) {
  if (value == null) {
    return null;
  }
  if (value is String && value.trim().isEmpty) {
    return null;
  }
  return parseServerTimestamp(value);
}

String serializeUtcTimestamp(DateTime value) {
  return value.toUtc().toIso8601String();
}

String? serializeNullableUtcTimestamp(DateTime? value) {
  return value?.toUtc().toIso8601String();
}

class LocalDateTimeConverter implements JsonConverter<DateTime, Object> {
  const LocalDateTimeConverter();

  @override
  DateTime fromJson(Object json) => parseServerTimestamp(json);

  @override
  String toJson(DateTime object) => serializeUtcTimestamp(object);
}

class NullableLocalDateTimeConverter implements JsonConverter<DateTime?, Object?> {
  const NullableLocalDateTimeConverter();

  @override
  DateTime? fromJson(Object? json) => parseNullableServerTimestamp(json);

  @override
  String? toJson(DateTime? object) => serializeNullableUtcTimestamp(object);
}

double snapLogicalToPhysicalPixels(double value, double devicePixelRatio) {
  if (!value.isFinite || value <= 0) {
    return 0;
  }
  if (devicePixelRatio <= 0) {
    return value;
  }
  return (value * devicePixelRatio).floorToDouble() / devicePixelRatio;
}
