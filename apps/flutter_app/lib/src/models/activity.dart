import 'enums.dart';

class ActivityHistory {
  const ActivityHistory({
    required this.activities,
    required this.coveredDays,
    this.unavailableActivityCount = 0,
  });

  final List<ActivitySummary> activities;
  final int coveredDays;
  final int unavailableActivityCount;
}

/// Compact activity record displayed on the Weekly Dashboard and lists.
class ActivitySummary {
  const ActivitySummary({
    required this.id,
    required this.date,
    required this.title,
    required this.sport,
    required this.durationSeconds,
    required this.distanceKm,
    required this.trainingLoad,
    this.hasTrainingLoad = true,
    required this.primaryZone,
    this.caloriesKcal,
    this.elevationGainM,
    this.workJoules,
    this.avgHr,
    this.avgPowerW,
    this.avgCadence,
    this.avgPaceSecPerKm,
    this.decouplingPct,
    this.rpe,
    this.feel,
    this.tags = const <String>[],
    this.notes = '',
    this.zoneSeconds = const <IntensityZone, int>{},
    this.intervalsUrl,
  });

  final String id;

  /// ISO date string `YYYY-MM-DD`.
  final String date;
  final String title;
  final SportType sport;
  final int durationSeconds;
  final double distanceKm;
  final int trainingLoad;
  final bool hasTrainingLoad;
  final IntensityZone primaryZone;
  final int? caloriesKcal;
  final double? elevationGainM;
  final int? workJoules;
  final int? avgHr;
  final int? avgPowerW;
  final int? avgCadence;
  final int? avgPaceSecPerKm;
  final double? decouplingPct;

  /// Perceived exertion (1..10).
  final int? rpe;

  /// Subjective feel (1 = Weak .. 5 = Strong).
  final int? feel;
  final List<String> tags;
  final String notes;
  final Map<IntensityZone, int> zoneSeconds;
  final String? intervalsUrl;

  String get externalUrl =>
      intervalsUrl ?? 'https://intervals.icu/activities/$id';

  ActivitySummary copyWith({
    String? title,
    String? notes,
    int? rpe,
    int? feel,
    List<String>? tags,
    int? trainingLoad,
  }) {
    return ActivitySummary(
      id: id,
      date: date,
      title: title ?? this.title,
      sport: sport,
      durationSeconds: durationSeconds,
      distanceKm: distanceKm,
      trainingLoad: trainingLoad ?? this.trainingLoad,
      hasTrainingLoad: trainingLoad != null || hasTrainingLoad,
      primaryZone: primaryZone,
      caloriesKcal: caloriesKcal,
      elevationGainM: elevationGainM,
      workJoules: workJoules,
      avgHr: avgHr,
      avgPowerW: avgPowerW,
      avgCadence: avgCadence,
      avgPaceSecPerKm: avgPaceSecPerKm,
      decouplingPct: decouplingPct,
      rpe: rpe ?? this.rpe,
      feel: feel ?? this.feel,
      tags: tags ?? this.tags,
      notes: notes ?? this.notes,
      zoneSeconds: zoneSeconds,
      intervalsUrl: intervalsUrl,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'date': date,
    'title': title,
    'sport': sport.name,
    'duration_seconds': durationSeconds,
    'distance_km': distanceKm,
    if (hasTrainingLoad) 'training_load': trainingLoad,
    'primary_zone': primaryZone.code,
    'calories_kcal': ?caloriesKcal,
    'elevation_gain_m': ?elevationGainM,
    'work_joules': ?workJoules,
    if (avgHr != null) 'avg_hr': avgHr,
    'avg_cadence': ?avgCadence,
    if (avgPowerW != null) 'avg_power_w': avgPowerW,
    if (avgPaceSecPerKm != null) 'avg_pace_sec_per_km': avgPaceSecPerKm,
    if (decouplingPct != null) 'decoupling_pct': decouplingPct,
    if (rpe != null) 'rpe': rpe,
    if (feel != null) 'feel': feel,
    'tags': tags,
    'notes': notes,
    'intervals_url': externalUrl,
  };

  factory ActivitySummary.fromJson(Map<String, dynamic> json) {
    final primaryCode =
        (json['primary_zone'] as String?)?.toUpperCase() ?? 'Z2';
    final primaryZone = IntensityZone.values.firstWhere(
      (z) => z.code == primaryCode,
      orElse: () => IntensityZone.z2,
    );
    final rawZones = json['zone_seconds'] as Map<String, dynamic>?;
    final zoneMap = <IntensityZone, int>{};
    if (rawZones != null) {
      for (final z in IntensityZone.values) {
        final v = rawZones[z.code] ?? rawZones[z.name];
        if (v is num) zoneMap[z] = v.toInt();
      }
    }
    return ActivitySummary(
      id: json['id'].toString(),
      date: json['date'] as String,
      title: json['title'] as String? ?? '训练活动',
      sport: SportType.fromWire(json['sport'] as String?),
      durationSeconds: (json['duration_seconds'] as num?)?.toInt() ?? 0,
      distanceKm: (json['distance_km'] as num?)?.toDouble() ?? 0,
      trainingLoad: (json['training_load'] as num?)?.toInt() ?? 0,
      hasTrainingLoad: json['training_load'] != null,
      primaryZone: primaryZone,
      caloriesKcal: (json['calories_kcal'] as num?)?.toInt(),
      elevationGainM: (json['elevation_gain_m'] as num?)?.toDouble(),
      workJoules: (json['work_joules'] as num?)?.toInt(),
      avgHr: (json['avg_hr'] as num?)?.toInt(),
      avgCadence: (json['avg_cadence'] as num?)?.toInt(),
      avgPowerW: (json['avg_power_w'] as num?)?.toInt(),
      avgPaceSecPerKm: (json['avg_pace_sec_per_km'] as num?)?.toInt(),
      decouplingPct: (json['decoupling_pct'] as num?)?.toDouble(),
      rpe: (json['rpe'] as num?)?.toInt(),
      feel: (json['feel'] as num?)?.toInt(),
      tags: (json['tags'] as List<dynamic>? ?? const <dynamic>[])
          .map((e) => e.toString())
          .toList(),
      notes: json['notes'] as String? ?? '',
      zoneSeconds: zoneMap,
      intervalsUrl: json['intervals_url'] as String?,
    );
  }
}

/// Patch payload for `PATCH /api/v1/activities/{id}`.
class ActivityUpdatePatch {
  const ActivityUpdatePatch({
    this.title,
    this.notes,
    this.rpe,
    this.feel,
    this.tags,
  });

