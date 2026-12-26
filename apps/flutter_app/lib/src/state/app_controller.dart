import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/activity.dart';
import '../models/agent.dart';
import '../models/audit.dart';
import '../models/calendar_event.dart';
import '../models/enums.dart';
import '../models/trends.dart';
import '../models/week_summary.dart';
import '../models/wellness.dart';
import '../repositories/intervals_sports_repository.dart';
import '../repositories/sports_repository.dart';
import '../routing/deep_link_router.dart';
import '../services/deepseek_credentials.dart';
import '../services/intervals_client.dart';
import '../services/platform_capabilities.dart';
import '../services/sidecar_manager.dart';
import '../utils/formatters.dart';
import 'agent_context_search.dart';
import 'agent_controller.dart';

/// Root application state coordinating Weekly Dashboard, Deep-Dives, Trends,
/// Sync SSE, Deep Links, and Desktop Sidecar / AI Coach panel.
class AppController extends ChangeNotifier {
  AppController({
    required this.capabilities,
    required this.sportsRepository,
    this.sidecarManager,
    this.agentController,
    this.isDevMode = false,
    this.deepSeekCredentials,
    this.intervalsRepository,
  }) {
    agentController?.onApprovalApplied = _handleApprovalWriteThrough;
    agentController?.onOpenDeepLink = handleDeepLink;
  }

  final PlatformCapabilities capabilities;
  final SportsRepository sportsRepository;
  final SidecarManager? sidecarManager;
  final AgentController? agentController;
  final bool isDevMode;
  final DeepSeekCredentials? deepSeekCredentials;
  final IntervalsSportsRepository? intervalsRepository;
  String? _connectedAthleteId;
  bool _isCheckingIntervalsAccount = true;
  bool _isConnectingIntervals = false;
  bool _disposed = false;
  int _accountRevision = 0;
  bool get productionMode => intervalsRepository != null;
  String? get connectedAthleteId => _connectedAthleteId;
  bool get isCheckingIntervalsAccount =>
      productionMode && _isCheckingIntervalsAccount;
  bool get isConnectingIntervals => _isConnectingIntervals;
  int get accountRevision => _accountRevision;

  bool get _hasDataAccess => !productionMode || _connectedAthleteId != null;
  bool _isCurrent(int revision) => !_disposed && revision == _accountRevision;

  // Navigation & view state
  PrimaryNavDestination _destination = PrimaryNavDestination.weeks;
  String? _activeWeekDeepDiveStart;
  String? _activeActivityId;
  SettingsTab _settingsTab = SettingsTab.sync;
  bool _aiSidebarOpen = false;
  bool _aiFullScreen = false;
  String? _lastDeepLink;

  // Weekly dashboard state
  List<WeekSummary> _weeks = <WeekSummary>[];
  int _focusedWeekIndex = 0;
  bool _isLoadingMoreWeeks = false;
  bool _hasMoreHistoricalWeeks = true;
  String? _rangeEndWeek;
  String? _currentWeekStart;

  // Deep dive & detail caches
  WeekDeepDive? _activeWeekDeepDive;
  bool _isLoadingWeekDeepDive = false;
  ActivityDetail? _activeActivityDetail;
  bool _isLoadingActivityDetail = false;

  // Trends state
  TrendsData? _trendsData;
  int _trendsWindowWeeks = 16;
  int _curveWindowDays = 90;
  bool _isLoadingTrends = false;
  String? _trendsError;

  // Sync & Audit state
  SyncStatus _syncStatus = SyncStatus.idle;
  String _syncBannerText = '等待同步';
  DateTime? _lastSyncedAt;
  List<AuditLogEntry> _auditLogs = <AuditLogEntry>[];
  StreamSubscription<SyncStreamEvent>? _syncSub;
  String? _toastMessage;

  // Getters
  PrimaryNavDestination get destination => _destination;
  String? get activeWeekDeepDiveStart => _activeWeekDeepDiveStart;
  String? get activeActivityId => _activeActivityId;
  SettingsTab get settingsTab => _settingsTab;
  bool get supportsAiCoach =>
      capabilities.supportsAiCoach && agentController != null;
  bool get aiSidebarOpen => supportsAiCoach && _aiSidebarOpen;
  bool get aiFullScreen => supportsAiCoach && _aiFullScreen;
  String? get lastDeepLink => _lastDeepLink;

