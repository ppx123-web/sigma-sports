import 'dart:async';

import '../models/activity.dart';
import '../models/audit.dart';
import '../models/calendar_event.dart';
import '../models/enums.dart';
import '../models/trends.dart';
import '../models/week_summary.dart';
import '../models/wellness.dart';
import '../services/sse_client.dart';
import 'seed_data.dart';

/// Unified Dart R&W repository abstraction (Section 3.3).
abstract class SportsRepository {
  String get modeLabel;

  Future<List<WeekSummary>> fetchWeeks({
    String? endWeek,
    int count = 4,
    FetchPolicy fetchPolicy = FetchPolicy.cacheOnly,
  });

  Future<WeekDeepDive> fetchWeekDeepDive(
    String weekStart, {
    int compareBaselineWeeks = 4,
  });

  /// Reads completed activities for an inclusive local date range.
  Future<ActivityHistory> fetchActivityHistory(
    String startDate,
    String endDate,
  );

  Future<ActivityDetail> fetchActivityDetail(
    String activityId, {
    bool includeIntervals = true,
    bool includeStreams = true,
  });

  Future<ActivitySummary> updateActivity(
    String activityId,
    ActivityUpdatePatch patch, {
    String actor = 'user',
  });

  Future<WellnessEntry> upsertWellness(String date, WellnessEntry entry);

  Future<CalendarEvent> createCalendarEvent(CalendarEvent event);

  Future<CalendarEvent> updateCalendarEvent(
    String eventId,
    CalendarEvent event, {
    String actor = 'user',
  });

  Future<void> deleteCalendarEvent(String eventId);

  Future<TrendsData> fetchTrends({int windowWeeks = 16});

  Future<void> triggerSync({String mode = 'on_launch'});

  Stream<SyncStreamEvent> watchSyncStream();

  Future<List<AuditLogEntry>> fetchAuditLogs();

  void dispose();
}

/// Local sample data, edits and audit records for a development session.
class DevSportsRepository implements SportsRepository {
  DevSportsRepository({
    SeedSportsStore? store,
    this.simulatedDelay = const Duration(milliseconds: 350),
  }) : _store = store ?? SeedSportsStore();

  final SeedSportsStore _store;
  final Duration simulatedDelay;
  final _syncController = StreamController<SyncStreamEvent>.broadcast();

  @override
  String get modeLabel => '开发模式 · 本地示例数据';

  @override
  Future<List<WeekSummary>> fetchWeeks({
    String? endWeek,
    int count = 4,
    FetchPolicy fetchPolicy = FetchPolicy.cacheOnly,
  }) async {
    final startIndex = endWeek == null
        ? 0
        : _store.allWeeks.indexWhere((week) => week.weekStart == endWeek);
    if (startIndex == -1 || count <= 0) return const <WeekSummary>[];

    final endIndex = (startIndex + count).clamp(0, _store.allWeeks.length);
    if (fetchPolicy != FetchPolicy.cacheOnly &&
        endIndex > _store.cachedWeekCount) {
      if (simulatedDelay > Duration.zero) {
        await Future<void>.delayed(simulatedDelay);
      }
      if (endIndex > _store.cachedWeekCount) _store.cachedWeekCount = endIndex;
    }

    final visibleEnd = endIndex.clamp(0, _store.cachedWeekCount);
    if (startIndex >= visibleEnd) return const <WeekSummary>[];
    return _store.allWeeks.sublist(startIndex, visibleEnd);
  }

  @override
  Future<WeekDeepDive> fetchWeekDeepDive(
    String weekStart, {
    int compareBaselineWeeks = 4,
  }) async => _store.buildWeekDeepDive(
    weekStart,
    compareBaselineWeeks: compareBaselineWeeks,
  );

  @override
  Future<ActivityHistory> fetchActivityHistory(
    String startDate,
    String endDate,
  ) async {
    final days = _store.allWeeks
        .expand((week) => week.days)
        .where(
          (day) =>
              day.date.compareTo(startDate) >= 0 &&
              day.date.compareTo(endDate) <= 0,
        )
        .toList();
    return ActivityHistory(
      activities: days.expand((day) => day.activities).toList(),
      coveredDays: days.length,
    );
  }

  @override
  Future<ActivityDetail> fetchActivityDetail(
    String activityId, {
    bool includeIntervals = true,
    bool includeStreams = true,
  }) async {
    final detail = _store.getActivityDetail(
      activityId,
      includeIntervals: includeIntervals,
      includeStreams: includeStreams,
    );
    if (detail == null) throw StateError('找不到活动 $activityId');
    return detail;
  }