  final String? title;
  final String? notes;
  final int? rpe;
  final int? feel;
  final List<String>? tags;

  Map<String, dynamic> toJson() => <String, dynamic>{
    if (title != null) 'title': title,
    if (notes != null) 'notes': notes,
    if (rpe != null) 'rpe': rpe,
    if (feel != null) 'feel': feel,
    if (tags != null) 'tags': tags,
  };
}

class ActivityInterval {
  const ActivityInterval({
    required this.index,
    required this.label,
    required this.durationSeconds,
    required this.zone,
    this.distanceMeters,
    this.sourceType,
    this.sourceGroup,
    this.startElapsedSeconds,
    this.endElapsedSeconds,
    this.timerSeconds,
    this.elapsedSeconds,
    this.pauseBeforeSeconds,
    this.lapTrigger,
    this.workoutStepIndex,
    this.avgPowerW,
    this.avgHr,
    this.maxHr,
    this.avgPaceSecPerKm,
    this.avgCadence,
  });

  final int index;
  final String label;
  final int durationSeconds;
  final IntensityZone? zone;
  final double? distanceMeters;
  final String? sourceType;
  final String? sourceGroup;
  final int? startElapsedSeconds;
  final int? endElapsedSeconds;
  final double? timerSeconds;
  final double? elapsedSeconds;
  final int? pauseBeforeSeconds;
  final String? lapTrigger;
  final int? workoutStepIndex;
  final int? avgPowerW;
  final int? avgHr;
  final int? maxHr;
  final int? avgPaceSecPerKm;
  final int? avgCadence;

  factory ActivityInterval.fromJson(Map<String, dynamic> json) {
    final code = (json['zone'] as String?)?.toUpperCase();
    return ActivityInterval(
      index: (json['index'] as num?)?.toInt() ?? 1,
      label: json['label'] as String? ?? 'Split',
      durationSeconds: (json['duration_seconds'] as num?)?.toInt() ?? 0,
      zone: IntensityZone.values.where((z) => z.code == code).firstOrNull,
      distanceMeters: (json['distance_m'] as num?)?.toDouble(),
      sourceType: json['source_type'] as String?,
      sourceGroup: json['source_group'] as String?,
      startElapsedSeconds: (json['start_elapsed_seconds'] as num?)?.toInt(),
      endElapsedSeconds: (json['end_elapsed_seconds'] as num?)?.toInt(),
      timerSeconds: (json['timer_seconds'] as num?)?.toDouble(),
      elapsedSeconds: (json['elapsed_seconds'] as num?)?.toDouble(),
      pauseBeforeSeconds: (json['pause_before_seconds'] as num?)?.toInt(),
      lapTrigger: json['lap_trigger'] as String?,
      workoutStepIndex: (json['workout_step_index'] as num?)?.toInt(),
      avgPowerW: (json['avg_power_w'] as num?)?.toInt(),
      avgHr: (json['avg_hr'] as num?)?.toInt(),
      maxHr: (json['max_hr'] as num?)?.toInt(),
      avgPaceSecPerKm: (json['avg_pace_sec_per_km'] as num?)?.toInt(),
      avgCadence: (json['avg_cadence'] as num?)?.toInt(),
    );
  }

