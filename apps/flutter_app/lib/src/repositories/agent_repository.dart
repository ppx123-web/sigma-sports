import 'dart:async';

import '../models/agent.dart';
import '../models/enums.dart';
import '../services/sse_client.dart';

/// Stream events emitted by Pi Agent (`POST /api/v1/agent/chat` SSE).
sealed class AgentStreamEvent {
  const AgentStreamEvent();
}

final class AgentToolStartEvent extends AgentStreamEvent {
  const AgentToolStartEvent({
    required this.traceId,
    required this.toolName,
    required this.description,
  });

  final String traceId;
  final String toolName;
  final String description;
}

final class AgentToolEndEvent extends AgentStreamEvent {
  const AgentToolEndEvent({required this.traceId, required this.resultSummary});

  final String traceId;
  final String resultSummary;
}

final class AgentTokenDeltaEvent extends AgentStreamEvent {
  const AgentTokenDeltaEvent(this.delta);
  final String delta;
}

final class AgentInsightCardsEvent extends AgentStreamEvent {
  const AgentInsightCardsEvent(this.cards);
  final List<CoachInsightCardData> cards;
}

final class AgentReferencesEvent extends AgentStreamEvent {
  const AgentReferencesEvent(this.references);
  final List<AgentReferenceBadge> references;
}

final class AgentApprovalRequiredEvent extends AgentStreamEvent {
  const AgentApprovalRequiredEvent(this.approval);
  final WriteApprovalRequest approval;
}

final class AgentDoneEvent extends AgentStreamEvent {
  const AgentDoneEvent();
}

class AgentRequestException implements Exception {
  const AgentRequestException(this.message, {this.outcomeUnknown = false});

  final String message;
  final bool outcomeUnknown;
}

/// Desktop-exclusive Agent repository abstraction (Section 3.3).
abstract class AgentRepository {
  Future<List<AgentModelInfo>> fetchModels();

  Stream<AgentStreamEvent> sendMessage({
    required String sessionId,
    required String prompt,
    required String modelId,
    List<AgentContextChip> contexts = const <AgentContextChip>[],
    List<AgentMessage> history = const <AgentMessage>[],
  });

  Future<void> abortGeneration(String sessionId);

  Future<void> resolveApproval(
    String approvalId, {
    required ApprovalStatus decision,
    Map<String, dynamic>? modifiedParams,
  });

  void dispose();
}

/// Talks to `/api/v1/agent/*` HTTP/SSE on the desktop sidecar, with an
/// interactive Sigma Coach simulation when the local sidecar is offline.
class LocalDaemonAgentRepository implements AgentRepository {
  LocalDaemonAgentRepository({
    Uri? baseUri,
    SseHttpClient? httpClient,
    bool Function()? isDaemonReady,
    this.simulatedStepDelay = const Duration(milliseconds: 220),
  }) : baseUri = baseUri ?? Uri.parse('http://127.0.0.1:18420'),
       _http = httpClient ?? SseHttpClient(),
       _isDaemonReady = isDaemonReady ?? (() => false);

  final Uri baseUri;
  final SseHttpClient _http;
  final bool Function() _isDaemonReady;
  final Duration simulatedStepDelay;

  final Set<String> _abortedSessions = <String>{};

  static const List<AgentModelInfo> _defaultModels = <AgentModelInfo>[
    AgentModelInfo(
      id: 'pi-coach-pro',
      displayName: 'Pi Coach · Pro',
      provider: 'Local Pi Agent',
      isDefault: true,
    ),
    AgentModelInfo(
      id: 'claude-sonnet-4',
      displayName: 'Claude Sonnet 4',
      provider: 'Anthropic via Sidecar',
    ),
    AgentModelInfo(
      id: 'gemini-2.5-pro',
      displayName: 'Gemini 2.5 Pro',
      provider: 'Google via Sidecar',
    ),
  ];

  @override
  Future<List<AgentModelInfo>> fetchModels() async {
    if (_isDaemonReady()) {
      try {
        final json = await _http.requestJson(
          'GET',
          baseUri.replace(path: '/api/v1/agent/models'),
        );
        final list = json?['models'] as List<dynamic>?;
        if (list != null && list.isNotEmpty) {
          return list
              .whereType<Map<String, dynamic>>()
              .map(AgentModelInfo.fromJson)
              .toList();
        }
      } catch (_) {}
    }
    return _defaultModels;
  }

