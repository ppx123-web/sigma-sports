import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rally_review/core/core.dart';
import 'package:rally_review/core/records.dart';
import 'package:rally_review/home/overview.dart';
import 'package:rally_review/sports/badminton/badminton.dart';
import 'package:rally_review/sports/badminton/module.dart';
import 'package:rally_review/sports/module.dart';
import 'package:rally_review/sports/agent.dart';
import 'package:rally_review/sports/running/module.dart';
import 'package:sports_sigma_app/training.dart';

ActivitySummary run(String date, {String id = 'manual1'}) => ActivitySummary(
  id: id,
  title: '晨跑',
  sport: SportType.running,
  date: date,
  trainingLoad: 42,
  durationSeconds: 1800,
  distanceKm: 5,
  avgPaceSecPerKm: 360,
  avgHr: 135,
  primaryZone: IntensityZone.z2,
  notes: '平路',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory directory;
  late TrainingLog log;
  setUp(() {
    directory = Directory.systemTemp.createTempSync('sigma-log');
    log = TrainingLog(directory);
  });
  tearDown(() {
    log.dispose();
    directory.deleteSync(recursive: true);
  });

  test('week boundaries, native badminton, unknown vs zero, no duplicate ICU workouts', () async {
    final monday = weekMonday(DateTime.utc(2027, 1, 1));
    expect(isoDay(monday), '2026-12-28');
    await log.save(run('2026-12-27'));
    await log.save(run('2027-01-03', id: 'manual2'));
    await log.save(run('2027-01-04', id: 'manual3'));
    final remote = IntervalsWindow(
      activities: [
        {
          'id': 'i1',
          'start_date_local': '2026-12-29T12:30:00',
          'type': 'Badminton',
          'calories': 450,
          'moving_time': 2300,
        },
        {
          'id': 'i2',
          'start_date_local': '2026-12-28T11:10:00',
          'type': 'Ride',
          'icu_training_load': 0,
          'calories': 0,
        },
      ],
      wellness: [],
      events: [],
    ).week(monday);
    final t = Totals(log.activities([remote, remote])).week(monday);
    expect(t.count, 3);
    expect(t.kcal, 450);
    expect(t.calorieCount, 2);
    expect(t.load, 42);
    expect(t.loadCount, 2);
    expect(t.sport(SportType.badminton).count, 1);
    expect(t.sport(SportType.badminton).load, isNull);
    expect(t.sport(SportType.cycling).load, 0);
    expect(t.sport(SportType.running).kcal, isNull);
  });

  test('manual data persists independently, wellness overrides only entered metrics', () async {
    const day = '2026-12-24';
    await log.save(run(day));
    await log.saveBody(const WellnessEntry(date: day, weightKg: 68.5));
    final remote = IntervalsWindow(
      activities: [],
      wellness: [
        {'id': day, 'weight': 73, 'restingHR': 49},
      ],
      events: [],
    ).week(DateTime.utc(2026, 12, 21));
    final next = TrainingLog(directory);
    await next.load();
    expect(next.entries['manual1']!.sport, SportType.running);
    expect(next.wellness(day, [remote]).weightKg, 68.5);
    expect(next.wellness(day, [remote]).restingHr, 49);
    expect(next.wellness(day, []).restingHr, isNull);
    await next.remove(next.entries.values.single);
    expect(next.activities([]), isEmpty);
    expect(next.body[day]?.weightKg, 68.5);
    next.dispose();
  });

  test('run agent snapshots contain metrics but no route, no partial report on invalid responses', () async {
    final ctrl = AppController(
      capabilities: PlatformCapabilities.detect(),
      sportsRepository: DevSportsRepository(),
    );
    addTearDown(() {
      ctrl.dispose();
    });
    final a = run('2026-12-24');
    final agent = EnduranceAgent(
      log,
      ctrl,
      const RunningModule(),
      request: (provider, model, role, evidence) async {
        expect(evidence['avg_pace_sec_per_km'], 360);
        expect(evidence['notes'], '平路');
        expect(evidence['source'], 'manual');
        expect(evidence.containsKey('streams'), isFalse);
        expect(evidence.containsKey('id'), isFalse);
        return jsonEncode({
          for (final section in reviewSections.keys) section: 'test $section',
        });
      },
    );
    final review = await agent.analyze(a, 1, 'test');
    expect(review['sections']['evidence'], 'test evidence');
    expect((await agent.history(id: a.id)).length, 1);
    final bad = EnduranceAgent(
      log,
      ctrl,
      const RunningModule(),
      request: (a, b, c, d) async => '{}',
    );
    await expectLater(bad.analyze(a, 0, 'test'), throwsA(isA<Problem>()));
    expect((await agent.history()).length, 1);
  });

  test('FIT analysis keeps device split timing and bounded evidence', () {
    final a = run('2026-12-25', id: 'i7');
    final laps = List.generate(
      83,
      (i) => ActivityInterval(
        index: i + 1,
        label: 'lap',
        durationSeconds: 61,
        zone: null,
        distanceMeters: 200,
        timerSeconds: 60.5,
        elapsedSeconds: 65,
        pauseBeforeSeconds: 4,
      ),
    );
    final data = sessionEvidence(
      a,
      ActivityDetail(
        summary: a,
        intervals: laps,
        fitSplits: FitActivitySplits(laps: laps, pauses: []),
        streams: [],
        hrZones: {},
        powerZones: {},
        paceZones: {},
      ),
    );
    expect(data['source'], 'original_fit');
    expect(data['lap_count'], 83);
    expect(data['first_laps'].length, 80);
    expect(data['first_laps'][0]['timer_seconds'], 60.5);
    expect(data['first_laps'][0]['pause_before_seconds'], 4);
  });

  for (final brightness in Brightness.values) {
    testWidgets(
      'overview filters workouts and keeps their attachments on narrow screens in $brightness',
      (tester) async {
        tester.view.physicalSize = const Size(320, 850);
        if (brightness == Brightness.light) {
          tester.platformDispatcher.textScaleFactorTestValue = 1.3;
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        }
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final date = isoDay(calendarDay(DateTime.now()));
        final controller = AppController(
          capabilities: PlatformCapabilities.detect(),
          sportsRepository: DevSportsRepository(),
        );
        final session = BadmintonSession();
        addTearDown(() {
          controller.dispose();
          session.dispose();
        });
        final modules = {
          SportType.running: const RunningModule(),
          SportType.badminton: BadmintonModule(session),
        };
        log.entries['manual1'] = run(date);
        await tester.pumpWidget(
          MaterialApp(
            theme: sportsTheme(brightness),
            home: Scaffold(
              body: Overview(
                sports: SportContext(log, controller, (_) {}),
                modules: modules,
                add: () {},
                sync: () {},
                refresh: () async {},
                calendar: (_) {},
                tasks: () {},
                pending: 0,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('晨跑'), findsOneWidget);

        expect(
          find.textContaining('42  TSS', findRichText: true),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
        if (brightness == Brightness.light) {
          final today = '一二三四五六日'[DateTime.now().weekday - 1];
          await tester.tap(find.text(today));
          await tester.pumpAndSettle();
          expect(find.text('全周'), findsOneWidget);
          expect(find.text('晨跑'), findsOneWidget);
          await tester.tap(find.text(today));
          await tester.pumpAndSettle();
          expect(find.text('运动记录'), findsOneWidget);
        }
        await tester.drag(find.byType(ListView), const Offset(0, -430));
        await tester.pumpAndSettle();
        expect(find.text('添加照片或视频'), findsOneWidget);
        await tester.drag(find.byType(ListView), const Offset(0, 490));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('上一周'));
        await tester.pumpAndSettle();
        expect(find.text('晨跑'), findsNothing);
        expect(find.text('添加照片或视频'), findsNothing);
        await tester.drag(find.byType(ListView), const Offset(0, -350));
        await tester.pumpAndSettle();
        expect(find.text('记录跑步'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