  Map<String, Object?> toJson() => {
    'index': index,
    'label': label,
    'duration_seconds': durationSeconds,
    'zone': ?zone?.code,
    'distance_m': ?distanceMeters,
    'source_type': ?sourceType,
    'source_group': ?sourceGroup,
    'start_elapsed_seconds': ?startElapsedSeconds,
    'end_elapsed_seconds': ?endElapsedSeconds,
    'timer_seconds': ?timerSeconds,
    'elapsed_seconds': ?elapsedSeconds,
    'pause_before_seconds': ?pauseBeforeSeconds,
    'lap_trigger': ?lapTrigger,
    'workout_step_index': ?workoutStepIndex,
    'avg_power_w': ?avgPowerW,
    'avg_hr': ?avgHr,
    'max_hr': ?maxHr,
    'avg_pace_sec_per_km': ?avgPaceSecPerKm,
    'avg_cadence': ?avgCadence,
  };
}

typedef FitTimerPause = ({int startSeconds, int endSeconds});

class FitActivitySplits {
  const FitActivitySplits({
    required this.laps,
    required this.pauses,
    this.elapsedSeconds,
    this.timerSeconds,
  });

  final List<ActivityInterval> laps;
  final List<FitTimerPause> pauses;
  final double? elapsedSeconds;
  final double? timerSeconds;

  factory FitActivitySplits.fromJson(Map<String, dynamic> json) =>
      FitActivitySplits(
        laps: (json['laps'] as List)
            .cast<Map<String, dynamic>>()
            .map(ActivityInterval.fromJson)
            .toList(),
        pauses: [
          for (final row
              in (json['pauses'] as List).cast<Map<String, dynamic>>())
            (
              startSeconds: row['start_seconds'] as int,
              endSeconds: row['end_seconds'] as int,
            ),
        ],
        elapsedSeconds: (json['elapsed_seconds'] as num?)?.toDouble(),
        timerSeconds: (json['timer_seconds'] as num?)?.toDouble(),
      );

  Map<String, Object?> toJson() => {
    'laps': laps.map((lap) => lap.toJson()).toList(),
    'pauses': [
      for (final pause in pauses)
        {'start_seconds': pause.startSeconds, 'end_seconds': pause.endSeconds},
    ],
    'elapsed_seconds': ?elapsedSeconds,
    'timer_seconds': ?timerSeconds,
  };
}

class ActivityStreamPoint {
  const ActivityStreamPoint({
    required this.elapsedSeconds,
    this.powerW,
    this.heartRate,
    this.paceSecPerKm,
    this.cadence,
    this.altitudeM,
  });

  final int elapsedSeconds;
  final double? powerW;
  final double? heartRate;
  final double? paceSecPerKm;
  final double? cadence;
  final double? altitudeM;

  factory ActivityStreamPoint.fromJson(Map<String, dynamic> json) {
    return ActivityStreamPoint(
      elapsedSeconds: (json['elapsed_seconds'] as num?)?.toInt() ?? 0,
      powerW: (json['power_w'] as num?)?.toDouble(),
      heartRate: (json['heart_rate'] as num?)?.toDouble(),
      paceSecPerKm: (json['pace_sec_per_km'] as num?)?.toDouble(),
      cadence: (json['cadence'] as num?)?.toDouble(),
      altitudeM: (json['altitude_m'] as num?)?.toDouble(),
    );
  }
}

class ActivityDetail {
  const ActivityDetail({
    required this.summary,
    required this.intervals,
    required this.streams,
    required this.hrZones,
    required this.powerZones,
    required this.paceZones,
    this.fitSplits,
  });

  final ActivitySummary summary;
  final List<ActivityInterval> intervals;
  final List<ActivityStreamPoint> streams;
  final Map<IntensityZone, int> hrZones;
  final Map<IntensityZone, int> powerZones;
  final Map<IntensityZone, int> paceZones;
  final FitActivitySplits? fitSplits;

  ActivityDetail copyWith({ActivitySummary? summary}) {
    return ActivityDetail(
      summary: summary ?? this.summary,
      intervals: intervals,
      streams: streams,
      hrZones: hrZones,
      powerZones: powerZones,
      paceZones: paceZones,
      fitSplits: fitSplits,
    );
  }
}
