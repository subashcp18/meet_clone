import 'package:intl/intl.dart';

import '../../features/meeting/data/models/open_meeting.dart';

abstract final class Formatters {
  static String _formatWithPattern(
    DateTime localDateTime,
    String? locale,
    DateFormat Function(String? safeLocale) builder,
  ) {
    try {
      return builder(locale).format(localDateTime);
    } catch (_) {
      try {
        return builder(null).format(localDateTime);
      } catch (_) {
        final hour24 = localDateTime.hour.toString().padLeft(2, '0');
        final minute = localDateTime.minute.toString().padLeft(2, '0');
        return '$hour24:$minute';
      }
    }
  }

  static String formatTime(
    DateTime dateTime, {
    bool use24Hour = false,
    String? locale,
  }) {
    final local = dateTime.toLocal();
    return _formatWithPattern(
      local,
      locale,
      (safeLocale) =>
          use24Hour ? DateFormat.Hm(safeLocale) : DateFormat.jm(safeLocale),
    );
  }

  static String formatFullDate(DateTime dateTime, {String? locale}) {
    final local = dateTime.toLocal();
    return _formatWithPattern(
      local,
      locale,
      (safeLocale) => DateFormat.yMMMEd(safeLocale),
    );
  }

  static String formatDateLabel(
    DateTime dateTime, {
    DateTime? now,
    String? locale,
  }) {
    final local = dateTime.toLocal();
    final reference = (now ?? DateTime.now()).toLocal();
    final today = DateTime(reference.year, reference.month, reference.day);
    final target = DateTime(local.year, local.month, local.day);
    final diffDays = target.difference(today).inDays;

    if (diffDays == 0) {
      return 'Today';
    }
    if (diffDays == 1) {
      return 'Tomorrow';
    }
    return _formatWithPattern(
      local,
      locale,
      (safeLocale) => DateFormat.MMMd(safeLocale),
    );
  }

  static String formatMeetingWindow(
    DateTime start,
    int durationMinutes, {
    bool use24Hour = false,
    String? locale,
    DateTime? now,
  }) {
    final localStart = start.toLocal();
    final localEnd = localStart.add(Duration(minutes: durationMinutes));
    final dateLabel = formatDateLabel(localStart, now: now, locale: locale);
    final startText = formatTime(localStart, use24Hour: use24Hour, locale: locale);
    final endText = formatTime(localEnd, use24Hour: use24Hour, locale: locale);
    return '$dateLabel, $startText - $endText';
  }

  static String formatOpenMeetingTime(
    OpenMeeting meeting, {
    required bool use24Hour,
    String? locale,
    DateTime? now,
  }) {
    final localStart = meeting.startTime.toLocal();
    final reference = (now ?? DateTime.now()).toLocal();
    final timeText = formatTime(localStart, use24Hour: use24Hour, locale: locale);
    final isToday = localStart.year == reference.year &&
        localStart.month == reference.month &&
        localStart.day == reference.day;

    if (meeting.isLive || meeting.isInstant) {
      if (isToday) {
        return 'Started $timeText';
      }
      final dateLabel = formatDateLabel(
        localStart,
        now: reference,
        locale: locale,
      );
      return 'Started $dateLabel, $timeText';
    }

    final dateLabel = formatDateLabel(
      localStart,
      now: reference,
      locale: locale,
    );
    return '$dateLabel, $timeText';
  }

  static String formatDuration(Duration duration) {
    final hours = duration.inHours;
    final minutes = (duration.inMinutes % 60).toString().padLeft(2, '0');
    final seconds = (duration.inSeconds % 60).toString().padLeft(2, '0');
    if (hours > 0) {
      return '$hours:$minutes:$seconds';
    }
    return '$minutes:$seconds';
  }

  static String initialsFromName(String nameOrEmail) {
    final cleaned = nameOrEmail.trim();
    if (cleaned.isEmpty) {
      return '?';
    }
    final localPart = cleaned.contains('@')
        ? cleaned.split('@').first
        : cleaned;
    final parts = localPart
        .split(RegExp(r'[\s._-]+'))
        .where((part) => part.isNotEmpty)
        .toList();
    if (parts.isEmpty) {
      return cleaned[0].toUpperCase();
    }
    if (parts.length == 1) {
      final first = parts.first;
      return first.length >= 2
          ? first.substring(0, 2).toUpperCase()
          : first[0].toUpperCase();
    }
    return '${parts.first[0]}${parts[1][0]}'.toUpperCase();
  }
}
