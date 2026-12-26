import 'dart:math' as math;

import '../models/activity.dart';
import '../models/audit.dart';
import '../models/calendar_event.dart';
import '../models/enums.dart';
import '../models/trends.dart';
import '../models/week_summary.dart';
import '../models/wellness.dart';
import '../utils/formatters.dart';

/// Deterministic seed dataset anchored at 2026-W49 (2026-12-07 ~ 2026-12-13)
/// matching the Sigma UI specification and Intervals.icu Weekly Dashboard layout.
class SeedSportsStore {
  SeedSportsStore() {
    _initialize();
  }

  /// All 52 weeks ordered newest -> oldest (`W49` at index 0).
  final List<WeekSummary> allWeeks = <WeekSummary>[];

  /// Tracks the visible range of the local sample dataset (initially 4 weeks).
  int cachedWeekCount = 4;

  final Map<String, ActivityDetail> _activityDetails =
      <String, ActivityDetail>{};

  final List<AuditLogEntry> auditLogs = <AuditLogEntry>[];
  int _nextAuditId = 1;
  int _nextEventId = 1;

  void _initialize() {
    final anchorMonday = DateTime.utc(2026, 12, 7); // 2026-W49 Monday

    // Build 2026-W49 explicitly to mirror the spec hero numbers.
    final w49 = _buildW49();
    final w48 = _buildW48();
    allWeeks.add(w49);
    allWeeks.add(w48);

    // Generate 50 additional historical weeks (W47 back to 2025-W50) for lazy loading & 52w trends.
    for (int offset = 2; offset < 52; offset++) {
      final monday = anchorMonday.subtract(Duration(days: offset * 7));
      allWeeks.add(_generateHistoricalWeek(monday, offset));
    }

    // Seed initial audit history.
    auditLogs.addAll(<AuditLogEntry>[
      AuditLogEntry(
        id: 'aud_001',
        timestamp: DateTime(2026, 12, 12, 18, 25),
        actor: 'user',
        action: 'PATCH /api/v1/activities/act_20261212_long_ride',
        target: '周六长距离骑行',
        status: '示例记录',
        summary: '更新 RPE = 7、Feel = 4，并补充后半程补给笔记',
        diffDetail: 'RPE: 6 → 7 · Notes: +42 chars',
      ),
      AuditLogEntry(
        id: 'aud_002',
        timestamp: DateTime(2026, 12, 11, 8, 12),
        actor: 'user',
        action: 'PUT /api/v1/wellness/2026-12-11',
        target: '2026-12-11 Wellness',
        status: '示例记录',
        summary: '录入晨起 HRV 66ms、静息心率 47bpm、睡眠 7.9h',
        diffDetail: 'HRV: 64 → 66ms · Sleep: 7.4 → 7.9h',
      ),
      AuditLogEntry(
        id: 'aud_003',
        timestamp: DateTime(2026, 12, 9, 20, 40),
        actor: 'agent',
        action: 'PATCH /api/v1/events/evt_20261213_plan',
        target: '12/13 计划课表',
        status: '示例记录',
        summary: 'AI 教练建议将周日计划从阈值间歇调整为 Z2 有氧耐力 90m',
        diffDetail: 'Load: 110 → 80 · Zone: Z4 → Z2',
      ),
    ]);
  }

