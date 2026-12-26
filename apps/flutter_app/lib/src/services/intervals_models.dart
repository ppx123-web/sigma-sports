import 'dart:math' as math;

import '../models/activity.dart';
import '../models/calendar_event.dart';
import '../models/enums.dart';
import '../models/trends.dart';
import '../models/wellness.dart';
import '../utils/formatters.dart';

/// Converts native Intervals.icu data and units to the app's display models.
abstract final class IntervalsModels {
  static ActivitySummary activity(Map<String, dynamic> source) {
    final sport = _sport(source['type']);
    final zones = switch (sport) {
      SportType.cycling => [
        powerZones(source),
        heartRateZones(source),
        paceZones(source),
      ],
      SportType.running || SportType.swimming => [
        paceZones(source),
        heartRateZones(source),
        powerZones(source),
      ],
      _ => [heartRateZones(source), powerZones(source), paceZones(source)],
    }.firstWhere((zones) => zones.isNotEmpty, orElse: () => {});
    final id = _id(source['id']);
    final distanceMeters =
        _number(source['distance']) ?? _number(source['icu_distance']) ?? 0;
    final duration =
        _int(source['moving_time']) ?? _int(source['elapsed_time']) ?? 0;
    final speed =
        _number(source['average_speed']) ??
        (duration > 0 ? distanceMeters / duration : null);
    return ActivitySummary(
      id: id,
      date: _date(source['start_date_local'] ?? source['start_date']),
      title: _text(source['name']) ?? sport.labelZh,
      sport: sport,
      durationSeconds: duration,
      distanceKm: distanceMeters / 1000,
      trainingLoad: _int(source['icu_training_load']) ?? 0,
      hasTrainingLoad: _int(source['icu_training_load']) != null,
      primaryZone: _primaryZone(zones),
      caloriesKcal: _nonNegative(source['calories'])?.round(),
      elevationGainM: _nonNegative(source['total_elevation_gain']),
      workJoules: _nonNegative(source['icu_joules'])?.round(),
      avgHr: _int(source['average_heartrate']),
      avgPowerW: _int(source['icu_average_watts'] ?? source['average_watts']),
      avgCadence: _int(source['average_cadence']),
      avgPaceSecPerKm: _pace(speed)?.round(),
      decouplingPct: _number(source['decoupling']),
      rpe: _int(source['icu_rpe']),
      feel: _feel(source['feel']),
      tags: switch (source['tags']) {
        final List<dynamic> tags => tags.whereType<String>().toList(),
        _ => [],
      },
      notes: _text(source['description']) ?? '',
      zoneSeconds: zones,
      intervalsUrl: Uri.https('intervals.icu', '/activities/$id').toString(),
    );
  }

  static WellnessEntry wellness(Map<String, dynamic> source) {
    final sleep = _number(source['sleepSecs']);
    final updated = _text(source['updated']);
    return WellnessEntry(
      date: _date(source['id']),
      weightKg: _number(source['weight']),
      restingHr: _int(source['restingHR']),
      hrvMs: _number(source['hrv']),
      sleepHours: sleep == null ? null : sleep / 3600,
      soreness: _int(source['soreness']),
      fatigue: _int(source['fatigue']),
      notes: _text(source['comments']),
      updatedAt: updated == null ? null : DateTime.tryParse(updated),
    );
  }

  static CalendarEvent event(Map<String, dynamic> source) {
    final description = _text(source['description']) ?? '';
    final category = _text(source['category']) ?? '';
    final type = switch (category) {
      'WORKOUT' => CalendarEventType.plannedWorkout,
      'RACE_A' || 'RACE_B' || 'RACE_C' => CalendarEventType.race,
      _ => CalendarEventType.note,
    };
    return CalendarEvent(
      id: _id(source['id']),
      date: _date(source['start_date_local']),
      type: type,
      title: _text(source['name']) ?? type.labelZh,
      sport: _sport(source['type']),
      plannedDurationSeconds:
          _int(source['moving_time']) ?? _int(source['time_target']) ?? 0,
      plannedLoad:
          _int(source['icu_training_load']) ?? _int(source['load_target']) ?? 0,
      targetZone: _workoutZone(description) ?? IntensityZone.z2,
      description: description,
    );
  }

