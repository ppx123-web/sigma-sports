import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';

import '../models/activity.dart';
import '../models/audit.dart';
import '../models/calendar_event.dart';
import '../models/enums.dart';
import '../models/trends.dart';
import '../models/week_summary.dart';
import '../models/wellness.dart';
import '../services/fit_activity_parser.dart';
import '../services/intervals_account_store.dart';
import '../services/intervals_client.dart';
import '../services/intervals_models.dart';
import 'intervals_cache.dart';
import 'intervals_window.dart';
import 'sports_repository.dart';

class IntervalsRepositoryException implements Exception {
  const IntervalsRepositoryException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Android's Intervals.icu write-through repository and offline mirror.
class IntervalsSportsRepository implements SportsRepository {
  IntervalsSportsRepository({
    this._accountStore = const IntervalsAccountStore(),
    IntervalsCache? cache,
    IntervalsClient Function(IntervalsAccount)? clientFactory,
    DateTime Function()? now,
  }) : _cache = cache ?? IntervalsCache(),
       _clientFactory = clientFactory ?? _newClient,
       _now = now ?? DateTime.now;

  final IntervalsAccountStore _accountStore;
  final IntervalsCache _cache;
  final IntervalsClient Function(IntervalsAccount) _clientFactory;
  final DateTime Function() _now;
  final _syncEvents = StreamController<SyncStreamEvent>.broadcast();

  // Serializes mirror updates with range replacement and account switches.
  Future<void> _queue = Future<void>.value();
  _Connection? _connection;
  bool _didLoadAccount = false;
  bool _disposed = false;

  @override
  String get modeLabel => 'Intervals.icu · 本地缓存';

  static IntervalsClient _newClient(IntervalsAccount account) =>
      IntervalsClient(apiKey: account.apiKey, athleteId: account.athleteId);

  Future<T> _run<T>(Future<T> Function() run) {
    final next = _queue.then((_) {
      if (_disposed) throw StateError('Intervals repository has been disposed');
      return run();
    });
    _queue = next.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return next;
  }

  Future<_Connection?> _loadConnection() async {
    if (!_didLoadAccount) {
      final account = await _accountStore.read();
      if (account != null) {
        _connection = _Connection(account.athleteId, _clientFactory(account));
      }
      _didLoadAccount = true;
    }
    return _connection;
  }

  Future<_Connection> _requireConnection() async =>
      await _loadConnection() ??
      (throw const IntervalsRepositoryException('请先连接 Intervals.icu 账户。'));

  Future<String?> currentAthleteId() =>
      _run(() async => (await _loadConnection())?.athleteId);

  Future<String> connect({required String apiKey, String athleteId = '0'}) =>
      _run(() async {
        final key = apiKey.trim();
        final requested = athleteId.trim().toLowerCase();
        if (key.isEmpty || RegExp(r'\s').hasMatch(key)) {
          throw const IntervalsRepositoryException(
            '请输入有效的 Intervals.icu API Key。',
          );
        }
        if (requested != '0' && !RegExp(r'^i\d+$').hasMatch(requested)) {
          throw const IntervalsRepositoryException('运动员 ID 应为 0 或 i 开头的编号。');
        }
        final probe = _clientFactory(
          IntervalsAccount(athleteId: requested, apiKey: key),
        );
        late final Map<String, dynamic> profile;
        try {
          profile = await probe.athlete();
        } finally {
          probe.close();
        }
        final canonical = profile['id']?.toString() ?? '';
        if (!RegExp(r'^i\d+$').hasMatch(canonical) ||
            (requested != '0' && requested != canonical)) {
          throw const IntervalsRepositoryException('无法确认 Intervals.icu 运动员账户。');
        }
        final account = IntervalsAccount(athleteId: canonical, apiKey: key);
        await _cache.putExtra(canonical, 'profile', canonical, profile, _now());
        await _accountStore.save(account);
        _connection?.api.close();
        _connection = _disposed
            ? null
            : _Connection(canonical, _clientFactory(account));
        _didLoadAccount = true;
        return canonical;
      });

