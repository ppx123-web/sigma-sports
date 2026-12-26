part of 'deepseek_agent_repository.dart';

const _historyToolName = 'query_training_history';

const _historyTool = {
  'type': 'function',
  'function': {
    'name': _historyToolName,
    'description':
        '按运动和日期查询已完成的历史训练，返回合计、每周与前后半段统计、活动列表和覆盖范围。'
        '对于跨日期趋势或推算，先查询数据再给出结论。这个工具只读。',
    'parameters': {
      'type': 'object',
      'properties': {
        'sport': {
          'type': 'string',
          'enum': [
            'running',
            'cycling',
            'swimming',
            'strength',
            'other',
            'all',
          ],
        },
        'recent_months': {
          'type': 'integer',
          'minimum': 1,
          'maximum': 12,
          'description': '相对于今天的自然月数。例如最近两个月传 2。',
        },
        'recent_days': {'type': 'integer', 'minimum': 1, 'maximum': 367},
        'start_date': {'type': 'string', 'description': '起始日期，YYYY-MM-DD。'},
        'end_date': {'type': 'string', 'description': '结束日期，YYYY-MM-DD。省略取今天。'},
      },
      'required': ['sport'],
    },
  },
};

class _HistoryQuery {
  const _HistoryQuery(this.start, this.end, this.sport);

  final DateTime start;
  final DateTime end;
  final SportType? sport;

  String get startDate => isoDay(start);
  String get endDate => isoDay(end);
  String get sportName => sport?.name ?? 'all';
  int get dayCount => end.difference(start).inDays + 1;
  String get description => '${sport?.labelZh ?? '全部运动'} $startDate 至 $endDate';

  static _HistoryQuery parse(Map<String, dynamic> args, DateTime today) {
    final sportValue = args['sport'];
    final sport = SportType.values
        .where((s) => s.name == sportValue)
        .firstOrNull;
    if (sport == null && sportValue != 'all') {
      throw const FormatException('请选择有效的运动类型。');
    }

    DateTime? readDate(String key) {
      final value = args[key];
      if (value == null) return null;
      if (value is! String) throw const FormatException('日期格式无效。');
      return parseCalendarDay(value);
    }

    final end = readDate('end_date') ?? today;
    final explicit = readDate('start_date');
    final months = args['recent_months'];
    final days = args['recent_days'];
    if ([explicit, months, days].nonNulls.length != 1 ||
        (months != null && (months is! int || months < 1 || months > 12)) ||
        (days != null && (days is! int || days < 1 || days > 367))) {
      throw const FormatException('请提供日期范围、最近月数或最近天数中的一项。');
    }
    final start = switch ((explicit, months, days)) {
      (final start?, _, _) => start,
      (_, final int months, _) => _monthsBefore(end, months),
      (_, _, final int days) => end.subtract(Duration(days: days - 1)),
      _ => throw const FormatException('日期范围无效。'),
    };
    final query = _HistoryQuery(start, end, sport);
    if (end.isAfter(today) || query.dayCount < 1 || query.dayCount > 367) {
      throw const FormatException('请选择截至今天、跨度不超过 12 个月的日期范围。');
    }
    return query;
  }
}

DateTime _monthsBefore(DateTime end, int months) {
  final first = DateTime.utc(end.year, end.month - months);
  final lastDay = DateTime.utc(first.year, first.month + 1, 0).day;
  return DateTime.utc(first.year, first.month, end.day.clamp(1, lastDay));
}

Map<String, Object?> _historyResult(
  _HistoryQuery query,
  ActivityHistory history,
) {
  final activities =
      history.activities
          .where((a) => query.sport == null || a.sport == query.sport)
          .toList()
        ..sort((a, b) => a.date.compareTo(b.date));
  final byWeek = <String, List<ActivitySummary>>{};
  for (final activity in activities) {
    final monday = isoDay(weekMonday(parseCalendarDay(activity.date)));
    (byWeek[monday] ??= []).add(activity);
  }
  final split = isoDay(query.start.add(Duration(days: query.dayCount ~/ 2)));
  const detailLimit = 100;
  return {
    'status': history.coveredDays == 0
        ? 'unavailable'
        : history.coveredDays < query.dayCount ||
              history.unavailableActivityCount > 0
        ? 'partial'
        : 'ok',
    'sport': query.sportName,
    'start_date': query.startDate,
    'end_date': query.endDate,
    'covered_days': history.coveredDays,
    'requested_days': query.dayCount,
    'unavailable_activities_unclassified': history.unavailableActivityCount,
    'totals': _historyTotals(activities, query.sport),
    if (query.dayCount >= 2) ...{
      'first_half': {
        'start_date': query.startDate,
        'end_date': isoDay(
          parseCalendarDay(split).subtract(const Duration(days: 1)),
        ),
        ..._historyTotals(
          activities.where((a) => a.date.compareTo(split) < 0),
          query.sport,
        ),
      },
      'second_half': {
        'start_date': split,
        'end_date': query.endDate,
        ..._historyTotals(
          activities.where((a) => a.date.compareTo(split) >= 0),
          query.sport,
        ),
      },
    },
    'weeks': [
      for (
        var monday = weekMonday(query.start);
        !monday.isAfter(query.end);
        monday = monday.add(const Duration(days: 7))
      )
        {
          'week_start': isoDay(monday),
          ..._historyTotals(byWeek[isoDay(monday)] ?? [], query.sport),
        },
    ],
    'activity_rows_truncated': activities.length > detailLimit,
    'activities': [
      for (final activity in activities.reversed.take(detailLimit))
        {
          'activity_id': activity.id,
          'title': _excerpt(activity.title, 100),
          'date': activity.date,
          'sport': activity.sport.name,
          'distance_km': activity.distanceKm,
          'duration_seconds': activity.durationSeconds,
          'training_load': activity.trainingLoad,
          'pace_seconds_per_km': ?activity.avgPaceSecPerKm,
          'avg_hr_bpm': ?activity.avgHr,
          'elevation_gain_m': ?activity.elevationGainM,
          'avg_power_w': ?activity.avgPowerW,
        },
    ],
  };
}

Map<String, Object?> _historyTotals(
  Iterable<ActivitySummary> activities,
  SportType? sport,
) {
  var count = 0;
  var distance = 0.0;
  var seconds = 0;
  var load = 0;
  var paceDistance = 0.0;
  var paceSeconds = 0;
  var hrSamples = 0;
  var hrSeconds = 0;
  var weightedHr = 0;
  for (final activity in activities) {
    count++;
    distance += activity.distanceKm;
    seconds += activity.durationSeconds;
    load += activity.trainingLoad;
    if (activity.durationSeconds <= 0) continue;
    if (activity.distanceKm > 0) {
      paceDistance += activity.distanceKm;
      paceSeconds += activity.durationSeconds;
    }
    if (activity.avgHr case final hr? when hr > 0) {
      hrSamples++;
      hrSeconds += activity.durationSeconds;
      weightedHr += hr * activity.durationSeconds;
    }
  }
  return {
    'count': count,
    'distance_km': (distance * 100).round() / 100,
    'duration_seconds': seconds,
    'training_load': load,
    if (paceDistance > 0 && sport == SportType.running)
      'distance_weighted_pace_seconds_per_km': (paceSeconds / paceDistance)
          .round(),
    if (hrSeconds > 0)
      'duration_weighted_hr_bpm': (weightedHr / hrSeconds).round(),
    'hr_activity_count': hrSamples,
  };
}