  WeekSummary _buildW49() {
    final monAct = ActivitySummary(
      id: 'act_20261207_z2_ride',
      date: '2026-12-07',
      title: 'Z2 有氧耐力骑行',
      sport: SportType.cycling,
      durationSeconds: 75 * 60,
      distanceKm: 36.4,
      trainingLoad: 68,
      primaryZone: IntensityZone.z2,
      avgHr: 138,
      avgPowerW: 204,
      decouplingPct: 2.1,
      rpe: 4,
      feel: 4,
      tags: const <String>['有氧基础', '室内骑行台'],
      notes: '心率漂移仅 2.1%，踏频稳定在 90rpm，状态轻盈。',
      zoneSeconds: const <IntensityZone, int>{
        IntensityZone.z1: 540,
        IntensityZone.z2: 3360,
        IntensityZone.z3: 540,
        IntensityZone.z4: 60,
      },
    );

    final tueAct = ActivitySummary(
      id: 'act_20261208_threshold_run',
      date: '2026-12-08',
      title: '阈值间歇跑 3×10m',
      sport: SportType.running,
      durationSeconds: 52 * 60,
      distanceKm: 11.2,
      trainingLoad: 84,
      primaryZone: IntensityZone.z4,
      avgHr: 166,
      avgPaceSecPerKm: 252, // 4:12/km
      decouplingPct: 3.4,
      rpe: 8,
      feel: 4,
      tags: const <String>['阈值', '乳酸门槛'],
      notes: '三组 10 分钟阈值配速稳定在 4:04~4:07/km，第三组后半段心率略升。',
      zoneSeconds: const <IntensityZone, int>{
        IntensityZone.z1: 360,
        IntensityZone.z2: 720,
        IntensityZone.z3: 480,
        IntensityZone.z4: 1380,
        IntensityZone.z5: 180,
      },
    );

    final thuAct = ActivitySummary(
      id: 'act_20261210_vo2_ride',
      date: '2026-12-10',
      title: '间歇冲刺 5×4m VO2',
      sport: SportType.cycling,
      durationSeconds: 65 * 60,
      distanceKm: 31.8,
      trainingLoad: 92,
      primaryZone: IntensityZone.z5,
      avgHr: 158,
      avgPowerW: 248,
      decouplingPct: 4.6,
      rpe: 8,
      feel: 3,
      tags: const <String>['VO2Max', '高强度'],
      notes: '第 4~5 组目标功率 315W 轻微掉功至 304W，腿部略有累积疲劳。',
      zoneSeconds: const <IntensityZone, int>{
        IntensityZone.z1: 600,
        IntensityZone.z2: 1200,
        IntensityZone.z3: 480,
        IntensityZone.z4: 540,
        IntensityZone.z5: 900,
        IntensityZone.z6: 180,
      },
    );

    final friAct = ActivitySummary(
      id: 'act_20261211_easy_run',
      date: '2026-12-11',
      title: '轻松恢复跑',
      sport: SportType.running,
      durationSeconds: 45 * 60,
      distanceKm: 8.2,
      trainingLoad: 42,
      primaryZone: IntensityZone.z2,
      avgHr: 136,
      avgPaceSecPerKm: 325, // 5:25/km
      decouplingPct: 1.4,
      rpe: 3,
      feel: 5,
      tags: const <String>['恢复', '轻松跑'],
      notes: '全程鼻呼吸，晨起 HRV 回升至 66ms，下肢明显松快。',
      zoneSeconds: const <IntensityZone, int>{
        IntensityZone.z1: 720,
        IntensityZone.z2: 1860,
        IntensityZone.z3: 120,
      },
    );

    final satRide = ActivitySummary(
      id: 'act_20261212_long_ride',
      date: '2026-12-12',
      title: '周六长距离骑行',
      sport: SportType.cycling,
      durationSeconds: 210 * 60, // 3h 30m
      distanceKm: 55.0,
      trainingLoad: 186,
      primaryZone: IntensityZone.z2,
      avgHr: 144,
      avgPowerW: 214,
      decouplingPct: 5.8,
      rpe: 7,
      feel: 4,
      tags: const <String>['长距离', '爬坡耐力'],
      notes: '前 2.5h 极稳，最后 40 分钟逆风拉扯导致有氧漂移升至 5.8%，需加强碳水补给至 75g/h。',
      zoneSeconds: const <IntensityZone, int>{
        IntensityZone.z1: 1440,
        IntensityZone.z2: 7560,
        IntensityZone.z3: 2460,
        IntensityZone.z4: 900,
        IntensityZone.z5: 240,
      },
    );

    final satStrength = ActivitySummary(
      id: 'act_20261212_core_strength',
      date: '2026-12-12',
      title: '核心与下肢稳定力量',
      sport: SportType.strength,
      durationSeconds: 78 * 60, // brings week total to exact 8h 45m
      distanceKm: 0,
      trainingLoad: 40, // brings week total load to exact 512
      primaryZone: IntensityZone.z1,
      avgHr: 112,
      decouplingPct: 0.8,
      rpe: 5,
      feel: 4,
      tags: const <String>['力量', '防伤病'],
      notes: '保加利亚分腿蹲、单腿硬拉与核心抗旋训练。',
      zoneSeconds: const <IntensityZone, int>{
        IntensityZone.z1: 3180,
        IntensityZone.z2: 1500,
      },
    );

    final sunPlan = CalendarEvent(
      id: 'evt_20261213_plan',
      date: '2026-12-13',
      type: CalendarEventType.plannedWorkout,
      title: '计划 · Z2 有氧巩固',
      sport: SportType.cycling,
      plannedDurationSeconds: 90 * 60,
      plannedLoad: 80,
      targetZone: IntensityZone.z2,
      description: '保持 68-73% FTP，控制心率不超过 142bpm，为下周减量做铺垫。',
    );

    final wedPlanNote = CalendarEvent(
      id: 'evt_20261209_note',
      date: '2026-12-09',
      type: CalendarEventType.note,
      title: '主动恢复 & 泡沫轴放松',
      sport: SportType.other,
      plannedDurationSeconds: 0,
      plannedLoad: 0,
      targetZone: IntensityZone.z1,
      description: 'HRV 降至 58ms，安排完全休息与早睡。',
    );

    final days = <DayCellData>[
      DayCellData(
        date: '2026-12-07',
        wellness: const WellnessEntry(
          date: '2026-12-07',
          weightKg: 67.4,
          hrvMs: 65,
          restingHr: 48,
          sleepHours: 7.8,
          soreness: 2,
          fatigue: 2,
        ),
        activities: <ActivitySummary>[monAct],
      ),
      DayCellData(
        date: '2026-12-08',
        wellness: const WellnessEntry(
          date: '2026-12-08',
          weightKg: 67.3,
          hrvMs: 62,
          restingHr: 49,
          sleepHours: 7.4,
          soreness: 2,
          fatigue: 3,
        ),
        activities: <ActivitySummary>[tueAct],
      ),
      DayCellData(
        date: '2026-12-09',
        wellness: const WellnessEntry(
          date: '2026-12-09',
          weightKg: 67.5,
          hrvMs: 58,
          restingHr: 52,
          sleepHours: 6.8,
          soreness: 4,
          fatigue: 4,
          notes: '阈值跑后腿部略紧，HRV 偏低。',
        ),
        plannedEvents: <CalendarEvent>[wedPlanNote],
      ),
      DayCellData(
        date: '2026-12-10',
        wellness: const WellnessEntry(
          date: '2026-12-10',
          weightKg: 67.2,
          hrvMs: 64,
          restingHr: 48,
          sleepHours: 7.6,
          soreness: 2,
          fatigue: 2,
        ),
        activities: <ActivitySummary>[thuAct],
      ),
      DayCellData(
        date: '2026-12-11',
        wellness: const WellnessEntry(
          date: '2026-12-11',
          weightKg: 67.1,
          hrvMs: 66,
          restingHr: 47,
          sleepHours: 7.9,
          soreness: 2,
          fatigue: 2,
        ),
        activities: <ActivitySummary>[friAct],
      ),
      DayCellData(
        date: '2026-12-12',
        wellness: const WellnessEntry(
          date: '2026-12-12',
          weightKg: 67.0,
          hrvMs: 61,
          restingHr: 50,
          sleepHours: 7.1,
          soreness: 3,
          fatigue: 3,
        ),
        activities: <ActivitySummary>[satRide, satStrength],
      ),
      DayCellData(
        date: '2026-12-13',
        wellness: const WellnessEntry(
          date: '2026-12-13',
          weightKg: 67.2,
          hrvMs: 63,
          restingHr: 49,
          sleepHours: 7.5,
          soreness: 3,
          fatigue: 3,
        ),
        plannedEvents: <CalendarEvent>[sunPlan],
      ),
    ];

    return WeekSummary(
      weekStart: '2026-12-07',
      weekEnd: '2026-12-13',
      isoYear: 2026,
      isoWeek: 49,
      totalDurationSeconds: 8 * 3600 + 45 * 60, // 8h 45m
      totalDistanceKm: 142.6,
      actualLoad: 512,
      plannedLoad: 560,
      ctl: 64.0,
      atl: 71.0,
      tsb: -7.0,
      rampRate: 3.2,
      avgHrvMs: 63.0,
      avgSleepHours: 7.4,
      zoneDistribution: _aggregateZones(days),
      days: days,
    );
  }

