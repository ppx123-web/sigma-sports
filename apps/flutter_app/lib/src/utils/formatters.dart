/// Formatting helpers for sports metrics and ISO dates.
abstract final class SigmaFormatters {
  static String duration(int seconds, {bool compact = false}) {
    if (seconds <= 0) return '0m';
    final hours = seconds ~/ 3600;
    final mins = (seconds % 3600) ~/ 60;
    if (hours > 0 && mins > 0) {
      return compact ? '${hours}h${mins}m' : '${hours}h ${mins}m';
    }
    if (hours > 0) return '${hours}h';
    return '${mins}m';
  }

  static String durationMmSs(int seconds) {
    final mins = seconds ~/ 60;
    final secs = seconds % 60;
    return '$mins:${secs.toString().padLeft(2, '0')}';
  }

  static String timerDuration(double? seconds) {
    if (seconds == null) return '—';
    final tenths = (seconds * 10).round();
    return '${durationMmSs(tenths ~/ 10)}.${tenths % 10}';
  }

  static String distance(double km) {
    if (km <= 0) return '0.0 km';
    return '${km.toStringAsFixed(1)} km';
  }

  static String wholeMetric(num? value, String unit) {
    if (value == null) return '—';
    final amount = value.round().toString().replaceAllMapped(
      RegExp(r'\B(?=(?:\d{3})+(?!\d))'),
      (_) => ',',
    );
    return '$amount $unit';
  }

  static String pace(int? secPerKm) {
    if (secPerKm == null || secPerKm <= 0) return '--:--/km';
    final mins = secPerKm ~/ 60;
    final secs = secPerKm % 60;
    return '$mins:${secs.toString().padLeft(2, '0')}/km';
  }

  static String signedNumber(double value, {int decimals = 1}) {
    final prefix = value > 0 ? '+' : '';
    return '$prefix${value.toStringAsFixed(decimals)}';
  }

  static String signedPercent(double value) {
    final prefix = value > 0 ? '+' : '';
    return '$prefix${value.toStringAsFixed(1)}%';
  }

  /// Formats `2026-12-07` -> `12/07`.
  static String shortMonthDay(String isoDate) {
    final parts = isoDate.split('-');
    if (parts.length != 3) return isoDate;
    final month = int.tryParse(parts[1]) ?? 0;
    final day = int.tryParse(parts[2]) ?? 0;
    return '$month/$day';
  }

  /// Formats `2026-12-07` -> `12/07` with leading zeros.
  static String paddedMonthDay(String isoDate) {
    final parts = isoDate.split('-');
    if (parts.length != 3) return isoDate;
    return '${parts[1]}/${parts[2]}';
  }

  static String weekdayShort(int index0To6) {
    const names = <String>['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    return names[index0To6.clamp(0, 6)];
  }

  static String weekdayZh(int index0To6) {
    const names = <String>['周一', '周二', '周三', '周四', '周五', '周六', '周日'];
    return names[index0To6.clamp(0, 6)];
  }

  static String formatIsoDate(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  static String formatTimeHm(DateTime dt) {
    final h = dt.hour.toString().padLeft(2, '0');
    final m = dt.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }
}
