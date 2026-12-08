class CronUtils {
  static Duration timezoneOffset(String tzName) {
    switch (tzName.trim()) {
      case 'Asia/Tokyo':
      case 'JST':
        return const Duration(hours: 9);
      case 'Asia/Shanghai':
      case 'Asia/Hong_Kong':
      case 'CST':
        return const Duration(hours: 8);
      case 'UTC':
      case 'Etc/UTC':
      case 'GMT':
        return Duration.zero;
      default:
        return DateTime.now().timeZoneOffset;
    }
  }

  static Set<int>? _parseField(String expr, int min, int max, {bool isDow = false}) {
    final result = <int>{};
    for (final rawPart in expr.split(',')) {
      final part = rawPart.trim();
      if (part.isEmpty) return null;

      int step = 1;
      String base = part;
      if (part.contains('/')) {
        final split = part.split('/');
        if (split.length != 2) return null;
        base = split[0].trim();
        final parsedStep = int.tryParse(split[1].trim());
        if (parsedStep == null || parsedStep <= 0) return null;
        step = parsedStep;
      }

      int start = min;
      int end = max;
      if (base != '*') {
        if (base.contains('-')) {
          final bounds = base.split('-');
          if (bounds.length != 2) return null;
          final s = int.tryParse(bounds[0].trim());
          final e = int.tryParse(bounds[1].trim());
          if (s == null || e == null || s > e) return null;
          start = s;
          end = e;
        } else {
          final val = int.tryParse(base);
          if (val == null) return null;
          start = val;
          end = part.contains('/') ? max : val;
        }
      }

      for (int v = start; v <= end; v += step) {
        final normalized = (isDow && v == 7) ? 0 : v;
        if (normalized < min || normalized > max) return null;
        result.add(normalized);
      }
    }
    return result.isEmpty ? null : result;
  }

  static DateTime? nextRunUtc(
    String cronExpr, {
    String timezone = 'Asia/Tokyo',
    DateTime? nowUtc,
  }) {
    final parts = cronExpr.trim().split(RegExp(r'\s+'));
    if (parts.length != 5) return null;

    final mins = _parseField(parts[0], 0, 59);
    final hours = _parseField(parts[1], 0, 23);
    final doms = _parseField(parts[2], 1, 31);
    final months = _parseField(parts[3], 1, 12);
    final dows = _parseField(parts[4], 0, 6, isDow: true);
    if (mins == null || hours == null || doms == null || months == null || dows == null) {
      return null;
    }

    final domWild = parts[2].trim() == '*';
    final dowWild = parts[4].trim() == '*';
    final offset = timezoneOffset(timezone);
    final baseUtc = (nowUtc ?? DateTime.now().toUtc());
    var cursor = baseUtc.add(offset);
    cursor = DateTime.utc(cursor.year, cursor.month, cursor.day, cursor.hour, cursor.minute).add(const Duration(minutes: 1));

    // Search up to 370 days ahead
    for (int i = 0; i < 370 * 24 * 60; i++) {
      if (!months.contains(cursor.month)) {
        cursor = DateTime.utc(cursor.year, cursor.month + 1, 1, 0, 0);
        continue;
      }
      final cronDow = cursor.weekday % 7; // Sunday = 0, Monday = 1 .. Saturday = 6
      final domMatch = doms.contains(cursor.day);
      final dowMatch = dows.contains(cronDow);
      final dayOk = (domWild && dowWild)
          ? true
          : domWild
              ? dowMatch
              : dowWild
                  ? domMatch
                  : (domMatch || dowMatch);
      if (!dayOk) {
        cursor = DateTime.utc(cursor.year, cursor.month, cursor.day, 0, 0).add(const Duration(days: 1));
        continue;
      }
      if (!hours.contains(cursor.hour)) {
        cursor = DateTime.utc(cursor.year, cursor.month, cursor.day, cursor.hour, 0).add(const Duration(hours: 1));
        continue;
      }
      if (!mins.contains(cursor.minute)) {
        cursor = cursor.add(const Duration(minutes: 1));
        continue;
      }
      return cursor.subtract(offset);
    }
    return null;
  }

  static String formatNextRunCountdown(
    String cronExpr, {
    String timezone = 'Asia/Tokyo',
    DateTime? nowUtc,
  }) {
    final now = (nowUtc ?? DateTime.now().toUtc());
    final next = nextRunUtc(cronExpr, timezone: timezone, nowUtc: now);
    if (next == null) return '';

    final offset = timezoneOffset(timezone);
    final nowLocal = now.add(offset);
    final nextLocal = next.add(offset);
    final diff = next.difference(now);

    final hh = nextLocal.hour.toString().padLeft(2, '0');
    final mm = nextLocal.minute.toString().padLeft(2, '0');
    final todayDate = DateTime.utc(nowLocal.year, nowLocal.month, nowLocal.day);
    final nextDate = DateTime.utc(nextLocal.year, nextLocal.month, nextLocal.day);
    final dayDelta = nextDate.difference(todayDate).inDays;

    String dayPrefix;
    if (dayDelta == 0) {
      dayPrefix = nextLocal.hour >= 18 ? '今晚' : '今天';
    } else if (dayDelta == 1) {
      dayPrefix = nextLocal.hour < 12 ? '明早' : '明天';
    } else if (dayDelta == 2) {
      dayPrefix = '后天';
    } else {
      dayPrefix = '${nextLocal.month}/${nextLocal.day}';
    }

    final totalMins = diff.inMinutes < 1 ? 1 : diff.inMinutes;
    final String rel;
    if (totalMins < 60) {
      rel = '$totalMins 分钟后';
    } else if (diff.inHours < 24) {
      rel = '${diff.inHours} 小时后';
    } else {
      rel = '${diff.inDays} 天后';
    }
    return '$dayPrefix $hh:$mm · $rel';
  }
}