  WeekSummary _buildW48() {
    final acts = <String, ActivitySummary>{
      '2026-11-30': const ActivitySummary(
        id: 'act_20261130_z2_ride',
        date: '2026-11-30',
        title: 'Z2 节奏耐力骑行',
        sport: SportType.cycling,
        durationSeconds: 70 * 60,
        distanceKm: 34.2,
        trainingLoad: 64,
        primaryZone: IntensityZone.z2,
        avgHr: 137,
        avgPowerW: 201,
        decouplingPct: 1.9,
        rpe: 4,
        feel: 4,
        zoneSeconds: <IntensityZone, int>{
          IntensityZone.z1: 420,
          IntensityZone.z2: 3300,
          IntensityZone.z3: 480,
        },
      ),
      '2026-12-01': const ActivitySummary(
        id: 'act_20261201_tempo_run',
        date: '2026-12-01',
        title: '马拉松配速节奏跑',
        sport: SportType.running,
        durationSeconds: 56 * 60,
        distanceKm: 12.1,
        trainingLoad: 78,
        primaryZone: IntensityZone.z3,
        avgHr: 156,
        avgPaceSecPerKm: 277,
        decouplingPct: 2.8,
        rpe: 6,
        feel: 4,
        zoneSeconds: <IntensityZone, int>{
          IntensityZone.z1: 300,
          IntensityZone.z2: 960,
          IntensityZone.z3: 1860,
          IntensityZone.z4: 240,
        },
      ),
      '2026-12-03': const ActivitySummary(
        id: 'act_20261203_sweetspot',
        date: '2026-12-03',
        title: '甜区骑行 3×15m',
        sport: SportType.cycling,
        durationSeconds: 75 * 60,
        distanceKm: 37.5,
        trainingLoad: 88,
        primaryZone: IntensityZone.z3,
        avgHr: 152,
        avgPowerW: 236,
        decouplingPct: 3.1,
        rpe: 7,
        feel: 4,
        zoneSeconds: <IntensityZone, int>{
          IntensityZone.z1: 540,
          IntensityZone.z2: 1260,
          IntensityZone.z3: 2100,
          IntensityZone.z4: 600,
        },
      ),
      '2026-12-05': const ActivitySummary(
        id: 'act_20261205_threshold_run',
        date: '2026-12-05',
        title: '12/05 阈值跑',
        sport: SportType.running,
        durationSeconds: 58 * 60,
        distanceKm: 12.6,
        trainingLoad: 94,
        primaryZone: IntensityZone.z4,
        avgHr: 168,
        avgPaceSecPerKm: 248,
        decouplingPct: 3.9,
        rpe: 8,
        feel: 5,
        tags: <String>['阈值跑', 'PB 区间'],
        notes: '本周期最扎实的阈值跑，心率控制比上月同配速低 3bpm。',
        zoneSeconds: <IntensityZone, int>{
          IntensityZone.z1: 360,
          IntensityZone.z2: 840,
          IntensityZone.z3: 540,
          IntensityZone.z4: 1560,
          IntensityZone.z5: 180,
        },
      ),
      '2026-12-06': const ActivitySummary(
        id: 'act_20261206_endurance_ride',
        date: '2026-12-06',
        title: '周日有氧长骑',
        sport: SportType.cycling,
        durationSeconds: 185 * 60,
        distanceKm: 88.4,
        trainingLoad: 156,
        primaryZone: IntensityZone.z2,
        avgHr: 141,
        avgPowerW: 208,
        decouplingPct: 3.5,
        rpe: 6,
        feel: 4,
        zoneSeconds: <IntensityZone, int>{
          IntensityZone.z1: 1200,
          IntensityZone.z2: 7500,
          IntensityZone.z3: 2040,
          IntensityZone.z4: 360,
        },
      ),
    };

    final dates = <String>[
      '2026-11-30',
      '2026-12-01',
      '2026-12-02',
      '2026-12-03',
      '2026-12-04',
      '2026-12-05',
      '2026-12-06',
    ];
    final hrvs = <double>[66, 64, 65, 62, 67, 63, 64];
    final rhrs = <int>[47, 48, 48, 49, 47, 49, 48];
    final sleeps = <double>[7.9, 7.6, 8.1, 7.5, 8.0, 7.4, 7.7];

    final days = List<DayCellData>.generate(7, (i) {
      final date = dates[i];
      final act = acts[date];
      return DayCellData(
        date: date,
        wellness: WellnessEntry(
          date: date,
          weightKg: 67.5 - i * 0.03,
          hrvMs: hrvs[i],
          restingHr: rhrs[i],
          sleepHours: sleeps[i],
          soreness: 2,
          fatigue: i == 5 ? 3 : 2,
        ),
        activities: act == null ? const <ActivitySummary>[] : <ActivitySummary>[act],
      );
    });

    return WeekSummary(
      weekStart: '2026-11-30',
      weekEnd: '2026-12-06',
      isoYear: 2026,
      isoWeek: 48,
      totalDurationSeconds:
          acts.values.fold<int>(0, (s, a) => s + a.durationSeconds),
      totalDistanceKm: acts.values.fold<double>(0, (s, a) => s + a.distanceKm),
      actualLoad: acts.values.fold<int>(0, (s, a) => s + a.trainingLoad),
      plannedLoad: 510,
      ctl: 60.8,
      atl: 65.2,
      tsb: -4.4,
      rampRate: 2.6,
      avgHrvMs: 64.4,
      avgSleepHours: 7.7,
      zoneDistribution: _aggregateZones(days),
      days: days,
    );
  }