  Future<void> disconnect() => _run(() async {
    await _accountStore.clear();
    _connection?.api.close();
    _connection = null;
    _didLoadAccount = true;
  });

  @override
  Future<List<WeekSummary>> fetchWeeks({
    String? endWeek,
    int count = 4,
    FetchPolicy fetchPolicy = FetchPolicy.cacheOnly,
  }) => _run(() async {
    if (count <= 0) return const <WeekSummary>[];
    final connection = await _loadConnection();
    if (connection == null) return const <WeekSummary>[];
    final lastMonday = weekMonday(
      endWeek == null ? calendarDay(_now()) : parseCalendarDay(endWeek),
    );
    final number = count.clamp(1, 520);
    final firstMonday = lastMonday.subtract(Duration(days: (number - 1) * 7));
    final lastSunday = lastMonday.add(const Duration(days: 6));
    if (fetchPolicy != FetchPolicy.cacheOnly) {
      await _ensureWindow(
        connection,
        firstMonday,
        lastSunday,
        force: fetchPolicy == FetchPolicy.refresh,
      );
    }
    final covered = await _cache.coveredDays(
      connection.athleteId,
      isoDay(firstMonday),
      isoDay(lastSunday),
    );
    if (covered.isEmpty) return const <WeekSummary>[];
    final window = await _readWindow(connection, firstMonday, lastSunday);
    return List.generate(number, (index) {
      final monday = lastMonday.subtract(Duration(days: index * 7));
      final sunday = monday.add(const Duration(days: 6));
      final hasCoverage = calendarDays(
        monday,
        sunday,
      ).any((day) => covered.contains(isoDay(day)));
      return window.week(monday, isPlaceholder: !hasCoverage);
    });
  });

  @override
  Future<WeekDeepDive> fetchWeekDeepDive(
    String weekStart, {
    int compareBaselineWeeks = 4,
  }) => _run(() async {
    final connection = await _requireConnection();
    final monday = weekMonday(parseCalendarDay(weekStart));
    final weeks = compareBaselineWeeks.clamp(1, 52);
    final start = monday.subtract(Duration(days: weeks * 7));
    final end = monday.add(const Duration(days: 6));
    await _ensureWindow(connection, start, end);
    return (await _readWindow(
      connection,
      start,
      end,
    )).weekDetail(monday, weeks);
  });

  @override
  Future<ActivityHistory> fetchActivityHistory(
    String startDate,
    String endDate,
  ) => _run(() async {
    final connection = await _requireConnection();
    final start = parseCalendarDay(startDate);
    final end = parseCalendarDay(endDate);
    const scope = IntervalsScope.activities;
    try {
      await _ensureScope(connection, scope, start, end, _now(), force: false);
    } on IntervalsApiException catch (error) {
      if (error.statusCode == 401 || error.statusCode == 403) rethrow;
      // A temporary network error may still leave usable locally cached days.
    }
    final coverage = await _cache.coverage(
      connection.athleteId,
      scope,
      startDate,
      endDate,
    );
    final rows = await _cache.records(
      connection.athleteId,
      scope,
      startDate,
      endDate,
    );
    final activities = <ActivitySummary>[];
    var unavailable = 0;
    for (final row in rows) {
      if (row['type'] is! String) {
        unavailable++;
      } else {
        activities.add(IntervalsModels.activity(row));
      }
    }
    return ActivityHistory(
      activities: activities,
      coveredDays: coverage.length,
      unavailableActivityCount: unavailable,
    );
  });