  @override
  Stream<AgentStreamEvent> sendMessage({
    required String sessionId,
    required String prompt,
    required String modelId,
    List<AgentContextChip> contexts = const <AgentContextChip>[],
    List<AgentMessage> history = const <AgentMessage>[],
  }) async* {
    _abortedSessions.remove(sessionId);

    if (_isDaemonReady()) {
      try {
        final frames = _http.openSse(
          'POST',
          baseUri.replace(path: '/api/v1/agent/chat'),
          body: <String, dynamic>{
            'session_id': sessionId,
            'model': modelId,
            'prompt': prompt,
            'contexts': contexts
                .map(
                  (c) => <String, dynamic>{
                    'type': c.type.name,
                    'id': c.id,
                    'label': c.label,
                  },
                )
                .toList(),
          },
        );
        await for (final frame in frames) {
          if (_abortedSessions.contains(sessionId)) break;
          final payload = frame.tryDecodeJson() ?? <String, dynamic>{};
          switch (frame.event) {
            case 'tool.start':
              yield AgentToolStartEvent(
                traceId: payload['id']?.toString() ?? 'tool',
                toolName: payload['tool']?.toString() ?? 'query',
                description: payload['description']?.toString() ?? '正在调用工具…',
              );
              break;
            case 'tool.end':
              yield AgentToolEndEvent(
                traceId: payload['id']?.toString() ?? 'tool',
                resultSummary: payload['summary']?.toString() ?? '完成',
              );
              break;
            case 'token':
              yield AgentTokenDeltaEvent(payload['delta']?.toString() ?? '');
              break;
            case 'approval.required':
              yield AgentApprovalRequiredEvent(_parseApproval(payload));
              break;
            case 'done':
              yield const AgentDoneEvent();
              return;
          }
        }
        return;
      } catch (_) {
        // Fall through to rich local demo response.
      }
    }

    final isActivityReview =
        contexts.any((c) => c.type == AgentContextType.activity) ||
        prompt.contains('单次') ||
        prompt.contains('漂移');

    if (isActivityReview) {
      yield* _simulateActivityReview(sessionId, contexts);
    } else {
      yield* _simulateWeeklyReview(sessionId, prompt, contexts);
    }
  }