  WeekSummary _generateHistoricalWeek(DateTime monday, int offset) {
    final rng = math.Random(202600 + offset * 37);
    final isDeload = offset % 4 == 3;
    final scale = isDeload ? 0.72 : (0.88 + rng.nextDouble() * 0.22);

    final days = <DayCellData>[];
    int totalDuration = 0;
    double totalDist = 0;
    int totalLoad = 0;
    double sumHrv = 0;
    double sumSleep = 0;

    for (int d = 0; d < 7; d++) {
      final dayDt = monday.add(Duration(days: d));
      final dateStr = SigmaFormatters.formatIsoDate(dayDt);
      final hrv = (61 + rng.nextInt(9) - (d == 2 ? 4 : 0)).toDouble();
      final sleep = 7.0 + rng.nextDouble() * 1.2;
      sumHrv += hrv;
      sumSleep += sleep;

      final dayActs = <ActivitySummary>[];
      if (d != 2 && !(isDeload && d == 4)) {
        final isRun = d == 1 || d == 4;
        final isLong = d == 5 || d == 6;
        final sport = isRun ? SportType.running : SportType.cycling;
        final durationMin = isLong
            ? (130 * scale).round()
            : (isRun ? (48 * scale).round() : (65 * scale).round());
        final load = isLong
            ? (135 * scale).round()
            : (d == 1 || d == 3 ? (82 * scale).round() : (56 * scale).round());
        final dist = isRun
            ? double.parse((durationMin * 0.205).toStringAsFixed(1))
            : double.parse((durationMin * 0.48).toStringAsFixed(1));
        final zone = d == 1
            ? IntensityZone.z4
            : (d == 3 ? IntensityZone.z5 : IntensityZone.z2);

        final zSecs = <IntensityZone, int>{
          IntensityZone.z1: (durationMin * 60 * 0.14).round(),
          IntensityZone.z2: (durationMin * 60 * (zone == IntensityZone.z2 ? 0.68 : 0.36)).round(),
          IntensityZone.z3: (durationMin * 60 * 0.16).round(),
          IntensityZone.z4: (durationMin * 60 * (zone == IntensityZone.z4 ? 0.28 : 0.06)).round(),
          IntensityZone.z5: (durationMin * 60 * (zone == IntensityZone.z5 ? 0.20 : 0.02)).round(),
        };

        final act = ActivitySummary(
          id: 'act_${dateStr.replaceAll('-', '')}_${sport.name}',
          date: dateStr,
          title: isLong
              ? (isRun ? '周末耐力长跑' : '周末长距离耐力骑行')
              : (zone == IntensityZone.z4
                  ? '阈值节奏课'
                  : (zone == IntensityZone.z5 ? 'VO2 间歇课' : 'Z2 有氧基础')),
          sport: sport,
          durationSeconds: durationMin * 60,
          distanceKm: dist,
          trainingLoad: load,
          primaryZone: zone,
          avgHr: zone == IntensityZone.z4
              ? 164
              : (zone == IntensityZone.z5 ? 160 : 139),
          avgPowerW: isRun ? null : (200 + (zone.index * 14)),
          avgPaceSecPerKm: isRun ? (zone == IntensityZone.z4 ? 255 : 318) : null,
          decouplingPct: double.parse((1.8 + rng.nextDouble() * 3.5).toStringAsFixed(1)),
          rpe: zone.index + 3,
          feel: 4,
          zoneSeconds: zSecs,
        );
        dayActs.add(act);
        totalDuration += act.durationSeconds;
        totalDist += act.distanceKm;
        totalLoad += act.trainingLoad;
      }

      days.add(
        DayCellData(
          date: dateStr,
          wellness: WellnessEntry(
            date: dateStr,
            weightKg: 67.6 + (offset * 0.02),
            hrvMs: hrv,
            restingHr: 48 + (hrv < 61 ? 3 : 0),
            sleepHours: double.parse(sleep.toStringAsFixed(1)),
            soreness: 2,
            fatigue: d == 5 ? 3 : 2,
          ),
          activities: dayActs,
        ),
      );
    }

    final sunday = monday.add(const Duration(days: 6));
    int isoYear = 2026;
    int isoWeek = 49 - offset;
    if (isoWeek <= 0) {
      isoYear = 2025;
      isoWeek += 52;
    }
    final ctl = (63.5 - offset * 0.35 + (isDeload ? -1.5 : 0)).clamp(38.0, 72.0);
    final atl = (ctl + (isDeload ? -8.5 : (rng.nextDouble() * 12 - 3))).clamp(30.0, 82.0);
    final tsb = ctl - atl;

    return WeekSummary(
      weekStart: SigmaFormatters.formatIsoDate(monday),
      weekEnd: SigmaFormatters.formatIsoDate(sunday),
      isoYear: isoYear,
      isoWeek: isoWeek,
      totalDurationSeconds: totalDuration,
      totalDistanceKm: double.parse(totalDist.toStringAsFixed(1)),
      actualLoad: totalLoad,
      plannedLoad: (totalLoad * 1.06).round(),
      ctl: double.parse(ctl.toStringAsFixed(1)),
      atl: double.parse(atl.toStringAsFixed(1)),
      tsb: double.parse(tsb.toStringAsFixed(1)),
      rampRate: double.parse((isDeload ? -1.4 : 1.5 + rng.nextDouble() * 2.2).toStringAsFixed(1)),
      avgHrvMs: double.parse((sumHrv / 7).toStringAsFixed(1)),
      avgSleepHours: double.parse((sumSleep / 7).toStringAsFixed(1)),
      zoneDistribution: _aggregateZones(days),
      days: days,
    );
  }