  @override
  Future<ActivityDetail> fetchActivityDetail(
    String activityId, {
    bool includeIntervals = true,
    bool includeStreams = true,
  }) => _run(() async {
    final connection = await _requireConnection();
    final scope = includeIntervals ? 'intervals' : 'activity';
    final cached = await _cache.extra(connection.athleteId, scope, activityId);
    var raw = cached?.value as Map<String, dynamic>?;
    if (raw == null) {
      try {
        raw = await connection.api.activity(
          activityId,
          includeIntervals: includeIntervals,
        );
        await _cache.putExtra(
          connection.athleteId,
          scope,
          activityId,
          raw,
          _now(),
        );
      } on IntervalsApiException catch (error) {
        if (error.statusCode != null && error.statusCode! < 500) rethrow;
        raw = await _cache.record(
          connection.athleteId,
          IntervalsScope.activities,
          activityId,
        );
        if (raw == null) rethrow;
      }
    }
    final parts = await Future.wait<Object?>([
      if (includeIntervals) _loadFitSplits(connection, activityId, raw),
      if (includeStreams) _loadActivityStreams(connection, activityId),
    ]);
    return IntervalsModels.activityDetail(
      raw,
      includeStreams ? parts.last as List<Map<String, dynamic>> : const [],
      fitSplits: includeIntervals ? parts.first as FitActivitySplits? : null,
    );
  });

  Future<FitActivitySplits?> _loadFitSplits(
    _Connection connection,
    String activityId,
    Map<String, dynamic> activity,
  ) async {
    if ('${activity['source']}'.toUpperCase() == 'STRAVA') return null;
    const scope = 'original_fit_splits';
    final cached = await _cache.extra(connection.athleteId, scope, activityId);
    if (cached?.value case final Map<String, dynamic> payload) {
      return FitActivitySplits.fromJson(payload);
    }
    if (cached != null &&
        _now().difference(cached.refreshedAt) < const Duration(hours: 12)) {
      return null;
    }

    FitActivitySplits? splits;
    try {
      final bytes = await connection.api.originalActivityFile(activityId);
      final startDate = activity['start_date'];
      splits = await compute(decodeOriginalFit, (
        bytes: bytes,
        activityStart: startDate is String
            ? DateTime.tryParse(startDate)
            : null,
      ), debugLabel: 'decode-original-fit');
    } on IntervalsApiException catch (error) {
      if (!{400, 403, 404, 415}.contains(error.statusCode)) return null;
    }
    await _cache.putExtra(
      connection.athleteId,
      scope,
      activityId,
      splits?.toJson(),
      _now(),
    );
    return splits;
  }

  Future<List<Map<String, dynamic>>> _loadActivityStreams(
    _Connection connection,
    String activityId,
  ) async {
    const scope = 'streams';
    final existing = await _cache.extra(
      connection.athleteId,
      scope,
      activityId,
    );
    if (existing != null) {
      return (existing.value as List).cast<Map<String, dynamic>>();
    }
    List<Map<String, dynamic>> streams;
    try {
      streams = await connection.api.streams(activityId);
    } on IntervalsApiException catch (error) {
      if (error.statusCode != 404) {
        if (error.statusCode != null && error.statusCode! < 500) rethrow;
        return const [];
      }
      streams = const [];
    }
    await _cache.putExtra(
      connection.athleteId,
      scope,
      activityId,
      streams,
      _now(),
    );
    return streams;
  }

  @override
  Future<TrendsData> fetchTrends({int windowWeeks = 16}) => _run(() async {
    final connection = await _requireConnection();
    final weeks = windowWeeks.clamp(1, 52);
    final thisMonday = weekMonday(calendarDay(_now()));
    final start = thisMonday.subtract(Duration(days: (weeks - 1) * 7));
    final end = thisMonday.add(const Duration(days: 6));
    await _ensureWindow(
      connection,
      start,
      end,
      scopes: const [IntervalsScope.activities, IntervalsScope.wellness],
    );
    final window = await _readWindow(connection, start, end);
    return window.trends(start, weeks, await _curves(connection));
  });

