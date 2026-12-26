import 'dart:async';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sports_sigma_app/src/models/activity.dart';
import 'package:sports_sigma_app/src/models/agent.dart';
import 'package:sports_sigma_app/src/models/enums.dart';
import 'package:sports_sigma_app/src/repositories/deepseek_agent_repository.dart';
import 'package:sports_sigma_app/src/repositories/sports_repository.dart';
import 'package:sports_sigma_app/src/services/deepseek_credentials.dart';
import 'package:sports_sigma_app/src/state/agent_controller.dart';

void main() {
  test(
    'DeepSeek Flash reviews a week and follows up',
    () async {
      final key = Platform.environment['DEEPSEEK_API_KEY']?.trim();
      expect(
        key?.isNotEmpty,
        true,
        reason: 'Set DEEPSEEK_API_KEY in the shell.',
      );
      FlutterSecureStorage.setMockInitialValues({});
      final sports = DevSportsRepository(simulatedDelay: Duration.zero);
      addTearDown(sports.dispose);
      final coach = AgentController(
        repository: DeepSeekAgentRepository(
          credentials: DeepSeekCredentials(environmentKey: key),
          sportsRepository: sports,
        ),
      );
      addTearDown(coach.dispose);
      await coach.initialize();
      expect(coach.selectedModelId, DeepSeekAgentRepository.modelId);

      const weekStart = '2026-12-07';
      final week = (await sports.fetchWeekDeepDive(weekStart)).week;
      const weekContext = AgentContextChip(
        type: AgentContextType.week,
        id: weekStart,
        label: '测试训练周',
      );
      coach.syncPrimaryContext(weekContext);
      final review = await _review(
        coach,
        '复盘附带训练周的负荷、强度和恢复。'
        '列出实际负荷和计划负荷的原始数值，并写出实际减计划的带符号数值。',
      );
      expect(_reviewText(review), contains('${week.actualLoad}'));
      expect(_reviewText(review), contains('${week.plannedLoad}'));
      final loadGap = week.plannedLoad - week.actualLoad;
      expect(_reviewText(review), matches(RegExp('[-−]\\s*$loadGap')));
      expect(_reviewText(review), isNot(contains('周负荷高于计划')));
      expect(_reviewText(review), isNot(contains('实际负荷高于计划')));
      expect(
        review.toolTraces.map((trace) => trace.toolName),
        contains('get_weekly_dashboard'),
      );
      expect(
        review.references.map((reference) => reference.deepLink),
        contains('sportsapp://weeks/$weekStart'),
      );

      coach.removeContext(weekContext.key);
      final followUp = await _review(coach, '依据上一轮对话复述那一周的实际负荷和计划负荷。请直接用正文回答。');
      expect(_reviewText(followUp), contains('${week.actualLoad}'));
      expect(_reviewText(followUp), contains('${week.plannedLoad}'));

      coach.clearThread(clearContexts: true);
      coach.attachMention(
        const AgentContextChip(
          type: AgentContextType.day,
          id: '2026-12-08',
          label: '2026-12-08',
        ),
      );
      coach.attachMention(
        const AgentContextChip(
          type: AgentContextType.activity,
          id: 'act_20261210_vo2_ride',
          label: 'VO₂ 间歇骑行',
        ),
      );
      final comparison = await _review(
        coach,
        '报告所选日期的总负荷和单独所选活动的负荷。'
        '请用 DAY=<数字> 和 ACTIVITY=<数字> 各写一行，仅分析。',
      );
      expect(_reviewText(comparison), matches(RegExp(r'DAY\s*=\s*84\b')));
      expect(_reviewText(comparison), matches(RegExp(r'ACTIVITY\s*=\s*92\b')));
    },
    skip: Platform.environment['SIGMA_SMOKE_LIVE_AGENT'] != '1',
    timeout: const Timeout(Duration(minutes: 4)),
  );

  test(
    'DeepSeek Flash queries a two-month running history on request',
    () async {
      final key = Platform.environment['DEEPSEEK_API_KEY']?.trim();
      expect(
        key?.isNotEmpty,
        true,
        reason: 'Set DEEPSEEK_API_KEY in the shell.',
      );
      FlutterSecureStorage.setMockInitialValues({});
      final sports = DevSportsRepository(simulatedDelay: Duration.zero);
      addTearDown(sports.dispose);
      final coach = AgentController(
        repository: DeepSeekAgentRepository(
          credentials: DeepSeekCredentials(environmentKey: key),
          sportsRepository: sports,
          now: () => DateTime(2026, 12, 7),
        ),
      );
      addTearDown(coach.dispose);
      await coach.initialize();
      final expected = (await sports.fetchActivityHistory(
        '2026-10-07',
        '2026-12-07',
      )).activities.where((a) => a.sport == SportType.running).length;
      final reply = await _review(
        coach,
        '最近两个月一共跑了多少次？请直接查询历史，回复 COUNT=<实际次数>。',
      );
      expect(
        reply.toolTraces.map((t) => t.toolName),
        contains('query_training_history'),
      );
      expect(
        _reviewText(reply),
        matches(
          RegExp(
            r'COUNT\s*=\s*'
            '$expected'
            r'\b',
          ),
        ),
      );
    },
    skip: Platform.environment['SIGMA_SMOKE_LIVE_AGENT'] != '1',
  );

  const scenarios = [
    (
      id: 'act_20261208_threshold_run',
      label: '阈值间歇跑',
      metric: '对照工作段说明组间配速变化',
      evidence: '配速',
      value: r'4\s*[:：]\s*0[4-7]|24[4-7]',
    ),
    (
      id: 'fixture_lsd_run',
      label: 'LSD 长跑',
      metric: '引用记录中的解耦率，解释持续有氧的前后程稳定性',
      evidence: '解耦',
      value: r'6\.7\s*%',
    ),
    (
      id: 'act_20261210_vo2_ride',
      label: 'VO₂ 间歇骑行',
      metric: '列出骑行整场的原始平均功率，并用工作段解释后段功率变化',
      evidence: '功率',
      value: r'248\s*(?:[Ww]|瓦)',
    ),
    (
      id: 'fixture_pool_swim',
      label: '泳池耐力',
      metric: '将整场平均配速换算为每 100 米，并说明缺少哪些游泳指标',
      evidence: '100',
      value: r'2\s*[:：]\s*05|125\s*秒|2\s*分\s*0?5\s*秒',
    ),
    (
      id: 'act_20261212_core_strength',
      label: '核心与下肢力量',
      metric: '引用训练笔记中的动作，说明缺少哪些数据来判断训练量',
      evidence: '训练量',
      value: '单腿硬拉|保加利亚分腿蹲|抗旋',
    ),
  ];
  for (final scenario in scenarios) {
    test('DeepSeek Flash analyzes ${scenario.label}', () async {
      final key = Platform.environment['DEEPSEEK_API_KEY']?.trim();
      expect(
        key?.isNotEmpty,
        true,
        reason: 'Set DEEPSEEK_API_KEY in the shell.',
      );
      FlutterSecureStorage.setMockInitialValues({});
      final sports = _ActivitySmokeRepository();
      addTearDown(sports.dispose);
      final coach = AgentController(
        repository: DeepSeekAgentRepository(
          credentials: DeepSeekCredentials(environmentKey: key),
          sportsRepository: sports,
        ),
      );
      addTearDown(coach.dispose);
      await coach.initialize();
      final activity = (await sports.fetchActivityDetail(scenario.id)).summary;
      coach.syncPrimaryContext(
        AgentContextChip(
          type: AgentContextType.activity,
          id: activity.id,
          label: activity.title,
        ),
      );
      final detail = await _review(
        coach,
        '请用中文正文单次复盘本次活动。写出原始训练负荷。'
        '${scenario.metric}。仅分析。',
      );
      final content = _reviewText(detail);
      expect(
        content,
        matches(
          RegExp(
            r'\b'
            '${activity.trainingLoad}'
            r'\b',
          ),
        ),
      );
      expect(content, contains(scenario.evidence));
      expect(content, matches(RegExp(scenario.value)));
      expect(detail.approval, isNull);
      expect(
        detail.toolTraces.map((trace) => trace.toolName),
        contains('get_activity_detail'),
      );
      expect(
        detail.references.map((reference) => reference.deepLink),
        contains('sportsapp://activities/${activity.id}'),
      );
    }, skip: Platform.environment['SIGMA_SMOKE_LIVE_AGENT'] != '1');
  }
}

