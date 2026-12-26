import 'package:flutter_test/flutter_test.dart';
import 'package:sports_sigma_app/src/models/enums.dart';
import 'package:sports_sigma_app/src/repositories/intervals_window.dart';

void main() {
  test(
    'aggregates native workout, calendar and wellness data by local ISO week',
    () {
      final window = IntervalsWindow(
        activities: [
          {
            'id': 'i100',
            'name': 'Morning ride',
            'type': 'Ride',
            'start_date_local': '2026-12-07T07:00:00',
            'moving_time': 3600,
            'distance': 28000,
            'icu_training_load': 55,
            'calories': 510,
            'total_elevation_gain': 250,
            'icu_joules': 487000,
            'icu_zone_times': [
              {'id': 'Z2', 'secs': 3000},
              {'id': 'Z3', 'secs': 600},
            ],
            'icu_hr_zone_times': [
              {'id': 'Z2', 'secs': 3600},
            ],
          },
        ],
        wellness: [
          {
            'id': '2026-12-07',
            'hrv': 61,
            'restingHR': 48,
            'sleepSecs': 27000,
            'ctl': 50.5,
            'atl': 55.5,
          },
        ],
        events: [
          {
            'id': 1,
            'category': 'WORKOUT',
            'type': 'Run',
            'start_date_local': '2026-12-08T00:00:00',
            'name': 'Easy run',
            'icu_training_load': 30,
            'moving_time': 2400,
          },
        ],
      );
      final monday = parseCalendarDay('2026-12-07');
      final result = window.weekDetail(monday, 4);
      expect(result.week.weekCode, '2026-W50');
      expect(result.week.totalDurationSeconds, 3600);
      expect(result.week.totalDistanceKm, 28);
      expect(result.week.actualLoad, 55);
      expect(result.week.plannedLoad, 30);
      expect(result.week.plannedDurationSeconds, 2400);
      expect(result.week.activityCount, 1);
      expect(result.week.calorieActivityCount, 1);
      expect(result.week.totalCaloriesKcal, 510);
      expect(result.week.totalElevationGainM, 250);
      expect(result.week.totalWorkJoules, 487000);
      expect(result.week.days.first.caloriesKcal, 510);
      expect(result.week.computeSportBreakdown().single.caloriesKcal, 510);
      expect(result.week.avgHrvMs, 61);
      expect(result.week.avgSleepHours, 7.5);
      expect(result.week.tsb, -5);
      expect(result.hrZones, {IntensityZone.z2: 3600});
      expect(result.powerZones, {
        IntensityZone.z2: 3000,
        IntensityZone.z3: 600,
      });
      expect(result.paceZones, isEmpty);
      final trends = window.trends(monday, 1, const {});
      expect(trends.pmcSeries.single.date, '2026-12-07');
      expect(
        trends.weeklyLoads.single.zoneLoads.values.reduce((a, b) => a + b),
        55,
      );
    },
  );

  test('leaves uncovered metrics and recovery series unavailable', () {
    final window = IntervalsWindow(activities: [], wellness: [], events: []);
    final monday = weekMonday(parseCalendarDay('2026-01-01'));
    final week = window.week(monday);
    expect(week.weekCode, '2026-W01');
    expect(week.hasFitnessData, isFalse);
    expect(week.hasHrvData, isFalse);
    expect(week.hasSleepData, isFalse);
    expect(week.totalCaloriesKcal, isNull);
    expect(week.totalWorkJoules, isNull);
    expect(window.trends(monday, 1, const {}).pmcSeries, isEmpty);
    expect(() => parseCalendarDay('2026-02-30'), throwsFormatException);
  });
}