  @override
  Future<void> triggerSync({String mode = 'on_launch'}) => _run(() async {
    final connection = await _requireConnection();
    _emit('sync.started', '正在同步 Intervals.icu…');
    final monday = weekMonday(calendarDay(_now()));
    final start = monday.subtract(const Duration(days: 21));
    final today = calendarDay(_now());
    try {
      await Future.wait([
        _refreshProfile(connection),
        _ensureWindow(
          connection,
          start,
          today,
          force: true,
          scopes: const [IntervalsScope.activities, IntervalsScope.wellness],
        ),
        _ensureWindow(
          connection,
          start,
          today.add(const Duration(days: 28)),
          force: true,
          scopes: const [IntervalsScope.events],
        ),
      ]);
      _emit('sync.completed', '已同步 Intervals.icu');
    } on IntervalsApiException catch (error) {
      _emit('sync.error', error.message);
      rethrow;
    }
  });

  Future<void> _refreshProfile(_Connection connection) async {
    final profile = await connection.api.athlete();
    await _cache.putExtra(
      connection.athleteId,
      'profile',
      connection.athleteId,
      profile,
      _now(),
    );
  }

  Future<IntervalsWindow> _readWindow(
    _Connection connection,
    DateTime start,
    DateTime end,
  ) async {
    final rows = await Future.wait([
      for (final scope in IntervalsScope.values)
        _cache.records(connection.athleteId, scope, isoDay(start), isoDay(end)),
    ]);
    return IntervalsWindow(
      activities: rows[0],
      wellness: rows[1],
      events: rows[2],
    );
  }

  Future<void> _ensureWindow(
    _Connection connection,
    DateTime start,
    DateTime end, {
    bool force = false,
    List<IntervalsScope> scopes = IntervalsScope.values,
  }) async {
    final today = calendarDay(_now());
    final now = _now();
    await Future.wait([
      for (final scope in scopes)
        _ensureScope(
          connection,
          scope,
          start,
          scope != IntervalsScope.events && end.isAfter(today) ? today : end,
          now,
          force: force,
        ),
    ]);
  }

  Future<void> _ensureScope(
    _Connection connection,
    IntervalsScope scope,
    DateTime start,
    DateTime end,
    DateTime now, {
    required bool force,
  }) async {
    if (start.isAfter(end)) return;
    final athlete = connection.athleteId;
    final coverage = await _cache.coverage(
      athlete,
      scope,
      isoDay(start),
      isoDay(end),
    );
    final activeSince = calendarDay(now).subtract(const Duration(days: 14));
    final freshSince = now
        .subtract(const Duration(minutes: 15))
        .millisecondsSinceEpoch;
    final pending = <String>[];
    for (final day in calendarDays(start, end)) {
      final date = isoDay(day);
      final updated = coverage[date];
      final needsRefresh =
          force ||
          updated == null ||
          updated == 0 ||
          (!day.isBefore(activeSince) && updated < freshSince);
      if (needsRefresh) pending.add(date);
      if (pending.length == 90 || (!needsRefresh && pending.isNotEmpty)) {
        await _refreshDays(
          connection,
          scope,
          pending,
          coverage,
          now,
          force: force,
        );
        pending.clear();
      }
    }
    if (pending.isNotEmpty) {
      await _refreshDays(
        connection,
        scope,
        pending,
        coverage,
        now,
        force: force,
      );
    }
  }

  Future<void> _refreshDays(
    _Connection connection,
    IntervalsScope scope,
    List<String> days,
    Map<String, int> coverage,
    DateTime now, {
    required bool force,
  }) async {
    final api = connection.api;
    final start = days.first;
    final end = days.last;
    late final List<Map<String, dynamic>> rows;
    try {
      rows = await switch (scope) {
        IntervalsScope.activities => api.activities(start, end),
        IntervalsScope.wellness => api.wellness(start, end),
        IntervalsScope.events => api.events(start, end),
      };
    } on IntervalsApiException catch (error) {
      if (force ||
          !days.every(coverage.containsKey) ||
          error.statusCode == 401 ||
          error.statusCode == 403) {
        rethrow;
      }
      _emit('sync.error', '暂时无法刷新，正在显示已缓存的数据。');
      return;
    }
    final records = rows
        .map((row) => _asRecord(scope, row))
        .where(
          (record) =>
              record.day.compareTo(start) >= 0 &&
              record.day.compareTo(end) <= 0,
        )
        .toList();
    await _cache.replaceRange(connection.athleteId, scope, days, records, now);
  }