  List<WeekSummary> get weeks => _weeks;
  int get focusedWeekIndex =>
      _weeks.isEmpty ? 0 : _focusedWeekIndex.clamp(0, _weeks.length - 1);
  WeekSummary? get focusedWeek =>
      _weeks.isEmpty ? null : _weeks[focusedWeekIndex];
  bool get isLoadingMoreWeeks => _isLoadingMoreWeeks;
  bool get hasMoreHistoricalWeeks => _hasMoreHistoricalWeeks;
  bool get isFocusedOnCurrentWeek => _currentWeekStart == null
      ? focusedWeekIndex == 0
      : focusedWeek?.weekStart == _currentWeekStart;
  bool get canStepToNextWeek {
    if (_isLoadingMoreWeeks || _weeks.isEmpty) return false;
    if (focusedWeekIndex > 0) return true;
    final current = _currentWeekStart;
    return productionMode &&
        current != null &&
        _weeks.first.weekStart.compareTo(_shiftWeek(current, 4)) < 0;
  }

  WeekDeepDive? get activeWeekDeepDive => _activeWeekDeepDive;
  bool get isLoadingWeekDeepDive => _isLoadingWeekDeepDive;
  ActivityDetail? get activeActivityDetail => _activeActivityDetail;
  bool get isLoadingActivityDetail => _isLoadingActivityDetail;

  TrendsData? get trendsData => _trendsData;
  int get trendsWindowWeeks => _trendsWindowWeeks;
  int get curveWindowDays => _curveWindowDays;
  bool get isLoadingTrends => _isLoadingTrends;
  String? get trendsError => _trendsError;

  SyncStatus get syncStatus => _syncStatus;
  String get syncBannerText => _syncBannerText;
  DateTime? get lastSyncedAt => _lastSyncedAt;
  List<AuditLogEntry> get auditLogs => _auditLogs;
  String? get toastMessage => _toastMessage;

  /// Startup sequence (Section 2.2 & 3.2):
  /// 1. Instantly render local SQLite cache (`fetch_policy=cache_only`, 4 weeks).
  /// 2. Probe/launch desktop sidecar if applicable.
  /// 3. Subscribe to `/api/v1/sync/stream` and trigger `on_launch` background sync.
  Future<void> initialize() async {
    final intervals = intervalsRepository;
    if (intervals != null) {
      _syncSub = sportsRepository.watchSyncStream().listen(_onSyncEvent);
      try {
        _connectedAthleteId = await intervals.currentAthleteId();
      } catch (_) {
        _syncBannerText = '读取账号失败，请重新连接。';
        _syncStatus = SyncStatus.error;
      } finally {
        _isCheckingIntervalsAccount = false;
      }
      if (_disposed) return;
      await agentController?.initialize();
      if (_disposed) return;
      notifyListeners();
      if (_hasDataAccess) {
        await _refreshVisibleDataSilently();
        await triggerSync(mode: 'on_launch');
      }
      return;
    }

    _weeks = await sportsRepository.fetchWeeks(
      count: 4,
      fetchPolicy: FetchPolicy.cacheOnly,
    );
    _auditLogs = await sportsRepository.fetchAuditLogs();
    if (_disposed) return;
    notifyListeners();

    if (capabilities.supportsSidecar && sidecarManager != null) {
      await sidecarManager!.startAndProbe();
    }
    if (_disposed) return;

    if (capabilities.supportsAiCoach && agentController != null) {
      await agentController!.initialize();
      if (_disposed) return;
      if (_weeks.isNotEmpty) {
        agentController!.syncPrimaryContext(
          AgentContextChip(
            type: AgentContextType.week,
            id: _weeks.first.weekStart,
            label: _weeks.first.weekCode,
            subtitle: '${_weeks.first.weekStart} ~ ${_weeks.first.weekEnd}',
          ),
        );
      }
    }

    _syncSub?.cancel();
    _syncSub = sportsRepository.watchSyncStream().listen(_onSyncEvent);
    await triggerSync(mode: 'on_launch');
  }