  ActivityDetail _buildActivityDetail(
    ActivitySummary summary, {
    required bool includeIntervals,
    required bool includeStreams,
  }) {
    final totalSecs = math.max(summary.durationSeconds, 1200);
    final baseZones = summary.zoneSeconds.isEmpty
        ? <IntensityZone, int>{
            IntensityZone.z1: (totalSecs * 0.18).round(),
            IntensityZone.z2: (totalSecs * 0.56).round(),
            IntensityZone.z3: (totalSecs * 0.16).round(),
            IntensityZone.z4: (totalSecs * 0.10).round(),
          }
        : summary.zoneSeconds;

    return ActivityDetail(
      summary: summary,
      intervals: includeIntervals
          ? _buildIntervals(summary, totalSecs)
          : const [],
      streams: includeStreams ? _buildStreams(summary, totalSecs) : const [],
      hrZones: baseZones,
      powerZones: _shiftZones(baseZones, 1.06),
      paceZones: _shiftZones(baseZones, 0.94),
    );
  }

  List<ActivityStreamPoint> _buildStreams(
    ActivitySummary summary,
    int totalSecs,
  ) {
    final rng = math.Random(summary.id.hashCode);
    const sampleCount = 96;
    final step = math.max(1, totalSecs ~/ sampleCount);

    final streams = <ActivityStreamPoint>[];
    double alt = 42;
    for (int i = 0; i < sampleCount; i++) {
      final t = i * step;
      final progress = i / (sampleCount - 1);
      final intervalWave =
          (summary.primaryZone.index >= 3 && progress > 0.18 && progress < 0.85)
          ? (math.sin(progress * math.pi * 6) > 0 ? 1.0 : -0.45)
          : math.sin(progress * math.pi * 2) * 0.15;

      final basePower = (summary.avgPowerW ?? 210).toDouble();
      final power = summary.sport == SportType.cycling
          ? (basePower + intervalWave * 58 + (rng.nextDouble() - 0.5) * 16)
                .clamp(110.0, 390.0)
          : null;

      final baseHr = (summary.avgHr ?? 145).toDouble();
      final drift = progress * (summary.decouplingPct ?? 2.5) * 1.4;
      final hr =
          (baseHr + intervalWave * 16 + drift + (rng.nextDouble() - 0.5) * 4)
              .clamp(98.0, 192.0);

      final basePace = (summary.avgPaceSecPerKm ?? 285).toDouble();
      final pace = summary.sport == SportType.running
          ? (basePace - intervalWave * 28 + (rng.nextDouble() - 0.5) * 7).clamp(
              210.0,
              390.0,
            )
          : null;

      final cadence = summary.sport == SportType.running
          ? (174 + intervalWave * 8 + (rng.nextDouble() - 0.5) * 3)
          : (88 + intervalWave * 6 + (rng.nextDouble() - 0.5) * 3);

      alt =
          (alt +
                  math.sin(progress * math.pi * 3) * 4.5 +
                  (rng.nextDouble() - 0.45) * 2)
              .clamp(18.0, 320.0);

      streams.add(
        ActivityStreamPoint(
          elapsedSeconds: t,
          powerW: power,
          heartRate: hr,
          paceSecPerKm: pace,
          cadence: cadence,
          altitudeM: alt,
        ),
      );
    }

    return streams;
  }

  List<ActivityInterval> _buildIntervals(
    ActivitySummary summary,
    int totalSecs,
  ) {
    return <ActivityInterval>[
      ActivityInterval(
        index: 1,
        label: '热身 Warmup',
        durationSeconds: (totalSecs * 0.15).round(),
        zone: IntensityZone.z1,
        avgPowerW: summary.avgPowerW != null
            ? (summary.avgPowerW! * 0.72).round()
            : null,
        avgHr: summary.avgHr != null ? summary.avgHr! - 18 : 124,
        avgPaceSecPerKm: summary.avgPaceSecPerKm != null
            ? summary.avgPaceSecPerKm! + 42
            : null,
        avgCadence: summary.sport == SportType.running ? 168 : 85,
      ),
      ActivityInterval(
        index: 2,
        label: '主课段 #1',
        durationSeconds: (totalSecs * 0.25).round(),
        zone: summary.primaryZone,
        avgPowerW: summary.avgPowerW != null
            ? (summary.avgPowerW! * 1.08).round()
            : null,
        avgHr: summary.avgHr != null ? summary.avgHr! + 4 : 152,
        avgPaceSecPerKm: summary.avgPaceSecPerKm != null
            ? summary.avgPaceSecPerKm! - 10
            : null,
        avgCadence: summary.sport == SportType.running ? 178 : 92,
      ),
      ActivityInterval(
        index: 3,
        label: '主课段 #2',
        durationSeconds: (totalSecs * 0.25).round(),
        zone: summary.primaryZone,
        avgPowerW: summary.avgPowerW != null
            ? (summary.avgPowerW! * 1.11).round()
            : null,
        avgHr: summary.avgHr != null ? summary.avgHr! + 8 : 157,
        avgPaceSecPerKm: summary.avgPaceSecPerKm != null
            ? summary.avgPaceSecPerKm! - 12
            : null,
        avgCadence: summary.sport == SportType.running ? 179 : 91,
      ),
      ActivityInterval(
        index: 4,
        label: '主课段 #3',
        durationSeconds: (totalSecs * 0.22).round(),
        zone: summary.primaryZone,
        avgPowerW: summary.avgPowerW != null
            ? (summary.avgPowerW! * 1.05).round()
            : null,
        avgHr: summary.avgHr != null ? summary.avgHr! + 11 : 161,
        avgPaceSecPerKm: summary.avgPaceSecPerKm != null
            ? summary.avgPaceSecPerKm! - 6
            : null,
        avgCadence: summary.sport == SportType.running ? 176 : 89,
      ),
      ActivityInterval(
        index: 5,
        label: '冷身 Cooldown',
        durationSeconds: (totalSecs * 0.13).round(),
        zone: IntensityZone.z1,
        avgPowerW: summary.avgPowerW != null
            ? (summary.avgPowerW! * 0.65).round()
            : null,
        avgHr: summary.avgHr != null ? summary.avgHr! - 20 : 122,
        avgPaceSecPerKm: summary.avgPaceSecPerKm != null
            ? summary.avgPaceSecPerKm! + 48
            : null,
        avgCadence: summary.sport == SportType.running ? 166 : 84,
      ),
    ];
  }

