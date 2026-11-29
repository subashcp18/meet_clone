import 'validators.dart';

abstract final class QrPayload {
  static const String scheme = 'meetclone';
  static const String host = 'join';

  static String encode(String code) {
    final normalized = Validators.extractMeetingCode(code);
    return '$scheme://$host/$normalized';
  }

  static String? parse(String? raw) {
    final trimmed = raw?.trim() ?? '';
    if (trimmed.isEmpty) {
      return null;
    }

    final uri = Uri.tryParse(trimmed);
    if (uri != null && uri.hasScheme) {
      final nonEmptySegments =
          uri.pathSegments.where((s) => s.isNotEmpty).toList();
      if (uri.scheme.toLowerCase() != scheme ||
          uri.host.toLowerCase() != host ||
          nonEmptySegments.length != 1) {
        return null;
      }
    }

    final normalized = Validators.extractMeetingCode(trimmed);
    if (Validators.meetingCode(normalized) != null) {
      return null;
    }
    return normalized;
  }
}