  @override
  Future<ActivitySummary> updateActivity(
    String activityId,
    ActivityUpdatePatch patch, {
    String actor = 'user',
  }) async {
    final updated = _store.updateActivity(activityId, patch, actor: actor);
    if (updated == null) throw StateError('找不到活动 $activityId');
    _emit('data.updated', '已更新活动「${updated.title}」');
    return updated;
  }

  @override
  Future<WellnessEntry> upsertWellness(String date, WellnessEntry entry) async {
    final saved = _store.upsertWellness(date, entry);
    _emit('data.updated', '已保存 $date 的健康记录');
    return saved;
  }

  @override
  Future<CalendarEvent> createCalendarEvent(CalendarEvent event) async {
    final created = _store.createEvent(event);
    _emit('data.updated', '已新增日历条目「${created.title}」');
    return created;
  }

  @override
  Future<CalendarEvent> updateCalendarEvent(
    String eventId,
    CalendarEvent event, {
    String actor = 'user',
  }) async {
    final updated = _store.updateEvent(eventId, event, actor: actor);
    _emit('data.updated', '已更新日历条目「${updated.title}」');
    return updated;
  }

  @override
  Future<void> deleteCalendarEvent(String eventId) async {
    if (_store.deleteEvent(eventId)) {
      _emit('data.updated', '已删除日历条目');
    }
  }

  @override
  Future<TrendsData> fetchTrends({int windowWeeks = 16}) async =>
      _store.buildTrends(windowWeeks: windowWeeks);

  @override
  Future<void> triggerSync({String mode = 'on_launch'}) async {
    _emit('sync.started', '正在刷新本地示例数据…');
    if (simulatedDelay > Duration.zero) {
      await Future<void>.delayed(simulatedDelay);
    }
    _emit('sync.completed', '已刷新本地示例数据');
  }

  @override
  Stream<SyncStreamEvent> watchSyncStream() => _syncController.stream;

  @override
  Future<List<AuditLogEntry>> fetchAuditLogs() async =>
      List<AuditLogEntry>.unmodifiable(_store.auditLogs);

  void _emit(String type, String message) {
    if (_syncController.isClosed) return;
    _syncController.add(
      SyncStreamEvent(type: type, timestamp: DateTime.now(), message: message),
    );
  }

  @override
  void dispose() {
    _syncController.close();
  }
}

/// Desktop sidecar transport with the existing local sample fallback.
class LocalDaemonSportsRepository implements SportsRepository {
  LocalDaemonSportsRepository({
    Uri? baseUri,
    SseHttpClient? httpClient,
    SeedSportsStore? fallbackStore,
    bool Function()? isDaemonReady,
    Duration simulatedDelay = const Duration(milliseconds: 420),
  }) : baseUri = baseUri ?? Uri.parse('http://127.0.0.1:18420'),
       _http = httpClient ?? SseHttpClient(),
       _isDaemonReady = isDaemonReady ?? (() => false),
       _fallback = DevSportsRepository(
         store: fallbackStore,
         simulatedDelay: simulatedDelay,
       );

  final Uri baseUri;
  final SseHttpClient _http;
  final bool Function() _isDaemonReady;
  final DevSportsRepository _fallback;

  @override
  Future<ActivityHistory> fetchActivityHistory(
    String startDate,
    String endDate,
  ) => _fallback.fetchActivityHistory(startDate, endDate);

  Duration get simulatedDelay => _fallback.simulatedDelay;

  @override
  String get modeLabel => _isDaemonReady()
      ? 'Sidecar (${baseUri.host}:${baseUri.port})'
      : _fallback.modeLabel;

  Future<void> _requestDaemon(
    String method,
    String path, {
    Map<String, String>? query,
    Map<String, dynamic>? body,
    String? actor,
  }) async {
    if (!_isDaemonReady()) return;
    try {
      await _http.requestJson(
        method,
        baseUri.replace(path: '/api/v1$path', queryParameters: query),
        body: body,
        headers: actor == null ? null : <String, String>{'X-Actor': actor},
      );
    } catch (_) {
      // Existing compatibility path uses the local sample data.
    }
  }