  ActivityDetail? getActivityDetail(
    String activityId, {
    bool includeIntervals = true,
    bool includeStreams = true,
  }) {
    final existing = _activityDetails[activityId];
    if (existing != null) {
      if (includeIntervals && includeStreams) return existing;
      return ActivityDetail(
        summary: existing.summary,
        intervals: includeIntervals ? existing.intervals : const [],
        streams: includeStreams ? existing.streams : const [],
        hrZones: existing.hrZones,
        powerZones: existing.powerZones,
        paceZones: existing.paceZones,
      );
    }
    for (final w in allWeeks) {
      for (final d in w.days) {
        for (final a in d.activities) {
          if (a.id == activityId) {
            final detail = _buildActivityDetail(
              a,
              includeIntervals: includeIntervals,
              includeStreams: includeStreams,
            );
            if (includeIntervals && includeStreams) {
              _activityDetails[activityId] = detail;
            }
            return detail;
          }
        }
      }
    }
    return null;
  }

  WeekDeepDive buildWeekDeepDive(String weekStart, {int compareBaselineWeeks = 4}) {
    final idx = allWeeks.indexWhere((w) => w.weekStart == weekStart);
    if (idx == -1) throw StateError('示例数据中没有 $weekStart 这一周');
    final current = allWeeks[idx];
    final prev = idx + 1 < allWeeks.length ? allWeeks[idx + 1] : current;

    final baselineSlice = <WeekSummary>[];
    final startIdx = idx + 1;
    for (int i = startIdx;
        i < math.min(allWeeks.length, startIdx + compareBaselineWeeks);
        i++) {
      baselineSlice.add(allWeeks[i]);
    }
    if (baselineSlice.isEmpty) baselineSlice.add(prev);

    double avgOf(double Function(WeekSummary w) pick) =>
        baselineSlice.fold<double>(0, (s, w) => s + pick(w)) /
        baselineSlice.length;

    final dailySeries = List<DailyLoadRecoveryPoint>.generate(
      current.days.length,
      (i) {
        final day = current.days[i];
        return DailyLoadRecoveryPoint(
          date: day.date,
          dayLabel: SigmaFormatters.weekdayShort(i),
          load: day.totalLoad,
          hrvMs: day.wellness?.hrvMs ?? current.avgHrvMs,
          restingHr: day.wellness?.restingHr ?? 49,
        );
      },
    );

    return WeekDeepDive(
      week: current,
      durationDelta: MetricBaselineDelta(
        currentValue: current.totalDurationSeconds / 3600,
        previousWeekValue: prev.totalDurationSeconds / 3600,
        baseline4wValue: avgOf((w) => w.totalDurationSeconds / 3600),
      ),
      loadDelta: MetricBaselineDelta(
        currentValue: current.actualLoad.toDouble(),
        previousWeekValue: prev.actualLoad.toDouble(),
        baseline4wValue: avgOf((w) => w.actualLoad.toDouble()),
      ),
      highIntensityDelta: MetricBaselineDelta(
        currentValue: current.highIntensityPct,
        previousWeekValue: prev.highIntensityPct,
        baseline4wValue: avgOf((w) => w.highIntensityPct),
      ),
      hrvDelta: MetricBaselineDelta(
        currentValue: current.avgHrvMs,
        previousWeekValue: prev.avgHrvMs,
        baseline4wValue: avgOf((w) => w.avgHrvMs),
      ),
      sleepDelta: MetricBaselineDelta(
        currentValue: current.avgSleepHours,
        previousWeekValue: prev.avgSleepHours,
        baseline4wValue: avgOf((w) => w.avgSleepHours),
      ),
      dailySeries: dailySeries,
      hrZones: current.zoneDistribution,
      powerZones: _shiftZones(current.zoneDistribution, 1.08),
      paceZones: _shiftZones(current.zoneDistribution, 0.92),
      sportBreakdown: current.computeSportBreakdown(),
    );
  }

