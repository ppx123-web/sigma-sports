import 'dart:convert';
import 'dart:io';

import 'package:sports_sigma_app/training.dart';

import '../core/core.dart';
import '../core/records.dart';

abstract interface class EnduranceProfile {
  SportType get type;
  String get label;
  String get instructions;
}

const reviewSections = {
  'assessment': '训练判断',
  'evidence': '分段与强度',
  'adjustment': '技术与改进',
  'next': '下次训练',
};
Json sessionEvidence(ActivitySummary a, ActivityDetail? detail) {
  final intervals = detail?.intervals ?? const <ActivityInterval>[];
  return {
    'distance_km': ifPositive(a.distanceKm),
    'duration_seconds': a.durationSeconds,
    if (a.hasTrainingLoad) 'training_load': a.trainingLoad,
    'calories_kcal': ?a.caloriesKcal,
    'avg_hr': ?a.avgHr,
    if (a.sport == SportType.running) 'avg_pace_sec_per_km': ?a.avgPaceSecPerKm,
    if (a.sport == SportType.cycling) ...{
      'avg_power_w': ?a.avgPowerW,
      'avg_cadence_rpm': ?a.avgCadence,
      if (a.durationSeconds > 0 && a.distanceKm > 0)
        'speed_kmh': a.distanceKm * 3600 / a.durationSeconds,
      if (detail != null)
        'power_zone_seconds': {
          for (final z in detail.powerZones.entries) z.key.code: z.value,
        },
    },
    'elevation_gain_m': ?a.elevationGainM,
    'decoupling_pct': ?a.decouplingPct,
    'rpe': ?a.rpe,
    'notes': a.notes,
    'source': TrainingLog.local(a)
        ? 'manual'
        : detail?.fitSplits == null
        ? 'intervals.icu'
        : 'original_fit',
    'lap_count': intervals.length,
    'first_laps': [for (final lap in intervals.take(80)) lap.toJson()],
    if (detail != null)
      'hr_zone_seconds': {
        for (final z in detail.hrZones.entries) z.key.code: z.value,
      },
  };
}

double? ifPositive(double value) => value > 0 ? value : null;

Map<String, String> parseReview(String result) {
  try {
    final row = jsonDecode(result) as Json;
    final sections = {
      for (final key in reviewSections.keys) key: (row[key] as String).trim(),
    };
    if (sections.values.any((s) => s.isEmpty)) throw const FormatException();
    return sections;
  } catch (_) {
    throw const Problem('模型未返回完整的四项分析，未写入报告');
  }
}

/// Reports are immutable snapshots scoped by source account and training ID.
class EnduranceAgent {
  EnduranceAgent(
    this.log,
    this.sigma,
    this.module, {
    this.request = requestAnalysis,
  });
  final Future<String> Function(int, String, String, Json) request;
  final EnduranceProfile module;
  final TrainingLog log;
  final AppController sigma;
  Directory get folder =>
      Directory('${log.sportDir(module.type).path}/reports');

  Future<List<Json>> history({String? id}) async {
    final reports = <Json>[];
    if (!await folder.exists()) return reports;
    await for (final file in folder.list(followLinks: false)) {
      if (file is! File || !file.path.endsWith('.json')) continue;
      try {
        final row = jsonDecode(await file.readAsString()) as Json;
        if (row['account'] != null &&
            row['account'] != sigma.connectedAthleteId) {
          continue;
        }
        if (id != null && row['id'] != id) continue;
        reports.add(row);
      } catch (_) {
        continue;
      }
    }
    return reports..sort((a, b) => b['created'].compareTo(a['created']));
  }

  Future<Json> analyze(
    ActivitySummary workout,
    int provider,
    String model,
  ) async {
    if (workout.sport != module.type) throw const Problem('运动类型不一致');
    final local = TrainingLog.local(workout);
    final revision = sigma.accountRevision;
    final account = local ? null : sigma.connectedAthleteId;
    if (!local && account == null) {
      throw const Problem('请先连接对应的 Intervals.icu 账户');
    }
    ActivityDetail? detail;
    if (!local) {
      try {
        detail = await sigma.sportsRepository.fetchActivityDetail(
          workout.id,
          includeStreams: false,
          includeIntervals: true,
        );
      } catch (_) {
        throw const Problem('训练明细读取失败，未发起模型请求。请检查连接。');
      }
      if (revision != sigma.accountRevision) {
        throw const Problem('账户已切换，请重新选择训练');
      }
    }
    final data = sessionEvidence(detail?.summary ?? workout, detail);
    final sections = parseReview(
      await request(provider, model, module.instructions, data),
    );
    final now = DateTime.now();
    final report = <String, dynamic>{
      'id': workout.id,
      'sport': module.type.name,
      'account': account,
      'title': workout.title,
      'date': workout.date,
      'model': model,
      'created': now.toIso8601String(),
      'sections': sections,
      'evidence': data,
    };
    await TrainingLog.write(
      File('${folder.path}/${now.microsecondsSinceEpoch}.json'),
      report,
    );
    return report;
  }
}
