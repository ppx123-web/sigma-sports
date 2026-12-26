import '../models/activity.dart';
import '../models/calendar_event.dart';
import '../models/enums.dart';
import '../models/trends.dart';
import '../models/week_summary.dart';
import '../models/wellness.dart';
import '../services/intervals_models.dart';
import '../utils/formatters.dart';

DateTime calendarDay(DateTime date) =>
    DateTime.utc(date.year, date.month, date.day);

DateTime parseCalendarDay(String date) {
  final parsed = DateTime.tryParse(date);
  if (parsed == null || SigmaFormatters.formatIsoDate(parsed) != date) {
    throw const FormatException('日期必须使用 YYYY-MM-DD 格式。');
  }
  return calendarDay(parsed);
}

DateTime weekMonday(DateTime day) =>
    day.subtract(Duration(days: day.weekday - DateTime.monday));

String isoDay(DateTime day) => SigmaFormatters.formatIsoDate(day);

Iterable<DateTime> calendarDays(DateTime start, DateTime end) sync* {
  for (
    var day = start;
    !day.isAfter(end);
    day = day.add(const Duration(days: 1))
  ) {
    yield day;
  }
}

/// Aggregates only the Intervals.icu rows in the requested calendar window.
class IntervalsWindow {
  IntervalsWindow({
    required List<Map<String, dynamic>> activities,
    required List<Map<String, dynamic>> wellness,
    required List<Map<String, dynamic>> events,
  }) {
    for (final row in activities) {
      final summary = IntervalsModels.activity(row);
      (_activities[summary.date] ??= []).add((summary: summary, raw: row));
    }
    for (final row in wellness) {
      final entry = IntervalsModels.wellness(row);
      _wellness[entry.date] = (entry: entry, raw: row);
    }
    for (final row in events) {
      final event = IntervalsModels.event(row);
      (_events[event.date] ??= []).add(event);
    }
  }

  final _activities =
      <String, List<({ActivitySummary summary, Map<String, dynamic> raw})>>{};
  final _wellness =
      <String, ({WellnessEntry entry, Map<String, dynamic> raw})>{};
  final _events = <String, List<CalendarEvent>>{};

  WeekSummary week(DateTime monday, {bool isPlaceholder = false}) {
    final sunday = monday.add(const Duration(days: 6));
    final days = [
      for (final day in calendarDays(monday, sunday)) _day(isoDay(day)),
    ];
    final activities = days.expand((day) => day.activities);
    final recentFitness = days.reversed
        .map((day) => _fitness(_wellness[day.date]?.raw))
        .nonNulls
        .firstOrNull;
    final hrvValues = days.map((day) => day.wellness?.hrvMs).nonNulls;
    final sleepValues = days.map((day) => day.wellness?.sleepHours).nonNulls;
    final thursday = monday.add(const Duration(days: 3));
    final yearStart = weekMonday(DateTime.utc(thursday.year, 1, 4));
    final zones = <IntensityZone, int>{};
    for (final activity in activities) {
      _mergeZones(zones, activity.zoneSeconds);
    }

    return WeekSummary(
      weekStart: isoDay(monday),
      weekEnd: isoDay(sunday),
      isoYear: thursday.year,
      isoWeek: 1 + monday.difference(yearStart).inDays ~/ 7,
      totalDurationSeconds: activities.fold(
        0,
        (sum, a) => sum + a.durationSeconds,
      ),
      totalDistanceKm: activities.fold(0.0, (sum, a) => sum + a.distanceKm),
      actualLoad: days.fold(0, (sum, day) => sum + day.totalLoad),
      plannedLoad: days.fold(0, (sum, day) => sum + day.plannedLoad),
      ctl: recentFitness?.ctl ?? 0,
      atl: recentFitness?.atl ?? 0,
      tsb: recentFitness?.tsb ?? 0,
      rampRate: recentFitness?.rampRate ?? 0,
      avgHrvMs: _average(hrvValues),
      avgSleepHours: _average(sleepValues),
      hasFitnessData: recentFitness != null,
      hasHrvData: hrvValues.isNotEmpty,
      hasSleepData: sleepValues.isNotEmpty,
      zoneDistribution: zones,
      days: days,
      isPlaceholder: isPlaceholder,
    );
  }

