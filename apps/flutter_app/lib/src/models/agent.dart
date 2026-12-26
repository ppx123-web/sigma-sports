import 'enums.dart';

class AgentModelInfo {
  const AgentModelInfo({
    required this.id,
    required this.displayName,
    required this.provider,
    this.isDefault = false,
  });

  final String id;
  final String displayName;
  final String provider;
  final bool isDefault;

  factory AgentModelInfo.fromJson(Map<String, dynamic> json) {
    return AgentModelInfo(
      id: json['id'].toString(),
      displayName: json['display_name'] as String? ?? json['id'].toString(),
      provider: json['provider'] as String? ?? 'local',
      isDefault: json['is_default'] as bool? ?? false,
    );
  }
}

enum AgentContextType { week, day, activity }

class AgentContextChip {
  const AgentContextChip({
    required this.type,
    required this.id,
    required this.label,
    this.subtitle,
  });

  final AgentContextType type;
  final String id;
  final String label;
  final String? subtitle;

  String get key => '${type.name}:$id';
}

class AgentToolTrace {
  const AgentToolTrace({
    required this.id,
    required this.toolName,
    required this.description,
    required this.isRunning,
    this.resultSummary,
  });

  final String id;
  final String toolName;
  final String description;
  final bool isRunning;
  final String? resultSummary;

  AgentToolTrace copyWith({bool? isRunning, String? resultSummary}) {
    return AgentToolTrace(
      id: id,
      toolName: toolName,
      description: description,
      isRunning: isRunning ?? this.isRunning,
      resultSummary: resultSummary ?? this.resultSummary,
    );
  }
}

class AgentReferenceBadge {
  const AgentReferenceBadge({required this.label, required this.deepLink});

  final String label;
  final String deepLink;
}

enum InsightCategory {
  highlight('本周亮点'),
  fatigue('疲劳提醒'),
  recommendation('下周建议');

  const InsightCategory(this.labelZh);
  final String labelZh;
}

class CoachInsightCardData {
  const CoachInsightCardData({
    required this.category,
    required this.headline,
    required this.body,
    this.references = const <AgentReferenceBadge>[],
  });

  final InsightCategory category;
  final String headline;
  final String body;
  final List<AgentReferenceBadge> references;
}

class ApprovalFieldDiff {
  const ApprovalFieldDiff({
    required this.fieldKey,
    required this.label,
    required this.beforeValue,
    required this.afterValue,
  });

  final String fieldKey;
  final String label;
  final String beforeValue;
  final String afterValue;
}

class WriteApprovalRequest {
  const WriteApprovalRequest({
    required this.approvalId,
    required this.operationType,
    required this.title,
    required this.summary,
    required this.riskLevel,
    required this.targetDate,
    required this.diffs,
    required this.params,
    this.expectedValues = const <String, dynamic>{},
    this.status = ApprovalStatus.pending,
    this.targetEventId,
    this.targetActivityId,
  });

  final String approvalId;
  final String operationType;
  final String title;
  final String summary;
  final ApprovalRiskLevel riskLevel;
  final String targetDate;
  final List<ApprovalFieldDiff> diffs;
  final Map<String, dynamic> params;
  final Map<String, dynamic> expectedValues;
  final ApprovalStatus status;
  final String? targetEventId;
  final String? targetActivityId;

  WriteApprovalRequest copyWith({
    ApprovalStatus? status,
    Map<String, dynamic>? params,
    List<ApprovalFieldDiff>? diffs,
  }) {
    return WriteApprovalRequest(
      approvalId: approvalId,
      operationType: operationType,
      title: title,
      summary: summary,
      riskLevel: riskLevel,
      targetDate: targetDate,
      diffs: diffs ?? this.diffs,
      params: params ?? this.params,
      expectedValues: expectedValues,
      status: status ?? this.status,
      targetEventId: targetEventId,
      targetActivityId: targetActivityId,
    );
  }
}

enum AgentMessageRole { user, assistant }

class AgentMessage {
  const AgentMessage({
    required this.id,
    required this.role,
    required this.content,
    required this.createdAt,
    this.isStreaming = false,
    this.toolTraces = const <AgentToolTrace>[],
    this.insightCards = const <CoachInsightCardData>[],
    this.references = const <AgentReferenceBadge>[],
    this.approval,
    this.contexts = const <AgentContextChip>[],
    this.error,
    this.requestOutcomeUnknown = false,
  });

  final String id;
  final AgentMessageRole role;
  final String content;
  final DateTime createdAt;
  final bool isStreaming;
  final List<AgentToolTrace> toolTraces;
  final List<CoachInsightCardData> insightCards;
  final List<AgentReferenceBadge> references;
  final WriteApprovalRequest? approval;
  final List<AgentContextChip> contexts;
  final String? error;

  /// True when the request may have reached the model but its final outcome
  /// could not be observed. The UI must ask before sending it again.
  final bool requestOutcomeUnknown;

  AgentMessage copyWith({
    String? content,
    bool? isStreaming,
    List<AgentToolTrace>? toolTraces,
    List<CoachInsightCardData>? insightCards,
    List<AgentReferenceBadge>? references,
    WriteApprovalRequest? approval,
    String? error,
    bool? requestOutcomeUnknown,
  }) {
    return AgentMessage(
      id: id,
      role: role,
      content: content ?? this.content,
      createdAt: createdAt,
      isStreaming: isStreaming ?? this.isStreaming,
      toolTraces: toolTraces ?? this.toolTraces,
      insightCards: insightCards ?? this.insightCards,
      references: references ?? this.references,
      approval: approval ?? this.approval,
      contexts: contexts,
      error: error ?? this.error,
      requestOutcomeUnknown:
          requestOutcomeUnknown ?? this.requestOutcomeUnknown,
    );
  }
}
