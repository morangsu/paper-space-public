import 'package:intl/intl.dart';

/// 本地日历日键：'YYYY-MM-DD'（设备本地时区，§5.4 日志口径）。
String localDateKey(DateTime at) => DateFormat('yyyy-MM-dd').format(at.toLocal());

/// 本地日历日差（不含时分秒），用于 review_logs.elapsed_days。
double localCalendarDaysBetween(DateTime from, DateTime to) {
  final a = DateTime(from.toLocal().year, from.toLocal().month, from.toLocal().day);
  final b = DateTime(to.toLocal().year, to.toLocal().month, to.toLocal().day);
  return b.difference(a).inDays.toDouble();
}

/// 分钟级间隔的中文标签，如「1 分钟」「10 分钟」「5.5 分钟」。
String shortIntervalLabel(Duration d) {
  final minutes = d.inSeconds / 60.0;
  if (minutes < 60) {
    final text = minutes == minutes.roundToDouble()
        ? minutes.toStringAsFixed(0)
        : minutes.toStringAsFixed(1);
    return '$text 分钟';
  }
  if (d.inHours < 24) return '${d.inHours} 小时';
  return '${d.inDays} 天';
}

/// 天数间隔的中文标签，如「1 天」「33 天」「2.4 个月」。
String dayIntervalLabel(double days) {
  if (days < 1) return '<1 天';
  if (days < 31) return '${days.round()} 天';
  if (days < 365) {
    final months = days / 30.0;
    return '${months.toStringAsFixed(1)} 个月';
  }
  final years = days / 365.0;
  return '${years.toStringAsFixed(1)} 年';
}

/// 「x 分钟前 / 今天 / 明天」这类相对描述。
String relativeDayLabel(DateTime due, DateTime now) {
  final diff = localCalendarDaysBetween(now, due);
  if (diff < -1) return '逾期 ${(-diff).round()} 天';
  if (diff < 0) return '今天到期';
  if (diff == 0) return '今天';
  if (diff == 1) return '明天';
  if (diff < 30) return '还有 ${diff.round()} 天';
  return dayIntervalLabel(diff);
}