  WeekDeepDive weekDetail(DateTime monday, int compareBaselineWeeks) {
    final current = week(monday);
    final previous = week(monday.subtract(const Duration(days: 7)));
    final baselines = [
      for (var i = 1; i <= compareBaselineWeeks; i++)
        week(monday.subtract(Duration(days: i * 7))),
    ];

    MetricBaselineDelta delta(
      double Function(WeekSummary) select, {
      bool Function(WeekSummary)? hasValue,
    }) {
      return MetricBaselineDelta(
        currentValue: select(current),
        previousWeekValue: select(previous),
        baseline4wValue: _average(
          (hasValue == null ? baselines : baselines.where(hasValue)).map(
            select,
          ),
        ),
      );
    }

    final hrZones = <IntensityZone, int>{};
    final powerZones = <IntensityZone, int>{};
    final paceZones = <IntensityZone, int>{};
    for (final day in current.days) {
      for (final activity in _activities[day.date] ?? const []) {
        _mergeZones(hrZones, IntervalsModels.heartRateZones(activity.raw));
        _mergeZones(powerZones, IntervalsModels.powerZones(activity.raw));
        _mergeZones(paceZones, IntervalsModels.paceZones(activity.raw));
      }
    }

    return WeekDeepDive(
      week: current,
      durationDelta: delta((w) => w.totalDurationSeconds / 3600),
      loadDelta: delta((w) => w.actualLoad.toDouble()),
      highIntensityDelta: delta((w) => w.highIntensityPct),
      hrvDelta: delta((w) => w.avgHrvMs, hasValue: (w) => w.hasHrvData),
      sleepDelta: delta(
        (w) => w.avgSleepHours,
        hasValue: (w) => w.hasSleepData,
      ),
      dailySeries: [
        for (final (index, day) in current.days.indexed)
          DailyLoadRecoveryPoint(
            date: day.date,
            dayLabel: SigmaFormatters.weekdayShort(index),
            load: day.totalLoad,
            hrvMs: day.wellness?.hrvMs ?? 0,
            restingHr: day.wellness?.restingHr ?? 0,
          ),
      ],
      hrZones: hrZones,
      powerZones: powerZones,
      paceZones: paceZones,
      sportBreakdown: current.computeSportBreakdown(),
    );
  }

  TrendsData trends(
    DateTime startMonday,
    int windowWeeks,
    Map<int, CapabilityCurves> curves,
  ) {
    final weeks = <WeeklyLoadStackPoint>[];
    final pmc = <PmcPoint>[];
    for (var i = 0; i < windowWeeks; i++) {
      final summary = week(startMonday.add(Duration(days: i * 7)));
      final zoneLoads = <IntensityZone, int>{};
      for (final day in summary.days) {
        for (final activity in day.activities) {
          final total = activity.zoneSeconds.values.fold(
            0,
            (sum, value) => sum + value,
          );
          if (total <= 0) continue;
          var accumulated = 0;
          var allocated = 0;
          for (final zone in IntensityZone.values) {
            accumulated += activity.zoneSeconds[zone] ?? 0;
            final load = (activity.trainingLoad * accumulated / total).round();
            final share = load - allocated;
            if (share != 0) {
              zoneLoads.update(
                zone,
                (value) => value + share,
                ifAbsent: () => share,
              );
            }
            allocated = load;
          }
        }
        final fitness = _fitness(_wellness[day.date]?.raw);
        if (fitness != null) {
          pmc.add(
            PmcPoint(
              date: day.date,
              ctl: fitness.ctl,
              atl: fitness.atl,
              tsb: fitness.tsb,
              dailyLoad: day.totalLoad,
            ),
          );
        }
      }
      weeks.add(
        WeeklyLoadStackPoint(
          weekStart: summary.weekStart,
          weekLabel: summary.weekCode,
          totalLoad: summary.actualLoad,
          zoneLoads: zoneLoads,
        ),
      );
    }
    return TrendsData(
      windowWeeks: windowWeeks,
      weeklyLoads: weeks,
      pmcSeries: pmc,
      curvesByWindow: curves,
    );
  }

  DayCellData _day(String day) => DayCellData(
    date: day,
    activities: [
      for (final entry in _activities[day] ?? const []) entry.summary,
    ],
    wellness: _wellness[day]?.entry,
    plannedEvents: _events[day] ?? const [],
  );

  static void _mergeZones(
    Map<IntensityZone, int> totals,
    Map<IntensityZone, int> source,
  ) {
    for (final entry in source.entries) {
      totals.update(
        entry.key,
        (value) => value + entry.value,
        ifAbsent: () => entry.value,
      );
    }
  }

  static double _average(Iterable<double> data) {
    var total = 0.0;
    var count = 0;
    for (final n in data) {
      total += n;
      count++;
    }
    return count == 0 ? 0 : total / count;
  }

  static ({double ctl, double atl, double tsb, double rampRate})? _fitness(
    Map<String, dynamic>? row,
  ) {
    if (row == null) return null;
    final ctl = row['ctl'];
    final atl = row['atl'];
    if (ctl is! num || atl is! num) return null;
    final tsb = row['tsb'];
    final ramp = row['rampRate'];
    return (
      ctl: ctl.toDouble(),
      atl: atl.toDouble(),
      tsb: tsb is num ? tsb.toDouble() : (ctl - atl).toDouble(),
      rampRate: ramp is num ? ramp.toDouble() : 0,
    );
  }
}