  @override
  Future<ActivitySummary> updateActivity(
    String activityId,
    ActivityUpdatePatch patch, {
    String actor = 'user',
  }) => _updateActivity(activityId, (_) => patch, actor: actor);

  Future<ActivitySummary> appendCoachNote(String activityId, String note) =>
      _updateActivity(
        activityId,
        (current) => ActivityUpdatePatch(
          notes: current.notes.isEmpty ? note : '${current.notes}\n\n$note',
        ),
        actor: 'agent',
      );

  Future<ActivitySummary> _updateActivity(
    String activityId,
    ActivityUpdatePatch Function(ActivitySummary) buildPatch, {
    required String actor,
  }) => _run(() async {
    final connection = await _requireConnection();
    final api = connection.api;
    const scope = IntervalsScope.activities;
    final before = _asRecord(
      scope,
      await api.activity(activityId, includeIntervals: false),
    );
    final current = IntervalsModels.activity(before.payload);
    final payload = IntervalsModels.activityPatch(buildPatch(current));
    if (payload.isEmpty) return current;
    final response = await api.updateActivity(activityId, payload);
    final record = await _completeMutation(
      connection,
      scope,
      actor: actor,
      action: 'PUT /activity/$activityId',
      target: current.title,
      before: before,
      fallback: {...before.payload, ...payload, ...response},
      readBack: () => api.activity(activityId, includeIntervals: false),
    );
    return IntervalsModels.activity(record.payload);
  });

  @override
  Future<WellnessEntry> upsertWellness(String date, WellnessEntry entry) =>
      _run(() async {
        if (date != entry.date) {
          throw const IntervalsRepositoryException('健康记录的日期不匹配。');
        }
        parseCalendarDay(date);
        final connection = await _requireConnection();
        final api = connection.api;
        const scope = IntervalsScope.wellness;
        Future<Map<String, dynamic>?> readDay() async =>
            (await api.wellness(date, date))
                .where((row) => IntervalsModels.wellness(row).date == date)
                .firstOrNull;
        final previous = await readDay();
        final before = previous == null ? null : _asRecord(scope, previous);
        final payload = IntervalsModels.wellnessPatch(entry);
        final response = await api.upsertWellness(date, payload);
        final record = await _completeMutation(
          connection,
          scope,
          actor: 'user',
          action: 'PUT /wellness/$date',
          target: date,
          before: before,
          fallback: {...?previous, ...payload, ...response, 'id': date},
          readBack: () async =>
              await readDay() ??
              (throw const IntervalsRepositoryException('暂未查到已提交的健康记录。')),
        );
        return IntervalsModels.wellness(record.payload);
      });

  @override
  Future<CalendarEvent> createCalendarEvent(CalendarEvent event) =>
      _run(() async {
        parseCalendarDay(event.date);
        final connection = await _requireConnection();
        final api = connection.api;
        const scope = IntervalsScope.events;
        final payload = IntervalsModels.eventPayload(event);
        final response = await api.createEvent(payload);
        final eventId = response['id']?.toString();
        if (eventId == null || eventId.isEmpty) {
          await _saveMutation(
            connection,
            scope,
            actor: 'user',
            action: 'POST /events',
            target: event.title,
            confirmed: false,
            affectedDays: [event.date],
          );
          throw const IntervalsRepositoryException('已提交课表。请刷新日历以确认结果。');
        }
        final record = await _completeMutation(
          connection,
          scope,
          actor: 'user',
          action: 'POST /events',
          target: event.title,
          fallback: {...payload, ...response},
          readBack: () => api.event(eventId),
        );
        return IntervalsModels.event(record.payload);
      });

