part of 'deepseek_agent_repository.dart';

const _reviewToolName = 'submit_training_review';
const _changeToolName = 'propose_training_change';

const _reviewTool = {
  'type': 'function',
  'function': {
    'name': _reviewToolName,
    'description': '展示训练复盘卡片和可点击的数据来源。',
    'parameters': {
      'type': 'object',
      'properties': {
        'insights': {
          'type': 'array',
          'maxItems': 3,
          'items': {
            'type': 'object',
            'properties': {
              'category': {
                'type': 'string',
                'enum': ['highlight', 'fatigue', 'recommendation'],
              },
              'headline': {'type': 'string'},
              'body': {'type': 'string'},
              'reference_ids': {
                'type': 'array',
                'items': {'type': 'string'},
                'description': '仅填写上下文中用作结论来源的 week_start、date 或 activity_id。',
              },
            },
            'required': ['category', 'headline', 'body'],
          },
        },
      },
      'required': ['insights'],
    },
  },
};

const _changeTool = {
  'type': 'function',
  'function': {
    'name': _changeToolName,
    'description':
        '仅在用户明确要求保存或修改训练记录时使用。'
        '提交一项追加活动笔记或调整课表的提案，等待人工批准。',
    'parameters': {
      'type': 'object',
      'properties': {
        'activity_notes': {
          'type': 'object',
          'properties': {
            'activity_id': {'type': 'string'},
            'notes': {'type': 'string', 'description': '追加至现有笔记的摘要。'},
          },
          'required': ['activity_id', 'notes'],
        },
        'plan_update': {
          'type': 'object',
          'properties': {
            'event_id': {'type': 'string'},
            'title': {'type': 'string'},
            'duration_min': {'type': 'integer', 'minimum': 1},
            'planned_load': {'type': 'integer', 'minimum': 0},
            'target_zone': {
              'type': 'string',
              'enum': ['Z1', 'Z2', 'Z3', 'Z4', 'Z5', 'Z6', 'Z7'],
            },
          },
          'required': ['event_id'],
        },
      },
    },
  },
};

class _TrainingContext {
  final records = <Map<String, Object?>>[];
  final references = <String, AgentReferenceBadge>{};
  final _activities = <String, ActivitySummary>{};
  final _plans = <String, CalendarEvent>{};

  List<Map<String, Object?>> get selectedTargets => [
    for (final record in records)
      switch (record['type']) {
        'day' => {
          'type': 'day',
          'date': record['date'],
          'load': record['load'],
        },
        'activity' => {
          'type': 'activity',
          'activity_id': record['activity_id'],
          'title': record['title'],
          'date': record['date'],
          'training_load': record['training_load'],
        },
        _ => {
          'type': 'week',
          'week_start': record['week_start'],
          'week_end': record['week_end'],
        },
      },
  ];

  Future<bool> load(
    SportsRepository repository,
    AgentContextChip context,
  ) async {
    try {
      switch (context.type) {
        case AgentContextType.week:
          final detail = await repository.fetchWeekDeepDive(context.id);
          if (detail.week.weekStart != context.id ||
              detail.week.isPlaceholder) {
            return false;
          }
          records.add(_weekRecord(detail));
        case AgentContextType.day:
          final date = DateTime.tryParse(context.id);
          if (date == null ||
              SigmaFormatters.formatIsoDate(date) != context.id) {
            return false;
          }
          final monday = SigmaFormatters.formatIsoDate(
            date.subtract(Duration(days: date.weekday - DateTime.monday)),
          );
          final weeks = await repository.fetchWeeks(
            endWeek: monday,
            count: 1,
            fetchPolicy: FetchPolicy.ensure,
          );
          final week = weeks.firstOrNull;
          if (week == null || week.isPlaceholder) return false;
          final day = week.days
              .where((day) => day.date == context.id)
              .firstOrNull;
          if (day == null) return false;
          references[day.date] = AgentReferenceBadge(
            label: day.date,
            deepLink: 'sportsapp://weeks/$monday',
          );
          records.add({
            'type': 'day',
            ..._dayRecord(day, activitiesKey: 'activities_on_date'),
            'planned_load': day.plannedLoad,
            'calories_kcal': ?day.caloriesKcal,
          });
        case AgentContextType.activity:
          final detail = await repository.fetchActivityDetail(context.id);
          if (detail.summary.id != context.id) return false;
          records.add(_activityRecord(detail));
      }
      return true;
    } on StateError {
      return false;
    }
  }

