/// Shared date/time formatting helpers for the mobile UUI layer.
///
/// Only `zh*` locales get the Chinese "M月D日, 星期X" form; every other locale
/// falls back to the English "Month D, Weekday" form. Kept dependency-free (no
/// `intl` locale data initialisation) so it is safe to call from overlays that
/// rebuild once per second.
library;

/// Formats the long date line, e.g. `12月30日, 星期二` / `December 30, Tuesday`.
///
/// [lang] is the value of the `lang` local option. Callers should cache it
/// instead of reading it from FFI on every build.
String uuiFormatDate(DateTime now, String lang) {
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

/// Formats a 24h `HH:mm` clock string.
String uuiFormatClock(DateTime t) {
  String two(int v) => v.toString().padLeft(2, '0');
  return '${two(t.hour)}:${two(t.minute)}';
}

/// Formats a session duration as `HH:mm:ss`.
String uuiFormatDuration(Duration d) {
  String two(int v) => v.toString().padLeft(2, '0');
  final h = two(d.inHours);
  final m = two(d.inMinutes.remainder(60));
  final s = two(d.inSeconds.remainder(60));
  return '$h:$m:$s';
}