  Stream<AgentStreamEvent> _simulateWeeklyReview(
    String sessionId,
    String prompt,
    List<AgentContextChip> contexts,
  ) async* {
    yield const AgentToolStartEvent(
      traceId: 'tr_1',
      toolName: 'read_weeks',
      description: '正在读取 W46~W49 周看板与 HRV 恢复序列…',
    );
    if (simulatedStepDelay > Duration.zero) {
      await Future<void>.delayed(simulatedStepDelay);
    }
    if (_abortedSessions.contains(sessionId)) return;
    yield const AgentToolEndEvent(
      traceId: 'tr_1',
      resultSummary: '已获取 4 周负荷趋势（W49 512/560, TSB -7, HRV 63ms）',
    );

    yield const AgentToolStartEvent(
      traceId: 'tr_2',
      toolName: 'analyze_polarization',
      description: '正在比对本周 Z1~Z7 强度极化与 12/05 阈值跑基线…',
    );
    if (simulatedStepDelay > Duration.zero) {
      await Future<void>.delayed(simulatedStepDelay);
    }
    if (_abortedSessions.contains(sessionId)) return;
    yield const AgentToolEndEvent(
      traceId: 'tr_2',
      resultSummary: '有氧占比 77%，高强度 16%，周三 HRV 曾低至 58ms',
    );

    yield const AgentInsightCardsEvent(<CoachInsightCardData>[
      CoachInsightCardData(
        category: InsightCategory.highlight,
        headline: '有氧容量稳步抬升，阈值输出保持锐度',
        body: '本周完成 8h 45m / Load 512（目标完成率 91%），CTL 较上周上涨 +3.2 至 64。周二阈值跑与上周末的基准对比心率更稳，说明阈值耐力正在兑现。',
        references: <AgentReferenceBadge>[
          AgentReferenceBadge(
            label: '12/05 阈值跑',
            deepLink: 'sportsapp://activities/act_20261205_threshold_run',
          ),
          AgentReferenceBadge(
            label: '12/08 阈值间歇跑',
            deepLink: 'sportsapp://activities/act_20261208_threshold_run',
          ),
        ],
      ),
      CoachInsightCardData(
        category: InsightCategory.fatigue,
        headline: '连续高强度后出现短暂副交感抑制',
        body: '周三晨起 HRV 跌至 58ms（低于近 4 周均值 64.2ms），且周六长距离骑行最后 40 分钟有氧漂移升至 5.8%，当前 Form (TSB) 为 -7，已进入轻微过载边缘。',
        references: <AgentReferenceBadge>[
          AgentReferenceBadge(
            label: '12/12 周六长距离骑行',
            deepLink: 'sportsapp://activities/act_20261212_long_ride',
          ),
          AgentReferenceBadge(
            label: '2026-W49 深度分析',
            deepLink: 'sportsapp://weeks/2026-12-07',
          ),
        ],
      ),
      CoachInsightCardData(
        category: InsightCategory.recommendation,
        headline: '把周日收尾降为 Z2 稳态恢复，守住下周质量课',
        body: '建议将 12/13 计划课表负荷从 80 微调为 45 TSS 的纯 Z2 恢复骑行（60m），让 TSB 回正至 -2 左右，保证下周二的关键阈值课质量。',
      ),
    ]);

    const markdownChunks = <String>[
      '我已根据 **2026-W49** 实际完成负荷与晨起 HRV 波动，',
      '拟定了一条**低风险课表微调提案**。\n\n',
      '审批通过后将直接写透至 Intervals.icu 日历并记录到审计日志：',
    ];
    for (final chunk in markdownChunks) {
      if (_abortedSessions.contains(sessionId)) return;
      if (simulatedStepDelay > Duration.zero) {
        await Future<void>.delayed(simulatedStepDelay);
      }
      yield AgentTokenDeltaEvent(chunk);
    }

    yield const AgentApprovalRequiredEvent(
      WriteApprovalRequest(
        approvalId: 'apr_20261213_z2_adjust',
        operationType: 'PATCH /api/v1/events/evt_20261213_plan',
        title: '微调周日计划课表（降载保恢复）',
        summary: '将 12/13 原定 90m / 80 TSS 调整为 60m Z2 恢复骑行 / 45 TSS',
        riskLevel: ApprovalRiskLevel.low,
        targetDate: '2026-12-13',
        targetEventId: 'evt_20261213_plan',
        diffs: <ApprovalFieldDiff>[
          ApprovalFieldDiff(
            fieldKey: 'title',
            label: '课表名称',
            beforeValue: '计划 · Z2 有氧巩固',
            afterValue: '计划 · Z2 主动恢复骑行',
          ),
          ApprovalFieldDiff(
            fieldKey: 'duration_min',
            label: '计划时长',
            beforeValue: '90 min',
            afterValue: '60 min',
          ),
          ApprovalFieldDiff(
            fieldKey: 'planned_load',
            label: '目标负荷 (TSS)',
            beforeValue: '80 TSS',
            afterValue: '45 TSS',
          ),
        ],
        params: <String, dynamic>{
          'title': '计划 · Z2 主动恢复骑行',
          'duration_min': 60,
          'planned_load': 45,
          'target_zone': 'Z2',
        },
      ),
    );

    yield const AgentDoneEvent();
  }