  @override
  Future<CalendarEvent> updateCalendarEvent(
    String eventId,
    CalendarEvent event, {
    String actor = 'user',
    String? expectedDate,
    Map<String, Object?> expectedValues = const {},
  }) => _run(() async {
    parseCalendarDay(event.date);
    final connection = await _requireConnection();
    final api = connection.api;
    const scope = IntervalsScope.events;
    final cached = await _cache.record(connection.athleteId, scope, eventId);
    final current = await api.event(eventId);
    final before = _asRecord(scope, current);
    var replacement = event;
    if (expectedDate != null) {
      final actual = IntervalsModels.event(current);
      final values = {
        'title': actual.title,
        'duration_min': actual.plannedDurationSeconds ~/ 60,
        'planned_load': actual.plannedLoad,
        'target_zone': actual.targetZone.code,
      };
      if (actual.date != expectedDate ||
          actual.type != CalendarEventType.plannedWorkout ||
          expectedValues.entries.any(
            (entry) => values[entry.key] != entry.value,
          )) {
        throw const IntervalsRepositoryException('课表已变更，请重新生成提案。');
      }
      replacement = actual.copyWith(
        title: expectedValues.containsKey('title') ? event.title : null,
        plannedDurationSeconds: expectedValues.containsKey('duration_min')
            ? event.plannedDurationSeconds
            : null,
        plannedLoad: expectedValues.containsKey('planned_load')
            ? event.plannedLoad
            : null,
        targetZone: expectedValues.containsKey('target_zone')
            ? event.targetZone
            : null,
      );
    }
    final payload = IntervalsModels.eventPayload(
      replacement,
      previous: expectedDate != null ? current : cached ?? current,
    );
    if (payload.isEmpty) return IntervalsModels.event(current);
    final response = await api.updateEvent(eventId, payload);
    final record = await _completeMutation(
      connection,
      scope,
      actor: actor,
      action: 'PUT /events/$eventId',
      target: event.title,
      before: before,
      fallback: {...current, ...payload, ...response},
      readBack: () => api.event(eventId),
    );
    return IntervalsModels.event(record.payload);
  });

  @override
  Future<void> deleteCalendarEvent(String eventId) => _run(() async {
    final connection = await _requireConnection();
    final api = connection.api;
    const scope = IntervalsScope.events;
    final before = _asRecord(scope, await api.event(eventId));
    await api.deleteEvent(eventId);
    var confirmed = false;
    try {
      await api.event(eventId);
    } on IntervalsApiException catch (error) {
      confirmed = error.statusCode == 404;
    }
    await _saveMutation(
      connection,
      scope,
      actor: 'user',
      action: 'DELETE /events/$eventId',
      target: IntervalsModels.event(before.payload).title,
      before: before,
      confirmed: confirmed,
    );
  });

  Future<IntervalsRecord> _completeMutation(
    _Connection connection,
    IntervalsScope scope, {
    required String actor,
    required String action,
    required String target,
    IntervalsRecord? before,
    required Map<String, dynamic> fallback,
    required Future<Map<String, dynamic>> Function() readBack,
  }) async {
    IntervalsRecord? after;
    var confirmed = true;
    try {
      after = _asRecord(scope, await readBack());
    } on Exception {
      confirmed = false;
      try {
        after = _asRecord(scope, fallback);
      } on FormatException {
        // Acknowledged upstream. Keep the local mirror eligible for refresh.
      }
    }
    await _saveMutation(
      connection,
      scope,
      actor: actor,
      action: action,
      target: target,
      before: before,
      after: after,
      confirmed: confirmed,
    );
    return after ??
        (throw const IntervalsRepositoryException(
          'Intervals.icu 已接受请求，请刷新以确认结果。',
        ));
  }