  Map<String, Object?> _weekRecord(WeekDeepDive detail) {
    final week = detail.week;
    references[week.weekStart] = AgentReferenceBadge(
      label: week.weekCode,
      deepLink: 'sportsapp://weeks/${week.weekStart}',
    );

    return {
      'type': 'week',
      'week_start': week.weekStart,
      'week_end': week.weekEnd,
      'label': week.weekCode,
      'distance_km': week.totalDistanceKm,
      'activity_count': week.activityCount,
      'planned_duration_seconds': week.plannedDurationSeconds,
      'calories_kcal': ?week.totalCaloriesKcal,
      'calorie_activity_count': week.calorieActivityCount,
      'elevation_gain_m': ?week.totalElevationGainM,
      'work_joules': ?week.totalWorkJoules,
      'actual_load': week.actualLoad,
      'planned_load': week.plannedLoad,
      if (week.plannedLoad > 0)
        'load_minus_plan': week.actualLoad - week.plannedLoad,
      'ctl': week.ctl,
      'atl': week.atl,
      'tsb': week.tsb,
      'ctl_ramp_rate': week.rampRate,
      'comparison': {
        'duration_seconds': _comparison(detail.durationDelta),
        'load': _comparison(detail.loadDelta),
        'high_intensity_pct': _comparison(detail.highIntensityDelta),
        'hrv_ms': _comparison(detail.hrvDelta),
        'sleep_hours': _comparison(detail.sleepDelta),
      },
      'heart_rate_zone_seconds': _zones(detail.hrZones),
      'power_zone_seconds': _zones(detail.powerZones),
      'pace_zone_seconds': _zones(detail.paceZones),
      'sports': [
        for (final sport in detail.sportBreakdown)
          {
            'sport': sport.sport.name,
            'duration_seconds': sport.durationSeconds,
            'distance_km': sport.distanceKm,
            'load': sport.load,
            'session_count': sport.sessionCount,
            'calories_kcal': ?sport.caloriesKcal,
          },
      ],
      'days': week.days.map(_dayRecord).toList(),
    };
  }

  Map<String, Object?> _dayRecord(
    DayCellData day, {
    String activitiesKey = 'activities',
  }) {
    for (final activity in day.activities) {
      _addActivityReference(activity);
    }
    for (final plan in day.plannedEvents) {
      if (plan.type == CalendarEventType.plannedWorkout) {
        _plans[plan.id] = plan;
      }
    }
    return {
      'date': day.date,
      'load': day.totalLoad,
      'hrv_ms': day.wellness?.hrvMs,
      'resting_hr_bpm': day.wellness?.restingHr,
      'sleep_hours': day.wellness?.sleepHours,
      activitiesKey: day.activities.map(_activitySummary).toList(),
      'plans': [
        for (final event in day.plannedEvents)
          {
            'event_id': event.id,
            'title': event.title,
            'type': event.type.wireValue,
            'sport': event.sport.name,
            'duration_seconds': event.plannedDurationSeconds,
            'planned_load': event.plannedLoad,
            'target_zone': event.targetZone.code,
          },
      ],
    };
  }