  Future<void> connectIntervals({
    required String apiKey,
    String athleteId = '0',
  }) async {
    final repository = intervalsRepository;
    if (repository == null || _isConnectingIntervals) return;
    _isConnectingIntervals = true;
    notifyListeners();
    try {
      final id = await repository.connect(apiKey: apiKey, athleteId: athleteId);
      if (_disposed) return;
      _connectedAthleteId = id;
      _resetAccountViews();
      await _refreshVisibleDataSilently();
      unawaited(triggerSync(mode: 'on_launch'));
    } catch (error) {
      throw StateError(_errorMessage(error, '无法连接 Intervals.icu，请重试。'));
    } finally {
      _isConnectingIntervals = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> disconnectIntervals() async {
    final repository = intervalsRepository;
    if (repository == null || _isConnectingIntervals) return;
    _isConnectingIntervals = true;
    notifyListeners();
    try {
      await repository.disconnect();
      if (_disposed) return;
      _connectedAthleteId = null;
      _resetAccountViews();
    } catch (error) {
      throw StateError(_errorMessage(error, '无法断开账号，请重试。'));
    } finally {
      _isConnectingIntervals = false;
      if (!_disposed) notifyListeners();
    }
  }

  void _resetAccountViews() {
    _accountRevision++;
    _weeks = [];
    _focusedWeekIndex = 0;
    _hasMoreHistoricalWeeks = true;
    _rangeEndWeek = null;
    _currentWeekStart = null;
    _isLoadingMoreWeeks = false;
    _activeWeekDeepDiveStart = null;
    _activeWeekDeepDive = null;
    _isLoadingWeekDeepDive = false;
    _activeActivityId = null;
    _activeActivityDetail = null;
    _isLoadingActivityDetail = false;
    _trendsData = null;
    _trendsError = null;
    _isLoadingTrends = false;
    _auditLogs = [];
    _lastSyncedAt = null;
    _syncStatus = SyncStatus.idle;
    _syncBannerText = '等待同步';
    _toastMessage = null;
    agentController?.clearThread(clearContexts: true);
  }

  void _onSyncEvent(SyncStreamEvent event) {
    if (_disposed || !_hasDataAccess) return;
    switch (event.type) {
      case 'sync.started':
        _syncStatus = SyncStatus.syncing;
        _syncBannerText = event.message ?? '同步中…';
        notifyListeners();
        break;
      case 'sync.completed':
        _syncStatus = SyncStatus.synced;
        _lastSyncedAt = event.timestamp;
        _syncBannerText = isDevMode ? '示例数据' : '已同步';
        _refreshVisibleDataSilently();
        break;
      case 'data.updated':
        _syncStatus = SyncStatus.synced;
        _lastSyncedAt = event.timestamp;
        _syncBannerText = isDevMode ? '示例数据' : '已同步';
        _refreshVisibleDataSilently();
        break;
      case 'sync.error':
      case 'sync.failed':
        _syncStatus = SyncStatus.error;
        _syncBannerText = event.message ?? '同步异常';
        notifyListeners();
        break;
    }
  }

  Future<void> _refreshVisibleDataSilently() async {
    if (_disposed || !_hasDataAccess) return;
    final revision = _accountRevision;
    final loadedCount = _weeks.isEmpty ? 4 : _weeks.length;
    final rangeEnd = _rangeEndWeek;
    try {
      final weeks = await sportsRepository.fetchWeeks(
        count: loadedCount,
        endWeek: rangeEnd,
        fetchPolicy: FetchPolicy.cacheOnly,
      );
      final audit = await sportsRepository.fetchAuditLogs();
      if (!_isCurrent(revision)) return;
      if (_rangeEndWeek == rangeEnd && _weeks.length <= loadedCount) {
        _weeks = weeks;
        if (rangeEnd == null) _currentWeekStart = weeks.firstOrNull?.weekStart;
      }
      _auditLogs = audit;
      notifyListeners();
      if (_activeActivityId case final id?) {
        final detail = await sportsRepository.fetchActivityDetail(id);
        if (!_isCurrent(revision)) return;
        if (_activeActivityId == id) _activeActivityDetail = detail;
      } else if (_activeWeekDeepDiveStart case final week?) {
        final detail = await sportsRepository.fetchWeekDeepDive(week);
        if (!_isCurrent(revision)) return;
        if (_activeWeekDeepDiveStart == week) _activeWeekDeepDive = detail;
      }
      if (_destination == PrimaryNavDestination.trends && !_isLoadingTrends) {
        await loadTrends();
      } else {
        notifyListeners();
      }
    } catch (error) {
      if (_isCurrent(revision)) _showToast(_errorMessage(error, '无法刷新本地数据。'));
    }
  }

  Future<void> triggerSync({String mode = 'manual'}) async {
    if (_disposed || !_hasDataAccess || _syncStatus == SyncStatus.syncing) {
      return;
    }
    final revision = _accountRevision;
    _syncStatus = SyncStatus.syncing;
    _syncBannerText = isDevMode ? '刷新示例数据…' : '同步中…';
    notifyListeners();
    try {
      await sportsRepository.triggerSync(mode: mode);
    } catch (error) {
      if (!_isCurrent(revision)) return;
      _syncStatus = SyncStatus.error;
      _syncBannerText = _errorMessage(error, '同步失败，请重试。');
      notifyListeners();
    }
  }

  // ---- Navigation ----

  void selectDestination(PrimaryNavDestination next) {
    _destination = next;
    if (next == PrimaryNavDestination.aiCoach && supportsAiCoach) {
      _aiFullScreen = true;
      _aiSidebarOpen = false;
    } else {
      _aiFullScreen = false;
    }
    if (next == PrimaryNavDestination.weeks) {
      _activeWeekDeepDiveStart = null;
      _activeActivityId = null;
    } else if (next == PrimaryNavDestination.trends && _trendsData == null) {
      loadTrends();
    } else if (next == PrimaryNavDestination.settings) {
      _refreshAuditLogs();
    }
    notifyListeners();
  }

  void toggleAiSidebar() {
    if (!supportsAiCoach) return;
    if (!capabilities.isDesktop) {
      setAiFullScreen(true);
      return;
    }
    if (_aiFullScreen) {
      _aiFullScreen = false;
      _destination = PrimaryNavDestination.weeks;
      _aiSidebarOpen = true;
    } else {
      _aiSidebarOpen = !_aiSidebarOpen;
    }
    notifyListeners();
  }

  void setAiFullScreen(bool value) {
    if (!supportsAiCoach) return;
    _aiFullScreen = value;
    if (value) {
      _destination = PrimaryNavDestination.aiCoach;
      _aiSidebarOpen = false;
    } else {
      _destination = PrimaryNavDestination.weeks;
      _aiSidebarOpen = capabilities.isDesktop;
    }
    notifyListeners();
  }

  void selectSettingsTab(SettingsTab tab) {
    _settingsTab = tab;
    _refreshAuditLogs();
    notifyListeners();
  }

  void openDeepSeekSettings() {
    _settingsTab = SettingsTab.sync;
    selectDestination(PrimaryNavDestination.settings);
  }

  Future<void> _refreshAuditLogs() async {
    if (!_hasDataAccess) return;
    final revision = _accountRevision;
    try {
      final entries = await sportsRepository.fetchAuditLogs();
      if (!_isCurrent(revision)) return;
      _auditLogs = entries;
      notifyListeners();
    } catch (error) {
      if (_isCurrent(revision)) _showToast(_errorMessage(error, '无法读取操作记录。'));
    }
  }

  // ---- Weekly Dashboard Actions ----

  void setFocusedWeekIndex(int index) {
    if (_weeks.isEmpty) return;
    _focusedWeekIndex = index.clamp(0, _weeks.length - 1);
    final week = _weeks[_focusedWeekIndex];
    agentController?.syncPrimaryContext(
      AgentContextChip(
        type: AgentContextType.week,
        id: week.weekStart,
        label: week.weekCode,
        subtitle: '${week.weekStart} ~ ${week.weekEnd}',
      ),
    );
    notifyListeners();
  }

  Future<void> stepToPreviousWeek() async {
    if (_focusedWeekIndex + 1 >= _weeks.length) {
      await loadMoreHistoricalWeeks();
    }
    if (_focusedWeekIndex + 1 < _weeks.length) {
      setFocusedWeekIndex(_focusedWeekIndex + 1);
    }
  }

  Future<void> stepToNextWeek() async {
    if (!canStepToNextWeek) return;
    if (_focusedWeekIndex > 0) {
      setFocusedWeekIndex(_focusedWeekIndex - 1);
      return;
    }

    final revision = _accountRevision;
    final next = _shiftWeek(_weeks.first.weekStart, 1);
    _isLoadingMoreWeeks = true;
    notifyListeners();
    try {
      final weeks = await sportsRepository.fetchWeeks(
        endWeek: next,
        count: 1,
        fetchPolicy: FetchPolicy.ensure,
      );
      if (!_isCurrent(revision) || weeks.isEmpty) return;
      _rangeEndWeek = next;
      _weeks = [...weeks, ..._weeks];
      setFocusedWeekIndex(0);
    } catch (error) {
      if (_isCurrent(revision)) _showToast(_errorMessage(error, '无法加载下周。'));
    } finally {
      if (_isCurrent(revision)) {
        _isLoadingMoreWeeks = false;
        notifyListeners();
      }
    }
  }

  void jumpToCurrentWeek() {
    final index = _weeks.indexWhere(
      (week) => week.weekStart == _currentWeekStart,
    );
    setFocusedWeekIndex(index < 0 ? 0 : index);
  }

  static String _shiftWeek(String day, int weeks) {
    final date = DateTime.parse(day);
    return SigmaFormatters.formatIsoDate(
      DateTime(date.year, date.month, date.day + 7 * weeks),
    );
  }

  /// Lazy historical pagination (`fetch_policy=ensure`) when scrolling past cached weeks.
  Future<void> loadMoreHistoricalWeeks({int batch = 4}) async {
    if (_isLoadingMoreWeeks || !_hasMoreHistoricalWeeks || _weeks.isEmpty) {
      return;
    }
    _isLoadingMoreWeeks = true;
    notifyListeners();

    final revision = _accountRevision;
    final currentLen = _weeks.length;
    try {
      final allUpToNext = await sportsRepository.fetchWeeks(
        count: currentLen + batch,
        endWeek: _rangeEndWeek,
        fetchPolicy: FetchPolicy.ensure,
      );
      if (!_isCurrent(revision)) return;
      if (allUpToNext.length <= currentLen) {
        _hasMoreHistoricalWeeks = false;
      } else {
        _weeks = allUpToNext;
      }
    } catch (error) {
      if (_isCurrent(revision)) _showToast(_errorMessage(error, '无法加载历史周。'));
    } finally {
      if (_isCurrent(revision)) {
        _isLoadingMoreWeeks = false;
        notifyListeners();
      }
    }
  }

  // ---- Deep-Dive Navigation ----

  Future<void> openWeekDeepDive(String weekStart) async {
    if (!_hasDataAccess) return;
    final revision = _accountRevision;
    _destination = PrimaryNavDestination.weeks;
    _aiFullScreen = false;
    _activeActivityId = null;
    _activeWeekDeepDiveStart = weekStart;
    _activeWeekDeepDive = null;
    _isLoadingWeekDeepDive = true;
    notifyListeners();

    try {
      final detail = await sportsRepository.fetchWeekDeepDive(
        weekStart,
        compareBaselineWeeks: 4,
      );
      if (!_isCurrent(revision) || _activeWeekDeepDiveStart != weekStart) {
        return;
      }
      _activeWeekDeepDive = detail;
      final w = detail.week;
      final placeholder = _weeks.indexWhere(
        (week) => week.isPlaceholder && week.weekStart == w.weekStart,
      );
      if (placeholder != -1) _weeks[placeholder] = w;
      agentController?.syncPrimaryContext(
        AgentContextChip(
          type: AgentContextType.week,
          id: w.weekStart,
          label: w.weekCode,
          subtitle: '单周深度分析',
        ),
      );
    } catch (error) {
      if (!_isCurrent(revision) || _activeWeekDeepDiveStart != weekStart) {
        return;
      }
      _activeWeekDeepDiveStart = null;
      _showToast(_errorMessage(error, '无法读取 $weekStart 开始的周数据。'));
    } finally {
      if (_isCurrent(revision) &&
          (_activeWeekDeepDiveStart == null ||
              _activeWeekDeepDiveStart == weekStart)) {
        _isLoadingWeekDeepDive = false;
        notifyListeners();
      }
    }
  }

  Future<void> openActivityDeepDive(String activityId) async {
    if (!_hasDataAccess) return;
    final revision = _accountRevision;
    _destination = PrimaryNavDestination.weeks;
    _aiFullScreen = false;
    _activeActivityId = activityId;
    _activeActivityDetail = null;
    _isLoadingActivityDetail = true;
    notifyListeners();

    try {
      final detail = await sportsRepository.fetchActivityDetail(
        activityId,
        includeIntervals: true,
        includeStreams: true,
      );
      if (!_isCurrent(revision) || _activeActivityId != activityId) return;
      _activeActivityDetail = detail;
      final act = detail.summary;
      agentController?.syncPrimaryContext(
        AgentContextChip(
          type: AgentContextType.activity,
          id: act.id,
          label: act.title,
          subtitle: act.date,
        ),
      );
    } catch (error) {
      if (!_isCurrent(revision) || _activeActivityId != activityId) return;
      _activeActivityId = null;
      _showToast(_errorMessage(error, '无法读取这项活动。'));
    } finally {
      if (_isCurrent(revision) &&
          (_activeActivityId == null || _activeActivityId == activityId)) {
        _isLoadingActivityDetail = false;
        notifyListeners();
      }
    }
  }

  void closeDeepDive() {
    if (_activeActivityId != null) {
      _activeActivityId = null;
    } else if (_activeWeekDeepDiveStart != null) {
      _activeWeekDeepDiveStart = null;
    }
    notifyListeners();
  }

  // ---- Trends ----

  Future<void> loadTrends({int? windowWeeks}) async {
    if (!_hasDataAccess) return;
    if (windowWeeks != null) _trendsWindowWeeks = windowWeeks;
    final requestedWeeks = _trendsWindowWeeks;
    final revision = _accountRevision;
    bool currentRequest() =>
        _isCurrent(revision) && _trendsWindowWeeks == requestedWeeks;
    _trendsError = null;
    _isLoadingTrends = true;
    notifyListeners();
    try {
      final data = await sportsRepository.fetchTrends(
        windowWeeks: requestedWeeks,
      );
      if (currentRequest()) _trendsData = data;
    } catch (error) {
      if (currentRequest()) {
        _trendsError = _errorMessage(error, '无法加载训练趋势。');
      }
    } finally {
      if (currentRequest()) {
        _isLoadingTrends = false;
        notifyListeners();
      }
    }
  }

  void setCurveWindowDays(int days) {
    _curveWindowDays = days;
    notifyListeners();
  }

  // ---- User R&W Mutations ----

  Future<bool> saveWellness(String date, WellnessEntry entry) => _saveSports(
    () => sportsRepository.upsertWellness(date, entry),
    '已保存 $date 恢复记录$_saveDestination',
  );

  Future<bool> createEvent(CalendarEvent event) => _saveSports(
    () => sportsRepository.createCalendarEvent(event),
    '已新增「${event.title}」$_saveDestination',
  );

  Future<bool> updateEvent(String eventId, CalendarEvent event) => _saveSports(
    () => sportsRepository.updateCalendarEvent(eventId, event),
    '已更新「${event.title}」$_saveDestination',
  );

  Future<bool> deleteEvent(String eventId) => _saveSports(
    () => sportsRepository.deleteCalendarEvent(eventId),
    '已删除计划条目$_saveDestination',
  );

  Future<bool> updateActivity(String activityId, ActivityUpdatePatch patch) =>
      _saveSports(
        () => sportsRepository.updateActivity(activityId, patch),
        '已更新活动复盘$_saveDestination',
      );

  Future<bool> _saveSports(
    Future<void> Function() mutate,
    String message,
  ) async {
    if (!_hasDataAccess) return false;
    final revision = _accountRevision;
    try {
      await mutate();
      if (!_isCurrent(revision)) return false;
      _showToast(message);
      return true;
    } catch (error) {
      if (_isCurrent(revision)) {
        _showToast(_errorMessage(error, '保存失败，请刷新记录后检查结果。'));
      }
      return false;
    }
  }

  String _errorMessage(Object error, String fallback) => switch (error) {
    IntervalsApiException(:final message) => message,
    IntervalsRepositoryException(:final message) => message,
    StateError(:final message) => message,
    _ => fallback,
  };

  String get _saveDestination => isDevMode ? '（示例数据）' : '并写透 Intervals.icu';

  // ---- AI Coach Shortcuts ----

  Future<List<AgentContextChip>> findTrainingContexts(String query) async {
    if (!_hasDataAccess) return const [];
    final revision = _accountRevision;
    final exactDate = exactMentionDate(query);
    final day = exactDate == null ? null : DateTime.parse(exactDate);
    final monday = day == null
        ? null
        : SigmaFormatters.formatIsoDate(
            day.subtract(Duration(days: day.weekday - DateTime.monday)),
          );
    final cached = await sportsRepository.fetchWeeks(
      endWeek: monday,
      count: monday == null ? 52 : 1,
    );
    if (!_isCurrent(revision)) return const [];
    final results = searchTrainingContexts([...cached, ..._weeks], query);
    if (monday == null || results.isNotEmpty) return results;

    final loaded = await sportsRepository.fetchWeeks(
      endWeek: monday,
      count: 1,
      fetchPolicy: FetchPolicy.ensure,
    );
    return _isCurrent(revision)
        ? searchTrainingContexts(loaded, query)
        : const [];
  }

  Future<void> requestAiWeekReview(WeekSummary week) async {
    if (!supportsAiCoach) return;
    _openCoach();
    final chip = AgentContextChip(
      type: AgentContextType.week,
      id: week.weekStart,
      label: week.weekCode,
      subtitle: '${week.weekStart} ~ ${week.weekEnd}',
    );
    agentController!.syncPrimaryContext(chip);
    await agentController!.sendPrompt(
      '请复盘 ${week.weekCode}（${week.weekStart} ~ ${week.weekEnd}）的实际与计划 TSS、'
      '训练消耗、强度分布和 HRV 恢复，并给出下周建议。',
    );
  }

  Future<void> requestAiActivityReview(ActivitySummary activity) async {
    if (!supportsAiCoach) return;
    _openCoach();
    // A single activity review must not inherit a previous week or mention.
    agentController!.clearThread(clearContexts: true);
    final chip = AgentContextChip(
      type: AgentContextType.activity,
      id: activity.id,
      label: activity.title,
      subtitle: '${activity.date} · ${activity.sport.labelZh}',
    );
    agentController!.syncPrimaryContext(chip);
    await agentController!.sendPrompt(
      '请只复盘「${activity.title}」（${activity.date}，${activity.sport.labelZh}）。'
      '只使用这次活动的记录，不分析周训练、其他活动或历史趋势。'
      '请用 2–3 句、最多 120 个汉字，依次说明训练判断、一个关键指标观察和一条下一步建议。'
      '缺少判断所需的数据时简要说明。仅分析，不提出写入。',
    );
  }

  void _openCoach() {
    if (capabilities.isDesktop) {
      _aiSidebarOpen = true;
      notifyListeners();
    } else {
      setAiFullScreen(true);
    }
  }

  Future<void> _handleApprovalWriteThrough(
    WriteApprovalRequest request,
    Map<String, dynamic> effectiveParams,
  ) async {
    final revision = _accountRevision;
    void checkAccount() {
      if (!_isCurrent(revision) || !_hasDataAccess || _isConnectingIntervals) {
        throw StateError('账户已变更，请重新生成提案。');
      }
    }

    checkAccount();
    if (request.targetEventId != null) {
      final targetDate = DateTime.parse(request.targetDate);
      final monday = DateTime(
        targetDate.year,
        targetDate.month,
        targetDate.day - targetDate.weekday + DateTime.monday,
      );
      final detail = await sportsRepository.fetchWeekDeepDive(
        SigmaFormatters.formatIsoDate(monday),
        compareBaselineWeeks: 0,
      );
      final event = detail.week.days
          .expand((day) => day.plannedEvents)
          .where((event) => event.id == request.targetEventId)
          .firstOrNull;
      if (event == null ||
          event.type != CalendarEventType.plannedWorkout ||
          event.date != request.targetDate) {
        throw StateError('课表已变更，请重新生成提案。');
      }
      final before = {
        'title': event.title,
        'duration_min': event.plannedDurationSeconds ~/ 60,
        'planned_load': event.plannedLoad,
        'target_zone': event.targetZone.code,
      };
      if (request.expectedValues.entries.any(
        (entry) => before[entry.key] != entry.value,
      )) {
        throw StateError('课表已变更，请重新生成提案。');
      }
      final durationMin = effectiveParams['duration_min'];
      final load = effectiveParams['planned_load'];
      final title = effectiveParams['title']?.toString().trim();
      final zoneCode = effectiveParams['target_zone']?.toString().toUpperCase();
      final zone = IntensityZone.values
          .where((z) => z.code == zoneCode)
          .firstOrNull;
      if ((durationMin != null && (durationMin is! int || durationMin <= 0)) ||
          (load != null && (load is! int || load < 0)) ||
          (title != null && title.isEmpty) ||
          (zoneCode != null && zone == null)) {
        throw StateError('请检查课表名称、时长、负荷和区间。');
      }
      checkAccount();
      final updated = event.copyWith(
        title: title,
        plannedDurationSeconds: durationMin is int ? durationMin * 60 : null,
        plannedLoad: load,
        targetZone: zone,
      );
      if (intervalsRepository case final intervals?) {
        await intervals.updateCalendarEvent(
          event.id,
          updated,
          actor: 'agent',
          expectedDate: request.targetDate,
          expectedValues: request.expectedValues,
        );
      } else {
        await sportsRepository.updateCalendarEvent(
          event.id,
          updated,
          actor: 'agent',
        );
      }
      if (_isCurrent(revision)) {
        _showToast('审批通过，已更新课表$_saveDestination');
      }
    } else if (request.targetActivityId != null) {
      final appendedNote = effectiveParams['notes']?.toString().trim() ?? '';
      if (appendedNote.isEmpty) throw StateError('请输入活动笔记。');
      final activityId = request.targetActivityId!;
      if (intervalsRepository case final intervals?) {
        await intervals.appendCoachNote(activityId, appendedNote);
      } else {
        final detail = await sportsRepository.fetchActivityDetail(activityId);
        final combined = detail.summary.notes.isEmpty
            ? appendedNote
            : '${detail.summary.notes}\n\n$appendedNote';
        checkAccount();
        await sportsRepository.updateActivity(
          activityId,
          ActivityUpdatePatch(notes: combined),
          actor: 'agent',
        );
      }
      if (_isCurrent(revision)) {
        _showToast('审批通过，已将 AI 复盘摘要写回活动笔记');
      }
    }
  }

  // ---- Deep Link Dispatcher (Section 3.1) ----

  Future<bool> handleDeepLink(String rawUri) async {
    final target = DeepLinkParser.parse(rawUri);
    if (target == null) return false;
    _lastDeepLink = rawUri;

    switch (target) {
      case WeeksDashboardLink():
        selectDestination(PrimaryNavDestination.weeks);
        return true;
      case WeekDeepDiveLink(:final weekStart):
        await openWeekDeepDive(weekStart);
        return _activeWeekDeepDiveStart == weekStart;
      case ActivityDeepDiveLink(:final activityId):
        await openActivityDeepDive(activityId);
        return _activeActivityId == activityId && _activeActivityDetail != null;
      case TrendsLink():
        selectDestination(PrimaryNavDestination.trends);
        return true;
      case AgentChatLink(:final weekStart, :final activityId):
        if (!supportsAiCoach) return false;
        if (_hasDataAccess && weekStart != null && weekStart.isNotEmpty) {
          agentController?.attachContext(
            AgentContextChip(
              type: AgentContextType.week,
              id: weekStart,
              label: weekStart,
            ),
          );
        }
        if (_hasDataAccess && activityId != null && activityId.isNotEmpty) {
          agentController?.attachContext(
            AgentContextChip(
              type: AgentContextType.activity,
              id: activityId,
              label: activityId,
            ),
          );
        }
        _openCoach();
        return true;
      case AgentApprovalLink(:final approvalId):
        if (!supportsAiCoach) return false;
        agentController?.focusApproval(approvalId);
        _openCoach();
        return true;
      case SettingsLink(:final tab):
        _destination = PrimaryNavDestination.settings;
        _aiFullScreen = false;
        _settingsTab = tab;
        await _refreshAuditLogs();
        notifyListeners();
        return true;
    }
  }

  void _showToast(String msg) {
    _toastMessage = msg;
    notifyListeners();
  }

  void clearToast() {
    _toastMessage = null;
  }

  @override
  void dispose() {
    _disposed = true;
    _syncSub?.cancel();
    sportsRepository.dispose();
    super.dispose();
  }
}
