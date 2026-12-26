import 'package:flutter_test/flutter_test.dart';
import 'package:sports_sigma_app/src/models/activity.dart';
import 'package:sports_sigma_app/src/models/enums.dart';
import 'package:sports_sigma_app/src/repositories/sports_repository.dart';

void main() {
  late DevSportsRepository repository;

  setUp(() {
    repository = DevSportsRepository(simulatedDelay: Duration.zero);
    addTearDown(repository.dispose);
  });

  test('loads only requested sample weeks and warms the local cache', () async {
    expect(await repository.fetchWeeks(count: 8), hasLength(4));
    expect(
      await repository.fetchWeeks(count: 8, fetchPolicy: FetchPolicy.ensure),
      hasLength(8),
    );
    expect(await repository.fetchWeeks(count: 8), hasLength(8));
    expect(await repository.fetchWeeks(endWeek: '2030-01-07'), isEmpty);
    await expectLater(
      repository.fetchWeekDeepDive('2030-01-07'),
      throwsStateError,
    );
  });

  test(
    'preserves the event if a move fails and rejects a stale approval',
    () async {
      const weekStart = '2026-12-07';
      const eventId = 'evt_20261213_plan';
      final before = (await repository.fetchWeekDeepDive(weekStart)).week;
      final event = before.days.last.plannedEvents.single;

      await expectLater(
        repository.updateCalendarEvent(
          eventId,
          event.copyWith(date: '2030-01-07'),
        ),
        throwsStateError,
      );
      final afterBadMove = (await repository.fetchWeekDeepDive(weekStart)).week;
      expect(afterBadMove.days.last.plannedEvents.single, same(event));
      expect(afterBadMove.plannedLoad, before.plannedLoad);

      await repository.deleteCalendarEvent(eventId);
      final afterDelete = (await repository.fetchWeekDeepDive(weekStart)).week;
      final auditCount = (await repository.fetchAuditLogs()).length;
      expect(afterDelete.plannedLoad, before.plannedLoad - event.plannedLoad);
      await expectLater(
        repository.updateCalendarEvent(eventId, event, actor: 'agent'),
        throwsStateError,
      );
      final afterStaleApproval = (await repository.fetchWeekDeepDive(weekStart))
          .week;
      expect(afterStaleApproval.days.last.plannedEvents, isEmpty);
      expect(await repository.fetchAuditLogs(), hasLength(auditCount));
    },
  );

  test(
    'uses local agent audit entries and respects detail load flags',
    () async {
      const activityId = 'act_20261205_threshold_run';
      final detail = await repository.fetchActivityDetail(activityId);
      expect(detail.streams, isNotEmpty);
      expect(detail.intervals, isNotEmpty);

      final updateEvent = repository.watchSyncStream().first;
      await repository.updateActivity(
        activityId,
        const ActivityUpdatePatch(notes: '示例 AI 复盘'),
        actor: 'agent',
      );
      expect((await updateEvent).type, 'data.updated');

      final summaryOnly = await repository.fetchActivityDetail(
        activityId,
        includeIntervals: false,
        includeStreams: false,
      );
      expect(summaryOnly.summary.notes, '示例 AI 复盘');
      expect(summaryOnly.streams, isEmpty);
      expect(summaryOnly.intervals, isEmpty);
      final audit = (await repository.fetchAuditLogs()).first;
      expect(audit.actor, 'agent');
      expect(audit.status, '本地已记录');
    },
  );
}