  Map<String, Object?> _activityRecord(ActivityDetail detail) {
    final activity = detail.summary;
    _activities[activity.id] = activity;
    _addActivityReference(activity);
    final fit = detail.fitSplits;
    final middle = (fit?.elapsedSeconds ?? activity.durationSeconds) / 2;
    return {
      'type': 'activity',
      ..._activitySummary(activity),
      if (activity.notes.isNotEmpty) 'notes': _excerpt(activity.notes, 1500),
      'heart_rate_zone_seconds': _zones(detail.hrZones),
      'power_zone_seconds': _zones(detail.powerZones),
      'pace_zone_seconds': _zones(detail.paceZones),
      if (fit != null) ...{
        'interval_source': 'original_fit',
        'fit_session': {
          'elapsed_seconds': ?fit.elapsedSeconds,
          'timer_seconds': ?fit.timerSeconds,
          'timer_pauses': [
            for (final pause in fit.pauses)
              {
                'start_elapsed_seconds': pause.startSeconds,
                'end_elapsed_seconds': pause.endSeconds,
                'duration_seconds': pause.endSeconds - pause.startSeconds,
              },
          ],
        },
      },
      'intervals': [
        for (final interval in detail.intervals)
          {
            'index': interval.index,
            'label': interval.label,
            'duration_seconds': fit == null
                ? interval.durationSeconds
                : interval.timerSeconds,
            'timer_seconds': ?interval.timerSeconds,
            'elapsed_seconds': ?interval.elapsedSeconds,
            'pause_before_seconds': ?interval.pauseBeforeSeconds,
            'lap_trigger': ?interval.lapTrigger,
            'workout_step_index': ?interval.workoutStepIndex,
            'distance_m': ?interval.distanceMeters,
            'source_type': ?interval.sourceType,
            'source_group': ?interval.sourceGroup,
            'start_elapsed_seconds': ?interval.startElapsedSeconds,
            'end_elapsed_seconds': ?interval.endElapsedSeconds,
            'zone': ?interval.zone?.code,
            'avg_hr_bpm': interval.avgHr,
            'max_hr_bpm': ?interval.maxHr,
            'avg_power_w': interval.avgPowerW,
            'avg_pace_sec_per_km': interval.avgPaceSecPerKm,
            'avg_cadence': interval.avgCadence,
          },
      ],
      if (detail.streams.isNotEmpty)
        'stream_half_sample_averages': {
          'first_half': _streamAverages(
            detail.streams.where((point) => point.elapsedSeconds < middle),
          ),
          'second_half': _streamAverages(
            detail.streams.where((point) => point.elapsedSeconds >= middle),
          ),
        },
    };
  }

  void _addActivityReference(ActivitySummary activity) {
    references[activity.id] = AgentReferenceBadge(
      label: activity.title,
      deepLink: 'sportsapp://activities/${Uri.encodeComponent(activity.id)}',
    );
  }

  static Map<String, Object?> _activitySummary(ActivitySummary activity) {
    return {
      ...activity.toJson()
        ..remove('notes')
        ..remove('intervals_url')
        ..remove('id'),
      'activity_id': activity.id,
    };
  }

  static Map<String, double> _comparison(MetricBaselineDelta values) => {
    'current': values.currentValue,
    'previous_week': values.previousWeekValue,
    'recent_4_week_baseline': values.baseline4wValue,
  };

  static Map<String, int> _zones(Map<IntensityZone, int> values) => {
    for (final entry in values.entries) entry.key.code: entry.value,
  };

  static Map<String, num?> _streamAverages(
    Iterable<ActivityStreamPoint> values,
  ) {
    final samples = values.toList();

    double? average(
      double? Function(ActivityStreamPoint) read, {
      bool includeZero = false,
    }) {
      final present = samples
          .map(read)
          .whereType<double>()
          .where(
            (value) =>
                value.isFinite && (value > 0 || includeZero && value == 0),
          );
      double total = 0;
      int count = 0;
      for (final value in present) {
        total += value;
        count++;
      }
      return count == 0 ? null : (total / count * 10).round() / 10;
    }

    return {
      'sample_count': samples.length,
      'heart_rate_bpm': average((point) => point.heartRate),
      'power_w': average((point) => point.powerW, includeZero: true),
      'pace_sec_per_km': average((point) => point.paceSecPerKm),
    };
  }

  List<CoachInsightCardData> insights(Object? data) {
    if (data is! List) return const [];
    final cards = <CoachInsightCardData>[];
    for (final item in data.whereType<Map<String, dynamic>>().take(3)) {
      final category = switch (item['category']) {
        'highlight' => InsightCategory.highlight,
        'fatigue' => InsightCategory.fatigue,
        'recommendation' => InsightCategory.recommendation,
        _ => null,
      };
      final headline = _nonEmptyText(item['headline'], 100);
      final body = _nonEmptyText(item['body'], 1000);
      if (category == null || headline == null || body == null) continue;
      final ids = item['reference_ids'];
      cards.add(
        CoachInsightCardData(
          category: category,
          headline: headline,
          body: body,
          references: ids is List
              ? ids
                    .whereType<String>()
                    .toSet()
                    .map((id) => references[id])
                    .nonNulls
                    .take(4)
                    .toList()
              : const [],
        ),
      );
    }
    return cards;
  }