  TrendsData buildTrends({int windowWeeks = 16}) {
    final slice = allWeeks.take(windowWeeks.clamp(4, allWeeks.length)).toList().reversed.toList();

    final weeklyLoads = slice.map((w) {
      final totalZ = w.zoneDistribution.values.fold<int>(0, (s, v) => s + v);
      final zoneLoads = <IntensityZone, int>{};
      if (totalZ > 0) {
        for (final z in IntensityZone.values) {
          final secs = w.zoneDistribution[z] ?? 0;
          zoneLoads[z] = ((secs / totalZ) * w.actualLoad).round();
        }
      }
      return WeeklyLoadStackPoint(
        weekStart: w.weekStart,
        weekLabel: 'W${w.isoWeek.toString().padLeft(2, '0')}',
        totalLoad: w.actualLoad,
        zoneLoads: zoneLoads,
      );
    }).toList();

    final pmcSeries = <PmcPoint>[];
    for (final w in slice) {
      for (int i = 0; i < w.days.length; i++) {
        final day = w.days[i];
        final frac = i / 6.0;
        final ctl = w.ctl - (1 - frac) * (w.rampRate * 0.45);
        final atl = w.atl + (day.totalLoad - 70) * 0.06;
        pmcSeries.add(
          PmcPoint(
            date: day.date,
            ctl: double.parse(ctl.toStringAsFixed(1)),
            atl: double.parse(atl.toStringAsFixed(1)),
            tsb: double.parse((ctl - atl).toStringAsFixed(1)),
            dailyLoad: day.totalLoad,
          ),
        );
      }
    }

    CapabilityCurves curvesFor(int days, double boost) {
      final durations = <(int, String)>[
        (5, '5s'),
        (30, '30s'),
        (60, '1m'),
        (300, '5m'),
        (1200, '20m'),
        (3600, '60m'),
      ];
      const basePower = <double>[780, 510, 418, 326, 286, 258];
      const baseHr = <double>[186, 184, 182, 178, 172, 165];
      const basePace = <double>[192, 206, 215, 232, 246, 268];

      return CapabilityCurves(
        windowDays: days,
        powerCurve: List<CurvePoint>.generate(
          durations.length,
          (i) => CurvePoint(
            durationSeconds: durations[i].$1,
            label: durations[i].$2,
            value: double.parse((basePower[i] * boost).toStringAsFixed(0)),
          ),
        ),
        hrCurve: List<CurvePoint>.generate(
          durations.length,
          (i) => CurvePoint(
            durationSeconds: durations[i].$1,
            label: durations[i].$2,
            value: double.parse((baseHr[i] + (boost - 1.0) * 28).toStringAsFixed(0)),
          ),
        ),
        paceCurve: List<CurvePoint>.generate(
          durations.length,
          (i) => CurvePoint(
            durationSeconds: durations[i].$1,
            label: durations[i].$2,
            value: double.parse((basePace[i] / boost).toStringAsFixed(0)),
          ),
        ),
      );
    }

    return TrendsData(
      windowWeeks: windowWeeks,
      weeklyLoads: weeklyLoads,
      pmcSeries: pmcSeries,
      curvesByWindow: <int, CapabilityCurves>{
        42: curvesFor(42, 0.985),
        90: curvesFor(90, 1.0),
        365: curvesFor(365, 1.03),
      },
    );
  }

  WellnessEntry upsertWellness(
    String date,
    WellnessEntry entry, {
    String actor = 'user',
  }) {
    if (date != entry.date) throw ArgumentError.value(entry.date, 'entry.date');
    final (weekIndex, dayIndex) = _requireDay(date);
    final week = allWeeks[weekIndex];
    final saved = entry.copyWith(updatedAt: DateTime.now());
    final updatedDays = List<DayCellData>.of(week.days);
    updatedDays[dayIndex] = updatedDays[dayIndex].copyWith(wellness: saved);

    double average(Iterable<double> values, double fallback) {
      if (values.isEmpty) return fallback;
      final mean = values.reduce((a, b) => a + b) / values.length;
      return double.parse(mean.toStringAsFixed(1));
    }

    allWeeks[weekIndex] = week.copyWith(
      days: updatedDays,
      avgHrvMs: average(
        updatedDays.map((day) => day.wellness?.hrvMs).whereType<double>(),
        week.avgHrvMs,
      ),
      avgSleepHours: average(
        updatedDays.map((day) => day.wellness?.sleepHours).whereType<double>(),
        week.avgSleepHours,
      ),
    );
    _recordAudit(
      actor: actor,
      action: 'PUT /api/v1/wellness/$date',
      target: '$date Wellness',
      summary:
          'HRV ${saved.hrvMs?.round() ?? '--'}ms · RHR ${saved.restingHr ?? '--'}bpm · 睡眠 ${saved.sleepHours?.toStringAsFixed(1) ?? '--'}h',
    );
    return saved;
  }

  ActivitySummary? updateActivity(
    String activityId,
    ActivityUpdatePatch patch, {
    String actor = 'user',
  }) {
    ActivitySummary? updated;
    for (int wi = 0; wi < allWeeks.length; wi++) {
      final week = allWeeks[wi];
      bool weekChanged = false;
      final newDays = week.days.map((day) {
        final idx = day.activities.indexWhere((a) => a.id == activityId);
        if (idx == -1) return day;
        weekChanged = true;
        final copy = List<ActivitySummary>.from(day.activities);
        updated = copy[idx].copyWith(
          title: patch.title,
          notes: patch.notes,
          rpe: patch.rpe,
          feel: patch.feel,
          tags: patch.tags,
        );
        copy[idx] = updated!;
        return day.copyWith(activities: copy);
      }).toList();
      if (weekChanged) {
        allWeeks[wi] = week.copyWith(days: newDays);
        break;
      }
    }
    if (updated != null) {
      final existing = _activityDetails[activityId];
      if (existing != null) {
        _activityDetails[activityId] = existing.copyWith(summary: updated);
      }
      _recordAudit(
        actor: actor,
        action: 'PATCH /api/v1/activities/$activityId',
        target: updated!.title,
        summary:
            '更新活动元数据 (RPE: ${updated!.rpe ?? '-'}, Feel: ${updated!.feel ?? '-'})',
        diffDetail: patch.notes != null ? '已更新训练复盘笔记' : null,
      );
    }
    return updated;
  }