class _ActivitySmokeRepository extends DevSportsRepository {
  _ActivitySmokeRepository() : super(simulatedDelay: Duration.zero);

  @override
  Future<ActivityDetail> fetchActivityDetail(
    String activityId, {
    bool includeIntervals = true,
    bool includeStreams = true,
  }) async {
    final summary = switch (activityId) {
      'fixture_lsd_run' => const ActivitySummary(
        id: 'fixture_lsd_run',
        date: '2026-12-05',
        title: 'LSD 稳态长跑',
        sport: SportType.running,
        durationSeconds: 6600,
        distanceKm: 18,
        trainingLoad: 137,
        primaryZone: IntensityZone.z2,
        avgHr: 143,
        avgPaceSecPerKm: 367,
        decouplingPct: 6.7,
        tags: ['LSD', '长距离'],
      ),
      'fixture_pool_swim' => const ActivitySummary(
        id: 'fixture_pool_swim',
        date: '2026-12-06',
        title: '泳池持续有氧',
        sport: SportType.swimming,
        durationSeconds: 2500,
        distanceKm: 2,
        trainingLoad: 59,
        primaryZone: IntensityZone.z2,
        avgPaceSecPerKm: 1250,
      ),
      _ => null,
    };
    if (summary == null) {
      return super.fetchActivityDetail(
        activityId,
        includeIntervals: includeIntervals,
        includeStreams: includeStreams,
      );
    }
    return ActivityDetail(
      summary: summary,
      intervals: const [],
      streams: summary.sport != SportType.running || !includeStreams
          ? const []
          : const [
              ActivityStreamPoint(
                elapsedSeconds: 1200,
                heartRate: 138,
                paceSecPerKm: 368,
              ),
              ActivityStreamPoint(
                elapsedSeconds: 4500,
                heartRate: 148,
                paceSecPerKm: 369,
              ),
            ],
      hrZones: summary.sport == SportType.running
          ? const {IntensityZone.z1: 660, IntensityZone.z2: 5940}
          : const {},
      powerZones: const {},
      paceZones: const {},
    );
  }
}

Future<AgentMessage> _review(AgentController controller, String prompt) async {
  final settled = Completer<void>();
  void notify() {
    if (!controller.isStreaming && !settled.isCompleted) settled.complete();
  }

  controller.addListener(notify);
  try {
    await controller.sendPrompt(prompt);
    await settled.future.timeout(const Duration(seconds: 70));
    final reply = controller.messages.last;
    expect(reply.error, isNull);
    expect(_reviewText(reply).trim(), isNotEmpty);
    return reply;
  } on TimeoutException {
    await controller.abort();
    rethrow;
  } finally {
    controller.removeListener(notify);
  }
}

String _reviewText(AgentMessage message) => [
  message.content,
  for (final insight in message.insightCards)
    '${insight.headline}\n${insight.body}',
].join('\n');
