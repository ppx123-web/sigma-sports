import 'activity.dart';
import 'calendar_event.dart';
import 'enums.dart';
import 'wellness.dart';

class DayCellData {
  const DayCellData({
    required this.date,
    this.wellness,
    this.activities = const <ActivitySummary>[],
    this.plannedEvents = const <CalendarEvent>[],
  });

  /// ISO date string `YYYY-MM-DD`.
  final String date;
  final WellnessEntry? wellness;
  final List<ActivitySummary> activities;
  final List<CalendarEvent> plannedEvents;

  bool get isRestDay => activities.isEmpty && plannedEvents.isEmpty;

  int get totalLoad =>
      activities.fold<int>(0, (sum, a) => sum + a.trainingLoad);

  int get plannedLoad =>
      plannedEvents.fold<int>(0, (sum, e) => sum + e.plannedLoad);

  int? get caloriesKcal => _sumRecorded(activities.map((a) => a.caloriesKcal));

  DayCellData copyWith({
    WellnessEntry? wellness,
    List<ActivitySummary>? activities,
    List<CalendarEvent>? plannedEvents,
  }) {
    return DayCellData(
      date: date,
      wellness: wellness ?? this.wellness,
      activities: activities ?? this.activities,
      plannedEvents: plannedEvents ?? this.plannedEvents,
    );
  }
}

class SportBreakdownEntry {
  const SportBreakdownEntry({
    required this.sport,
    required this.durationSeconds,
    required this.distanceKm,
    required this.load,
    required this.sessionCount,
    this.caloriesKcal,
  });

  final SportType sport;
  final int durationSeconds;
  final double distanceKm;
  final int load;
  final int sessionCount;
  final int? caloriesKcal;
}

class WeekSummary {
  const WeekSummary({
    required this.weekStart,
    required this.weekEnd,
    required this.isoYear,
    required this.isoWeek,
    required this.totalDurationSeconds,
    required this.totalDistanceKm,
    required this.actualLoad,
    required this.plannedLoad,
    required this.ctl,
    required this.atl,
    required this.tsb,
    required this.rampRate,
    required this.avgHrvMs,
    required this.avgSleepHours,
    required this.zoneDistribution,
    required this.days,
    this.isPlaceholder = false,
    this.hasFitnessData = true,
    this.hasHrvData = true,
    this.hasSleepData = true,
  });

  /// Monday ISO date `YYYY-MM-DD`.
  final String weekStart;

  /// Sunday ISO date `YYYY-MM-DD`.
  final String weekEnd;
  final int isoYear;
  final int isoWeek;
  final int totalDurationSeconds;
  final double totalDistanceKm;
  final int actualLoad;
  final int plannedLoad;
  final double ctl;
  final double atl;
  final double tsb;
  final double rampRate;
  final double avgHrvMs;
  final double avgSleepHours;
  final Map<IntensityZone, int> zoneDistribution;
  final List<DayCellData> days;
  final bool isPlaceholder;
  final bool hasFitnessData;
  final bool hasHrvData;
  final bool hasSleepData;

  String get weekCode => '$isoYear-W${isoWeek.toString().padLeft(2, '0')}';
  Iterable<ActivitySummary> get _activities =>
      days.expand((day) => day.activities);
  int get activityCount => _activities.length;
  int get calorieActivityCount =>
      _activities.where((a) => a.caloriesKcal != null).length;
  int? get totalCaloriesKcal =>
      _sumRecorded(_activities.map((a) => a.caloriesKcal));
  int? get totalElevationGainM =>
      _sumRecorded(_activities.map((a) => a.elevationGainM));
  int? get totalWorkJoules =>
      _sumRecorded(_activities.map((a) => a.workJoules));

  int get plannedDurationSeconds => days
      .expand((day) => day.plannedEvents)
      .fold(0, (sum, event) => sum + event.plannedDurationSeconds);

  double get completionRatio {
    if (plannedLoad <= 0) return actualLoad > 0 ? 1.0 : 0.0;
    return (actualLoad / plannedLoad).clamp(0.0, 1.5);
  }

  int get completionPct {
    if (plannedLoad <= 0) return actualLoad > 0 ? 100 : 0;
    return ((actualLoad / plannedLoad) * 100).round();
  }

  double get highIntensityPct {
    final total = zoneDistribution.values.fold<int>(0, (s, v) => s + v);
    if (total <= 0) return 0;
    final high =
        (zoneDistribution[IntensityZone.z4] ?? 0) +
        (zoneDistribution[IntensityZone.z5] ?? 0) +
        (zoneDistribution[IntensityZone.z6] ?? 0) +
        (zoneDistribution[IntensityZone.z7] ?? 0);
    return (high / total) * 100;
  }