  CalendarEvent createEvent(CalendarEvent event, {String actor = 'user'}) {
    final (weekIndex, dayIndex) = _requireDay(event.date);
    var id = event.id;
    if (id.isEmpty) {
      do {
        id = 'evt_local_${_nextEventId++}';
      } while (_eventDay(id) != null);
    } else if (_eventDay(id) != null) {
      throw StateError('日历条目 $id 已存在');
    }
    final created = event.copyWith(id: id);
    _replaceDayEvents(weekIndex, dayIndex, <CalendarEvent>[
      ...allWeeks[weekIndex].days[dayIndex].plannedEvents,
      created,
    ]);
    _recordAudit(
      actor: actor,
      action: 'POST /api/v1/events',
      target: '${created.date} ${created.title}',
      summary: '新增${created.type.labelZh}（计划负荷 ${created.plannedLoad}）',
    );
    return created;
  }

  CalendarEvent updateEvent(
    String eventId,
    CalendarEvent updated, {
    String actor = 'user',
  }) {
    final source = _eventDay(eventId);
    if (source == null) throw StateError('找不到日历条目 $eventId');
    final target = _requireDay(updated.date);
    final (sourceWeek, sourceDay) = source;
    final (targetWeek, targetDay) = target;
    final oldEvents = allWeeks[sourceWeek].days[sourceDay].plannedEvents;
    final saved = updated.copyWith(id: eventId);
    if (source == target) {
      _replaceDayEvents(sourceWeek, sourceDay, <CalendarEvent>[
        for (final event in oldEvents) event.id == eventId ? saved : event,
      ]);
    } else {
      _replaceDayEvents(sourceWeek, sourceDay, <CalendarEvent>[
        for (final event in oldEvents)
          if (event.id != eventId) event,
      ]);
      _replaceDayEvents(targetWeek, targetDay, <CalendarEvent>[
        ...allWeeks[targetWeek].days[targetDay].plannedEvents,
        saved,
      ]);
    }
    _recordAudit(
      actor: actor,
      action: 'PATCH /api/v1/events/$eventId',
      target: '${saved.date} ${saved.title}',
      summary:
          '调整为 ${saved.targetZone.code} · ${SigmaFormatters.duration(saved.plannedDurationSeconds)} · P:${saved.plannedLoad}',
    );
    return saved;
  }

  bool deleteEvent(String eventId, {String actor = 'user'}) {
    final location = _eventDay(eventId);
    if (location == null) return false;
    final (weekIndex, dayIndex) = location;
    final events = List<CalendarEvent>.of(
      allWeeks[weekIndex].days[dayIndex].plannedEvents,
    );
    final removed = events.removeAt(
      events.indexWhere((event) => event.id == eventId),
    );
    _replaceDayEvents(weekIndex, dayIndex, events);
    _recordAudit(
      actor: actor,
      action: 'DELETE /api/v1/events/$eventId',
      target: '${removed.date} ${removed.title}',
      summary: '已从训练日历移除该计划条目',
    );
    return true;
  }

  (int, int) _requireDay(String date) {
    for (var weekIndex = 0; weekIndex < allWeeks.length; weekIndex++) {
      final dayIndex = allWeeks[weekIndex].days.indexWhere(
        (day) => day.date == date,
      );
      if (dayIndex != -1) return (weekIndex, dayIndex);
    }
    throw StateError('$date 超出本地示例数据的日期范围');
  }

  (int, int)? _eventDay(String eventId) {
    for (var weekIndex = 0; weekIndex < allWeeks.length; weekIndex++) {
      final dayIndex = allWeeks[weekIndex].days.indexWhere(
        (day) => day.plannedEvents.any((event) => event.id == eventId),
      );
      if (dayIndex != -1) return (weekIndex, dayIndex);
    }
    return null;
  }

  void _replaceDayEvents(
    int weekIndex,
    int dayIndex,
    List<CalendarEvent> events,
  ) {
    final week = allWeeks[weekIndex];
    final days = List<DayCellData>.of(week.days);
    final before = days[dayIndex];
    final after = before.copyWith(plannedEvents: events);
    days[dayIndex] = after;
    allWeeks[weekIndex] = week.copyWith(
      days: days,
      plannedLoad: math.max(
        0,
        week.plannedLoad + after.plannedLoad - before.plannedLoad,
      ),
    );
  }

  void _recordAudit({
    required String actor,
    required String action,
    required String target,
    required String summary,
    String? diffDetail,
  }) {
    auditLogs.insert(
      0,
      AuditLogEntry(
        id: 'aud_local_${_nextAuditId++}',
        timestamp: DateTime.now(),
        actor: actor,
        action: action,
        target: target,
        status: '本地已记录',
        summary: summary,
        diffDetail: diffDetail,
      ),
    );
  }

  static Map<IntensityZone, int> _aggregateZones(List<DayCellData> days) {
    final map = <IntensityZone, int>{
      for (final z in IntensityZone.values) z: 0,
    };
    for (final day in days) {
      for (final act in day.activities) {
        act.zoneSeconds.forEach((z, secs) {
          map[z] = (map[z] ?? 0) + secs;
        });
      }
    }
    return map;
  }

  static Map<IntensityZone, int> _shiftZones(
    Map<IntensityZone, int> source,
    double factor,
  ) {
    final result = <IntensityZone, int>{};
    source.forEach((zone, secs) {
      final adjusted = zone.index >= 3
          ? (secs * factor).round()
          : (secs / factor).round();
      result[zone] = math.max(0, adjusted);
    });
    return result;
  }
}
