/// Shared date/time formatting helpers for the mobile UUI layer.
///
/// The long date line follows the app locale through Flutter's
/// [MaterialLocalizations] (`GlobalMaterialLocalizations` is already wired in
/// `main.dart`), so every supported language gets its own weekday/month form
/// instead of a hard-coded zh/en table. When no localizations are available
/// (e.g. in a bare test) it falls back to the built-in zh/en form.
library;

import 'package:flutter/material.dart';

/// Formats the long date line, e.g. `2026年12月30日 星期三` /
/// `Wednesday, December 30, 2026` according to the app locale.
String uuiFormatDate(BuildContext context, DateTime now) {
  final l10n =
      Localizations.of<MaterialLocalizations>(context, MaterialLocalizations);
  if (l10n != null) return l10n.formatFullDate(now);
  final lang = WidgetsBinding.instance.platformDispatcher.locale.languageCode
      .toLowerCase();
  return _fallbackDate(now, lang);
}

/// Formats a 24h `HH:mm` clock string (digits only, locale-neutral).
String uuiFormatClock(DateTime t) {
  String two(int v) => v.toString().padLeft(2, '0');
  return '${two(t.hour)}:${two(t.minute)}';
}

/// Formats a session duration as `HH:mm:ss`.
String uuiFormatDuration(Duration d) {
  if (d.isNegative) d = Duration.zero;
  String two(int v) => v.toString().padLeft(2, '0');
  final h = two(d.inHours);
  final m = two(d.inMinutes.remainder(60));
  final s = two(d.inSeconds.remainder(60));
  return '$h:$m:$s';
}

String _fallbackDate(DateTime now, String lang) {
  final normalized = lang.toLowerCase();
  if (normalized.isEmpty || normalized.startsWith('zh')) {
    const weekdays = ['一', '二', '三', '四', '五', '六', '日'];
    return '${now.month}月${now.day}日, 星期${weekdays[now.weekday - 1]}';
  }
  const months = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];
  const weekdays = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];
  return '${months[now.month - 1]} ${now.day}, ${weekdays[now.weekday - 1]}';
}