  Future<void> _saveMutation(
    _Connection connection,
    IntervalsScope scope, {
    required String actor,
    required String action,
    required String target,
    IntervalsRecord? before,
    IntervalsRecord? after,
    required bool confirmed,
    Iterable<String> affectedDays = const [],
  }) async {
    try {
      await _cache.recordMutation(
        athlete: connection.athleteId,
        scope: scope,
        actor: actor,
        action: action,
        target: target,
        summary: confirmed ? '已更新本地镜像' : 'Intervals.icu 已接受请求，等待刷新确认',
        now: _now(),
        before: before,
        after: after,
        confirmed: confirmed,
        affectedDays: affectedDays,
      );
    } on DatabaseException {
      throw const IntervalsRepositoryException(
        'Intervals.icu 已接受请求，本地缓存更新失败。请刷新确认结果。',
      );
    }
    _emit('data.updated', confirmed ? '已同步至 Intervals.icu' : '已提交，等待刷新确认');
  }

  static IntervalsRecord _asRecord(
    IntervalsScope scope,
    Map<String, dynamic> row,
  ) {
    final String id;
    final String date;
    switch (scope) {
      case IntervalsScope.activities:
        final activity = IntervalsModels.activity(row);
        id = activity.id;
        date = activity.date;
      case IntervalsScope.wellness:
        date = IntervalsModels.wellness(row).date;
        id = date;
      case IntervalsScope.events:
        final event = IntervalsModels.event(row);
        id = event.id;
        date = event.date;
    }
    parseCalendarDay(date);
    if (id.isEmpty || id == 'null') {
      throw const FormatException('Intervals.icu 返回了缺少标识的记录。');
    }
    return IntervalsRecord(id, date, row);
  }

  Future<Map<int, CapabilityCurves>> _curves(_Connection connection) async {
    final athlete = connection.athleteId;
    final cached = await _cache.extra(athlete, 'curves', 'all');
    final now = _now();
    if (cached != null &&
        now.difference(cached.refreshedAt) < const Duration(hours: 6)) {
      return _decodeCurves(cached.value);
    }
    try {
      final curves = await connection.api.capabilityCurves();
      await _cache.putExtra(athlete, 'curves', 'all', {
        for (final entry in curves.entries)
          entry.key.toString(): {
            'power': _encodeCurve(entry.value.powerCurve),
            'hr': _encodeCurve(entry.value.hrCurve),
            'pace': _encodeCurve(entry.value.paceCurve),
          },
      }, now);
      return curves;
    } on IntervalsApiException {
      return cached == null ? const {} : _decodeCurves(cached.value);
    }
  }

  static List<List<Object>> _encodeCurve(List<CurvePoint> points) => [
    for (final point in points)
      [point.durationSeconds, point.label, point.value],
  ];

  static Map<int, CapabilityCurves> _decodeCurves(Object? value) {
    List<CurvePoint> decode(List<dynamic> rows) => [
      for (final row in rows)
        CurvePoint(
          durationSeconds: row[0] as int,
          label: row[1] as String,
          value: (row[2] as num).toDouble(),
        ),
    ];
    final map = value as Map<String, dynamic>;
    return map.map((key, raw) {
      final days = int.parse(key);
      return MapEntry(
        days,
        CapabilityCurves(
          windowDays: days,
          powerCurve: decode(raw['power']),
          hrCurve: decode(raw['hr']),
          paceCurve: decode(raw['pace']),
        ),
      );
    });
  }

  @override
  Future<List<AuditLogEntry>> fetchAuditLogs() => _run(() async {
    final connection = await _loadConnection();
    return connection == null
        ? const <AuditLogEntry>[]
        : _cache.audit(connection.athleteId);
  });

  @override
  Stream<SyncStreamEvent> watchSyncStream() => _syncEvents.stream;

  void _emit(String type, String message) {
    if (_syncEvents.isClosed) return;
    _syncEvents.add(
      SyncStreamEvent(type: type, timestamp: _now(), message: message),
    );
  }

  @override
  void dispose() {
    _disposed = true;
    _connection?.api.close();
    unawaited(_syncEvents.close());
    unawaited(_queue.then((_) => _cache.close()).catchError((Object _) {}));
  }
}

class _Connection {
  const _Connection(this.athleteId, this.api);

  final String athleteId;
  final IntervalsClient api;
}