  static ActivityDetail activityDetail(
    Map<String, dynamic> source,
    List<Map<String, dynamic>> streams, {
    FitActivitySplits? fitSplits,
  }) {
    final intervals = (source['icu_intervals'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .toList();
    return ActivityDetail(
      summary: activity(source),
      intervals:
          fitSplits?.laps ??
          [
            for (var i = 0; i < intervals.length; i++)
              _interval(intervals[i], i + 1),
          ],
      streams: _streamPoints(streams),
      hrZones: heartRateZones(source),
      powerZones: powerZones(source),
      paceZones: paceZones(source),
      fitSplits: fitSplits,
    );
  }

  static Map<IntensityZone, int> heartRateZones(Map<String, dynamic> source) =>
      _zones(source['icu_hr_zone_times']);

  static Map<IntensityZone, int> powerZones(Map<String, dynamic> source) =>
      _zones(source['icu_zone_times']);

  static Map<IntensityZone, int> paceZones(Map<String, dynamic> source) =>
      _zones(source['pace_zone_times']);

  static Map<String, dynamic> activityPatch(ActivityUpdatePatch patch) => {
    'name': ?patch.title,
    'description': ?patch.notes,
    'icu_rpe': ?patch.rpe,
    'feel': ?_feel(patch.feel),
    'tags': ?patch.tags,
  };

  static Map<String, dynamic> wellnessPatch(WellnessEntry entry) => {
    'weight': ?entry.weightKg,
    'restingHR': ?entry.restingHr,
    'hrv': ?entry.hrvMs,
    if (entry.sleepHours case final hours?) 'sleepSecs': (hours * 3600).round(),
    'soreness': ?entry.soreness,
    'fatigue': ?entry.fatigue,
    'comments': ?entry.notes,
  };

  /// Creates native simple workout steps when editing a one-step plan, and
  /// retains the upstream plan structure and priority when other fields change.
  static Map<String, dynamic> eventPayload(
    CalendarEvent value, {
    Map<String, dynamic>? previous,
  }) {
    final before = previous == null ? null : event(previous);
    var description = value.description;
    final isWorkout = value.type == CalendarEventType.plannedWorkout;
    final durationChanged =
        before?.plannedDurationSeconds != value.plannedDurationSeconds;
    final zoneChanged = before?.targetZone != value.targetZone;
    final sportChanged = before?.sport != value.sport;
    if (isWorkout && value.plannedDurationSeconds > 0) {
      final simple = _simpleStep.hasMatch(description.trim());
      if ((description.trim().isEmpty &&
              (before == null ||
                  durationChanged ||
                  zoneChanged ||
                  before.type != value.type)) ||
          (simple &&
              before?.description == description &&
              (durationChanged || zoneChanged || sportChanged))) {
        description = _workoutStep(value);
      } else if (before?.description == description &&
          zoneChanged &&
          description.trim().isNotEmpty) {
        throw const FormatException('请在训练内容中修改结构化课表的目标区间。');
      }
    }

    final category = switch (value.type) {
      CalendarEventType.plannedWorkout => 'WORKOUT',
      CalendarEventType.note => 'NOTE',
      CalendarEventType.race => 'RACE_C',
    };
    final dateChanged = before?.date != value.date;
    final updateEnd =
        before != null && previous?['end_date_local'] is String && dateChanged;
    return {
      if (dateChanged) 'start_date_local': '${value.date}T00:00:00',
      if (updateEnd)
        'end_date_local': _moveEndDate(
          previous!['end_date_local'] as String,
          from: before.date,
          to: value.date,
        ),
      if (before?.type != value.type) 'category': category,
      if (sportChanged && value.type != CalendarEventType.note)
        'type': _sportName(value.sport),
      if (before?.title != value.title) 'name': value.title,
      if (before?.description != description) 'description': description,
      if (value.type != CalendarEventType.note && durationChanged)
        'moving_time': value.plannedDurationSeconds,
      if (value.type != CalendarEventType.note &&
          before?.plannedLoad != value.plannedLoad)
        'icu_training_load': value.plannedLoad,
    };
  }

  static Map<int, CapabilityCurves> capabilityCurves({
    required Map<String, dynamic> power,
    required Map<String, dynamic> heartRate,
    required Map<String, dynamic> pace,
  }) => {
    for (final duration in {42: '42d', 90: '90d', 365: '1y'}.entries)
      duration.key: CapabilityCurves(
        windowDays: duration.key,
        powerCurve: _durationCurve(power, duration.value),
        hrCurve: _durationCurve(heartRate, duration.value),
        paceCurve: _paceCurve(pace, duration.value),
      ),
  };

  static ActivityInterval _interval(Map<String, dynamic> source, int index) {
    final zone = _zone(source['zone']) ?? IntensityZone.z1;
    final type = _text(source['type']);
    final duration =
        _int(source['moving_time']) ?? _int(source['elapsed_time']) ?? 0;
    final distance = _nonNegative(source['distance']);
    final measuredPace = _pace(_number(source['average_speed']));
    final pace = switch (distance) {
      0 => null,
      final meters? when duration > 0 =>
        measuredPace ?? _pace(meters / duration),
      _ => measuredPace,
    };
    return ActivityInterval(
      index: index,
      label:
          _text(source['label']) ??
          switch (type) {
            'RECOVERY' => '恢复段',
            'WARMUP' => '热身段',
            'COOLDOWN' => '冷身段',
            _ => '分段',
          },
      durationSeconds: duration,
      zone: zone,
      distanceMeters: distance,
      sourceType: type,
      sourceGroup: _text(source['group_id']),
      startElapsedSeconds: _int(source['start_time']),
      endElapsedSeconds: _int(source['end_time']),
      avgPowerW: _int(source['average_watts']),
      avgHr: _int(source['average_heartrate']),
      maxHr: _int(source['max_heartrate']),
      avgPaceSecPerKm: pace?.round(),
      avgCadence: _int(source['average_cadence']),
    );
  }

  static List<ActivityStreamPoint> _streamPoints(
    List<Map<String, dynamic>> streams,
  ) {
    final byType = <Object?, List<dynamic>>{
      for (final stream in streams)
        if (stream['data'] case final List<dynamic> data) stream['type']: data,
    };
    final time = byType['time'];
    if (time == null || time.isEmpty) return [];
    final power =
        byType['fixed_watts'] ?? byType['watts'] ?? byType['raw_watts'];
    final speed = byType['velocity_smooth'] ?? byType['velocity'];
    final count = math.min(time.length, 1000);
    final points = <ActivityStreamPoint>[];
    for (int i = 0; i < count; i++) {
      final index = count == 1
          ? 0
          : (i * (time.length - 1) / (count - 1)).round();
      final elapsed = _int(time[index]);
      if (elapsed == null || elapsed < 0) continue;
      points.add(
        ActivityStreamPoint(
          elapsedSeconds: elapsed,
          powerW: _at(power, index),
          heartRate: _at(byType['heartrate'], index),
          paceSecPerKm: _pace(_at(speed, index)),
          cadence: _at(byType['cadence'], index),
          altitudeM: _at(byType['altitude'], index),
        ),
      );
    }
    return points;
  }

  static List<CurvePoint> _durationCurve(
    Map<String, dynamic> payload,
    String id,
  ) {
    final curve = _curve(payload, id);
    final durations = curve?['secs'] as List<dynamic>? ?? const [];
    final values = curve?['values'] as List<dynamic>? ?? const [];
    const standard = {5, 15, 30, 60, 120, 300, 600, 1200, 1800, 3600};
    final points = <CurvePoint>[];
    for (int i = 0; i < math.min(durations.length, values.length); i++) {
      final seconds = _int(durations[i]);
      final value = _number(values[i]);
      if (seconds == null ||
          !standard.contains(seconds) ||
          value == null ||
          value <= 0) {
        continue;
      }
      points.add(
        CurvePoint(
          durationSeconds: seconds,
          label: seconds < 60
              ? '${seconds}s'
              : SigmaFormatters.duration(seconds, compact: true),
          value: value,
        ),
      );
    }
    return points;
  }

  static List<CurvePoint> _paceCurve(Map<String, dynamic> payload, String id) {
    final curve = _curve(payload, id);
    final distances = curve?['distance'] as List<dynamic>? ?? const [];
    final values = curve?['values'] as List<dynamic>? ?? const [];
    const landmarks = {
      400: '400 m',
      1000: '1 km',
      1609: '1 mi',
      5000: '5 km',
      10000: '10 km',
      21097: '半马',
      42195: '全马',
    };
    final points = <CurvePoint>[];
    for (int i = 0; i < math.min(distances.length, values.length); i++) {
      final distance = _number(distances[i]);
      final seconds = _number(values[i]);
      final label = distance == null ? null : landmarks[distance.floor()];
      if (distance == null ||
          seconds == null ||
          seconds <= 0 ||
          label == null) {
        continue;
      }
      points.add(
        CurvePoint(
          durationSeconds: seconds.round(),
          label: label,
          value: seconds * 1000 / distance,
        ),
      );
    }
    return points;
  }

  static Map<String, dynamic>? _curve(Map<String, dynamic> payload, String id) {
    final curves = payload['list'];
    if (curves is! List<dynamic>) return null;
    for (final curve in curves.whereType<Map<String, dynamic>>()) {
      if (curve['id'] == id) return curve;
    }
    return null;
  }

  static Map<IntensityZone, int> _zones(Object? values) {
    if (values is! List<dynamic>) return {};
    final zones = <IntensityZone, int>{};
    for (var i = 0; i < values.length; i++) {
      final value = values[i];
      final zone = value is Map<String, dynamic>
          ? _zone(value['id'])
          : _zone(i + 1);
      final seconds = _int(
        value is Map<String, dynamic> ? value['secs'] : value,
      );
      if (zone != null && seconds != null && seconds > 0) {
        zones.update(zone, (old) => old + seconds, ifAbsent: () => seconds);
      }
    }
    return zones;
  }

  static IntensityZone _primaryZone(Map<IntensityZone, int> zones) {
    if (zones.isEmpty) return IntensityZone.z1;
    return zones.entries.reduce((a, b) => a.value >= b.value ? a : b).key;
  }

  static IntensityZone? _zone(Object? value) {
    final code = value is int ? 'Z$value' : value?.toString().toUpperCase();
    for (final zone in IntensityZone.values) {
      if (zone.code == code) return zone;
    }
    return null;
  }

  static IntensityZone? _workoutZone(String description) {
    final zones = RegExp(
      r'^\s*-.*\b(Z[1-7])\b',
      multiLine: true,
    ).allMatches(description).map((match) => match.group(1)).toSet();
    return zones.length == 1 ? _zone(zones.single) : null;
  }

  static final _simpleStep = RegExp(
    r'^- \d+[ms] (?:HR |Pace )?Z[1-7](?: HR| Pace)?$',
  );

  static String _workoutStep(CalendarEvent value) {
    final duration = value.plannedDurationSeconds;
    final length = duration % 60 == 0 ? '${duration ~/ 60}m' : '${duration}s';
    final target = switch (value.sport) {
      SportType.cycling => '',
      SportType.running => ' Pace',
      _ => ' HR',
    };
    return '- $length ${value.targetZone.code}$target';
  }

  static SportType _sport(Object? value) => switch (_text(value)) {
    'GravelRide' ||
    'MountainBikeRide' ||
    'EMountainBikeRide' ||
    'EBikeRide' ||
    'TrackRide' ||
    'Handcycle' ||
    'Velomobile' ||
    'Cyclocross' => SportType.cycling,
    'VirtualRun' => SportType.running,
    'OpenWaterSwim' => SportType.swimming,
    _ => SportType.fromWire(_text(value)),
  };

  static String _sportName(SportType value) => switch (value) {
    SportType.cycling => 'Ride',
    SportType.running => 'Run',
    SportType.strength => 'WeightTraining',
    SportType.swimming => 'Swim',
    SportType.badminton => 'Badminton',
    SportType.other => 'Workout',
  };

  static String _moveEndDate(
    String end, {
    required String from,
    required String to,
  }) {
    final shift = DateTime.parse('${to}T00:00:00Z')
        .difference(DateTime.parse('${from}T00:00:00Z'));
    final newDate = DateTime.parse('${_date(end)}T00:00:00Z').add(shift);
    return '${SigmaFormatters.formatIsoDate(newDate)}T00:00:00';
  }

  static String _id(Object? value) {
    if ((value is String && value.isNotEmpty) || (value is int && value > 0)) {
      return value.toString();
    }
    throw const FormatException('Intervals.icu 记录缺少 ID。');
  }

  static final _isoDate = RegExp(r'^\d{4}-\d{2}-\d{2}');

  static String _date(Object? value) {
    if (value is String && _isoDate.hasMatch(value)) {
      return value.substring(0, 10);
    }
    throw const FormatException('Intervals.icu 记录缺少有效日期。');
  }

  static String? _text(Object? value) => value is String ? value : null;

  static double? _number(Object? value) =>
      value is num && value.isFinite ? value.toDouble() : null;

  static double? _nonNegative(Object? value) {
    final number = _number(value);
    return number != null && number >= 0 && number.isFinite ? number : null;
  }

  static int? _int(Object? value) => _number(value)?.round();

  static double? _at(List<dynamic>? stream, int index) =>
      stream != null && index < stream.length ? _number(stream[index]) : null;

  static double? _pace(double? speedMetersPerSecond) =>
      speedMetersPerSecond != null && speedMetersPerSecond > 0
      ? 1000 / speedMetersPerSecond
      : null;

  // Intervals.icu uses 1 for strong and 5 for weak. The app does the reverse.
  static int? _feel(Object? value) {
    final score = _int(value);
    return score != null && score >= 1 && score <= 5 ? 6 - score : null;
  }
}