  List<SportBreakdownEntry> computeSportBreakdown() {
    final map = <SportType, List<ActivitySummary>>{};
    for (final day in days) {
      for (final act in day.activities) {
        map.putIfAbsent(act.sport, () => <ActivitySummary>[]).add(act);
      }
    }
    final list = map.entries
        .map(
          (entry) => SportBreakdownEntry(
            sport: entry.key,
            durationSeconds: entry.value.fold<int>(
              0,
              (s, a) => s + a.durationSeconds,
            ),
            distanceKm: entry.value.fold<double>(0, (s, a) => s + a.distanceKm),
            load: entry.value.fold<int>(0, (s, a) => s + a.trainingLoad),
            sessionCount: entry.value.length,
            caloriesKcal: _sumRecorded(entry.value.map((a) => a.caloriesKcal)),
          ),
        )
        .toList();
    list.sort((a, b) => b.load.compareTo(a.load));
    return list;
  }

  WeekSummary copyWith({
    int? totalDurationSeconds,
    double? totalDistanceKm,
    int? actualLoad,
    int? plannedLoad,
    double? avgHrvMs,
    double? avgSleepHours,
    Map<IntensityZone, int>? zoneDistribution,
    List<DayCellData>? days,
  }) {
    return WeekSummary(
      weekStart: weekStart,
      weekEnd: weekEnd,
      isoYear: isoYear,
      isoWeek: isoWeek,
      totalDurationSeconds: totalDurationSeconds ?? this.totalDurationSeconds,
      totalDistanceKm: totalDistanceKm ?? this.totalDistanceKm,
      actualLoad: actualLoad ?? this.actualLoad,
      plannedLoad: plannedLoad ?? this.plannedLoad,
      ctl: ctl,
      atl: atl,
      tsb: tsb,
      rampRate: rampRate,
      avgHrvMs: avgHrvMs ?? this.avgHrvMs,
      avgSleepHours: avgSleepHours ?? this.avgSleepHours,
      zoneDistribution: zoneDistribution ?? this.zoneDistribution,
      days: days ?? this.days,
      isPlaceholder: isPlaceholder,
      hasFitnessData: hasFitnessData,
      hasHrvData: hasHrvData,
      hasSleepData: hasSleepData,
    );
  }
}

int? _sumRecorded(Iterable<num?> values) {
  num? sum;
  for (final value in values.nonNulls) {
    sum = (sum ?? 0) + value;
  }
  return sum?.round();
}

class MetricBaselineDelta {
  const MetricBaselineDelta({
    required this.currentValue,
    required this.previousWeekValue,
    required this.baseline4wValue,
  });

  final double currentValue;
  final double previousWeekValue;
  final double baseline4wValue;

  double get vsPrevPct => previousWeekValue == 0
      ? 0
      : ((currentValue - previousWeekValue) / previousWeekValue) * 100;

  double get vsBaselinePct => baseline4wValue == 0
      ? 0
      : ((currentValue - baseline4wValue) / baseline4wValue) * 100;
}

class DailyLoadRecoveryPoint {
  const DailyLoadRecoveryPoint({
    required this.date,
    required this.dayLabel,
    required this.load,
    required this.hrvMs,
    required this.restingHr,
  });

  final String date;
  final String dayLabel;
  final int load;
  final double hrvMs;
  final int restingHr;
}

class WeekDeepDive {
  const WeekDeepDive({
    required this.week,
    required this.durationDelta,
    required this.loadDelta,
    required this.highIntensityDelta,
    required this.hrvDelta,
    required this.sleepDelta,
    required this.dailySeries,
    required this.hrZones,
    required this.powerZones,
    required this.paceZones,
    required this.sportBreakdown,
  });

  final WeekSummary week;
  final MetricBaselineDelta durationDelta;
  final MetricBaselineDelta loadDelta;
  final MetricBaselineDelta highIntensityDelta;
  final MetricBaselineDelta hrvDelta;
  final MetricBaselineDelta sleepDelta;
  final List<DailyLoadRecoveryPoint> dailySeries;
  final Map<IntensityZone, int> hrZones;
  final Map<IntensityZone, int> powerZones;
  final Map<IntensityZone, int> paceZones;
  final List<SportBreakdownEntry> sportBreakdown;

  Map<IntensityZone, int> zonesFor(ZoneMetricView view) {
    switch (view) {
      case ZoneMetricView.heartRate:
        return hrZones;
      case ZoneMetricView.power:
        return powerZones;
      case ZoneMetricView.pace:
        return paceZones;
    }
  }
}