  @override
  Future<List<WeekSummary>> fetchWeeks({
    String? endWeek,
    int count = 4,
    FetchPolicy fetchPolicy = FetchPolicy.cacheOnly,
  }) async {
    await _requestDaemon(
      'GET',
      '/weeks',
      query: <String, String>{
        'end_week': ?endWeek,
        'count': '$count',
        'fetch_policy': fetchPolicy.wireValue,
      },
    );
    return _fallback.fetchWeeks(
      endWeek: endWeek,
      count: count,
      fetchPolicy: fetchPolicy,
    );
  }

  @override
  Future<WeekDeepDive> fetchWeekDeepDive(
    String weekStart, {
    int compareBaselineWeeks = 4,
  }) async {
    await _requestDaemon(
      'GET',
      '/weeks/$weekStart',
      query: <String, String>{
        'compare_baseline_weeks': '$compareBaselineWeeks',
      },
    );
    return _fallback.fetchWeekDeepDive(
      weekStart,
      compareBaselineWeeks: compareBaselineWeeks,
    );
  }

  @override
  Future<ActivityDetail> fetchActivityDetail(
    String activityId, {
    bool includeIntervals = true,
    bool includeStreams = true,
  }) async {
    await _requestDaemon(
      'GET',
      '/activities/$activityId',
      query: <String, String>{'include_intervals': '$includeIntervals'},
    );
    if (includeStreams) {
      await _requestDaemon('GET', '/activities/$activityId/streams');
    }
    return _fallback.fetchActivityDetail(
      activityId,
      includeIntervals: includeIntervals,
      includeStreams: includeStreams,
    );
  }

  @override
  Future<ActivitySummary> updateActivity(
    String activityId,
    ActivityUpdatePatch patch, {
    String actor = 'user',
  }) async {
    await _requestDaemon(
      'PATCH',
      '/activities/$activityId',
      body: patch.toJson(),
      actor: actor,
    );
    return _fallback.updateActivity(activityId, patch, actor: actor);
  }

  @override
  Future<WellnessEntry> upsertWellness(String date, WellnessEntry entry) async {
    await _requestDaemon('PUT', '/wellness/$date', body: entry.toJson());
    return _fallback.upsertWellness(date, entry);
  }

  @override
  Future<CalendarEvent> createCalendarEvent(CalendarEvent event) async {
    await _requestDaemon('POST', '/events', body: event.toJson());
    return _fallback.createCalendarEvent(event);
  }

  @override
  Future<CalendarEvent> updateCalendarEvent(
    String eventId,
    CalendarEvent event, {
    String actor = 'user',
  }) async {
    await _requestDaemon(
      'PATCH',
      '/events/$eventId',
      body: event.toJson(),
      actor: actor,
    );
    return _fallback.updateCalendarEvent(eventId, event, actor: actor);
  }

  @override
  Future<void> deleteCalendarEvent(String eventId) async {
    await _requestDaemon('DELETE', '/events/$eventId');
    await _fallback.deleteCalendarEvent(eventId);
  }

  @override
  Future<TrendsData> fetchTrends({int windowWeeks = 16}) async {
    await _requestDaemon(
      'GET',
      '/trends',
      query: <String, String>{'window_weeks': '$windowWeeks'},
    );
    return _fallback.fetchTrends(windowWeeks: windowWeeks);
  }

  @override
  Future<void> triggerSync({String mode = 'on_launch'}) async {
    await _requestDaemon(
      'POST',
      '/sync/trigger',
      body: <String, String>{'mode': mode},
    );
    await _fallback.triggerSync(mode: mode);
  }

  @override
  Stream<SyncStreamEvent> watchSyncStream() {
    if (_isDaemonReady()) {
      return _http
          .openSse('GET', baseUri.replace(path: '/api/v1/sync/stream'))
          .map(
            (frame) => SyncStreamEvent(
              type: frame.event,
              timestamp: DateTime.now(),
              message: frame.tryDecodeJson()?['message'] as String?,
            ),
          )
          .handleError((_) {});
    }
    return _fallback.watchSyncStream();
  }

  @override
  Future<List<AuditLogEntry>> fetchAuditLogs() async {
    await _requestDaemon('GET', '/audit');
    return _fallback.fetchAuditLogs();
  }

  @override
  void dispose() {
    _fallback.dispose();
    _http.close();
  }
}

/// Legacy mobile entry point for the local sample repository.
class MobileLazyMirrorRepository extends DevSportsRepository {
  MobileLazyMirrorRepository({
    SeedSportsStore? localMirrorStore,
    this.athleteId = 'i00000',
    this.apiKeyConfigured = false,
    super.simulatedDelay,
  }) : super(store: localMirrorStore);

  String athleteId;
  bool apiKeyConfigured;
}