  Stream<AgentStreamEvent> _simulateActivityReview(
    String sessionId,
    List<AgentContextChip> contexts,
  ) async* {
    final actChip = contexts.cast<AgentContextChip?>().firstWhere(
      (c) => c?.type == AgentContextType.activity,
      orElse: () => null,
    );
    final actId = actChip?.id ?? 'act_20261212_long_ride';
    final actLabel = actChip?.label ?? '周六长距离骑行';

    yield AgentToolStartEvent(
      traceId: 'tr_act_1',
      toolName: 'read_activity_streams',
      description: '正在解析「$actLabel」功率/心率漂移与分段衰减…',
    );
    if (simulatedStepDelay > Duration.zero) {
      await Future<void>.delayed(simulatedStepDelay);
    }
    if (_abortedSessions.contains(sessionId)) return;
    yield const AgentToolEndEvent(
      traceId: 'tr_act_1',
      resultSummary: '已分析 5 个分段与 96 组流式采样点',
    );

    yield AgentInsightCardsEvent(<CoachInsightCardData>[
      CoachInsightCardData(
        category: InsightCategory.highlight,
        headline: '前 2/3 课段配速与心率高度耦合',
        body: '主课段 #1 与 #2 输出极稳定，说明基础有氧效率已经成型，没有出现过早掉速。',
        references: <AgentReferenceBadge>[
          AgentReferenceBadge(
            label: actLabel,
            deepLink: 'sportsapp://activities/$actId',
          ),
        ],
      ),
      const CoachInsightCardData(
        category: InsightCategory.fatigue,
        headline: '后程心率漂移偏高，建议把补给前置',
        body: '尾段心率上漂超过 5%，结合 RPE 反馈看属于糖原与补水偏晚导致的末段衰减。',
      ),
    ]);

    yield const AgentTokenDeltaEvent(
      '我可以顺手把这份简洁复盘写回到本次活动的 Intervals.icu 笔记中，方便后续回顾：',
    );

    yield AgentApprovalRequiredEvent(
      WriteApprovalRequest(
        approvalId: 'apr_note_${DateTime.now().millisecondsSinceEpoch}',
        operationType: 'PATCH /api/v1/activities/$actId',
        title: '将 AI 复盘摘要写回活动笔记',
        summary: '在「$actLabel」的训练笔记末尾追加结构化复盘摘要',
        riskLevel: ApprovalRiskLevel.low,
        targetDate: '2026-12-12',
        targetActivityId: actId,
        diffs: const <ApprovalFieldDiff>[
          ApprovalFieldDiff(
            fieldKey: 'notes',
            label: '活动复盘笔记',
            beforeValue: '现有训练记录',
            afterValue: '[AI 复盘] 前段耦合极佳；尾段漂移偏高，下次长距离将碳水补给提前至 35min。',
          ),
        ],
        params: const <String, dynamic>{
          'notes': '[AI 复盘] 前段耦合极佳；尾段漂移偏高，下次长距离将碳水补给提前至 35min。',
        },
      ),
    );

    yield const AgentDoneEvent();
  }

  @override
  Future<void> abortGeneration(String sessionId) async {
    _abortedSessions.add(sessionId);
    if (_isDaemonReady()) {
      try {
        await _http.requestJson(
          'POST',
          baseUri.replace(path: '/api/v1/agent/abort'),
          body: <String, dynamic>{'session_id': sessionId},
        );
      } catch (_) {}
    }
  }

  @override
  Future<void> resolveApproval(
    String approvalId, {
    required ApprovalStatus decision,
    Map<String, dynamic>? modifiedParams,
  }) async {
    if (_isDaemonReady()) {
      try {
        await _http.requestJson(
          'POST',
          baseUri.replace(path: '/api/v1/agent/approvals/$approvalId/resolve'),
          body: <String, dynamic>{
            'decision': decision.wireValue,
            'params': ?modifiedParams,
          },
        );
      } catch (_) {}
    }
  }

  WriteApprovalRequest _parseApproval(Map<String, dynamic> json) {
    final rawDiffs = json['diffs'] as List<dynamic>? ?? const <dynamic>[];
    return WriteApprovalRequest(
      approvalId: json['approval_id']?.toString() ?? 'apr_remote',
      operationType: json['operation_type']?.toString() ?? 'PATCH',
      title: json['title']?.toString() ?? '写操作审批',
      summary: json['summary']?.toString() ?? '',
      riskLevel: ApprovalRiskLevel.fromWire(json['risk_level'] as String?),
      targetDate: json['target_date']?.toString() ?? '',
      targetEventId: json['target_event_id'] as String?,
      targetActivityId: json['target_activity_id'] as String?,
      diffs: rawDiffs
          .whereType<Map<String, dynamic>>()
          .map(
            (d) => ApprovalFieldDiff(
              fieldKey: d['field']?.toString() ?? '',
              label: d['label']?.toString() ?? '',
              beforeValue: d['before']?.toString() ?? '',
              afterValue: d['after']?.toString() ?? '',
            ),
          )
          .toList(),
      params: (json['params'] as Map<String, dynamic>?) ?? <String, dynamic>{},
    );
  }

  @override
  void dispose() {
    _http.close();
  }
}
