import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:rally_review/core/core.dart';
import 'package:rally_review/core/records.dart';
import 'package:rally_review/core/jobs.dart';
import 'package:rally_review/sports/agent.dart';
import 'package:rally_review/sports/cycling/module.dart';
import 'package:rally_review/weekly/storyboard.dart';
import 'package:sports_sigma_app/training.dart';

void main() {
  final monday = DateTime.utc(2026, 12, 21);
  final week = IntervalsWindow(
    activities: [
      {
        'id': 'i71',
        'type': 'Ride',
        'start_date_local': '2026-12-24T07:30:00',
        'average_cadence': 90,
        'icu_average_watts': 173,
        'total_elevation_gain': 213,
        'distance': 45000,
        'moving_time': 5400,
        'average_heartrate': 134,
        'description': 'never publish',
        'icu_training_load': 75,
        'calories': 890,
      },
    ],
    wellness: [],
    events: [],
  ).week(monday);
  final ride = week.days.expand((d) => d.activities).single;
  final t = Totals([ride]);
  final clips = [
    defaultScene({'video': false, 'n': 0, 'start': 0, 'duration': 0}),
    defaultScene({'video': true, 'n': 1, 'start': 200, 'duration': 1700}),
  ];
  test('cycling has its own analytics and retains cadence through JSON', () {
    final a = ActivitySummary.fromJson(ride.toJson());
    final metrics = const CyclingModule().metrics(a);
    expect(metrics['均速 · km/h'], '30.0');
    expect(metrics['功率 · W'], '173');
    expect(metrics['踏频 · rpm'], '90');
    expect(metrics['爬升 · m'], '213');
    final data = sessionEvidence(a, null);
    expect(data.containsKey('avg_pace_sec_per_km'), isFalse);
    expect(data['avg_cadence_rpm'], 90);
  });
  test('weekly planning excludes notes and athlete IDs and uses local weekly totals', () {
    final msg = jsonEncode(brief(t, clips));
    expect(msg, isNot(contains('never publish')));
    expect(msg, isNot(contains('i71')));
    final p = renderPlan(monday, t, clips, '周报', '出发', '收工');
    expect(p['stats'][2]['value'], '75 TSS');
    expect(p['stats'][3]['value'], '890 kcal');
    expect(p['bars'], [0, 0, 0, 1, 0, 0, 0]);
    expect(totalMillis(clips), 9700);
  });
  final fake = {
    'title': '本周',
    'tagline': '出发',
    'closing': '回顾',
    'scenes': [
      {'n': 1, 'video': false, 'start': 8000, 'length': 1300, 'caption': '路上'},
      {'n': 0, 'start': 500, 'length': 90000, 'caption': '出门'},
    ],
  };
  test(
    'planner can reorder and trim but cannot replace clips or exceed bounds',
    () {
      final p = applyPlan(jsonEncode(fake), clips);
      expect(p['scenes'][0]['n'], 1);
      expect(p['scenes'][0]['video'], true);
      expect(p['scenes'][0]['start'], 400);
      expect(p['scenes'][1]['length'], 5000);
      expect(p['scenes'][1]['start'], 0);
      expect(
        () => applyPlan(jsonEncode({...fake, 'scenes': []}), clips),
        throwsA(isA<Problem>()),
      );
      expect(
        () => applyPlan(jsonEncode({...fake, 'closing': '共 987 km'}), clips),
        throwsA(isA<Problem>()),
      );
      expect(
        () => renderPlan(
          monday,
          t,
          [
            for (int i = 0; i < 8; i++) {...clips.first, 'length': 5000},
          ],
          '',
          '',
          '',
        ),
        throwsA(isA<Problem>()),
      );
    },
  );
  test('weekly and court queues stay separate', () {
    acceptTasks(
      '[{"kind":"weekly","state":"running"},{"kind":"report","state":"queued"}]',
    );
    expect(weeklyTasks.value.single['kind'], 'weekly');
    expect(tasks.value.single['kind'], 'report');
    acceptTasks('[]');
  });
}