  WriteApprovalRequest? approval(String id, Map<String, dynamic> review) {
    final notes = review['activity_notes'];
    final plan = review['plan_update'];
    if (notes is Map<String, dynamic> && plan == null) {
      return _notesApproval(id, notes);
    }
    if (plan is Map<String, dynamic> && notes == null) {
      return _planApproval(id, plan);
    }
    return null;
  }

  WriteApprovalRequest? _notesApproval(String id, Map<String, dynamic> args) {
    final activity = _activities[args['activity_id']];
    final notes = _nonEmptyText(args['notes'], 2000);
    if (activity == null || notes == null) return null;
    final before = _excerpt(activity.notes, 500);
    return WriteApprovalRequest(
      approvalId: id,
      operationType: '追加活动笔记',
      title: '将复盘摘要写入活动笔记',
      summary: activity.title,
      riskLevel: ApprovalRiskLevel.low,
      targetDate: activity.date,
      targetActivityId: activity.id,
      diffs: [
        ApprovalFieldDiff(
          fieldKey: 'notes',
          label: '活动笔记',
          beforeValue: before.isEmpty ? '空' : before,
          afterValue: before.isEmpty ? notes : '$before\n\n$notes',
        ),
      ],
      params: {'notes': notes},
    );
  }

  WriteApprovalRequest? _planApproval(String id, Map<String, dynamic> args) {
    final event = _plans[args['event_id']];
    if (event == null) return null;
    final title = _nonEmptyText(args['title'], 120);
    final duration = args['duration_min'];
    final load = args['planned_load'];
    final zone = args['target_zone'];
    if (args.containsKey('title') && title == null) return null;
    if (args.containsKey('duration_min') &&
        (duration is! int || duration < 1)) {
      return null;
    }
    if (args.containsKey('planned_load') && (load is! int || load < 0)) {
      return null;
    }
    if (args.containsKey('target_zone') &&
        !IntensityZone.values.any((value) => value.code == zone)) {
      return null;
    }

    final params = <String, dynamic>{};
    final expected = <String, dynamic>{};
    final diffs = <ApprovalFieldDiff>[];
    void addChange(
      String key,
      String label,
      Object before,
      Object? after, {
      String unit = '',
      Object? expectedBefore,
    }) {
      if (after == null || before == after) return;
      params[key] = after;
      expected[key] = expectedBefore ?? before;
      diffs.add(
        ApprovalFieldDiff(
          fieldKey: key,
          label: label,
          beforeValue: '$before$unit',
          afterValue: '$after$unit',
        ),
      );
    }

    addChange('title', '课表名称', event.title, title);
    addChange(
      'duration_min',
      '计划时长',
      event.plannedDurationSeconds / 60,
      duration,
      unit: ' min',
      expectedBefore: event.plannedDurationSeconds ~/ 60,
    );
    addChange('planned_load', '目标负荷', event.plannedLoad, load);
    addChange('target_zone', '目标区间', event.targetZone.code, zone);
    if (params.isEmpty) return null;
    return WriteApprovalRequest(
      approvalId: id,
      operationType: '修改计划课表',
      title: '调整计划课表',
      summary: '${event.date} ${event.title}',
      riskLevel: ApprovalRiskLevel.medium,
      targetDate: event.date,
      targetEventId: event.id,
      diffs: diffs,
      params: params,
      expectedValues: expected,
    );
  }
}

String? _nonEmptyText(Object? value, int maxLength) {
  if (value is! String) return null;
  final trimmed = value.trim();
  return trimmed.isEmpty || trimmed.length > maxLength ? null : trimmed;
}

String _excerpt(String text, int limit) {
  if (text.length <= limit) return text;
  return '${String.fromCharCodes(text.runes.take(limit))}…';
}
