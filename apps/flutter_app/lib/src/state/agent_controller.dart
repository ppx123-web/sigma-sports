import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/agent.dart';
import '../models/enums.dart';
import '../repositories/agent_repository.dart';

/// Manages the AI Coach thread, SSE streaming,
/// context chips, model switcher, generation abort, and inline write approvals.
class AgentController extends ChangeNotifier {
  static const contextLimit = 3;

  AgentController({
    required this.repository,
    this.welcomeText = '选择一个训练周或活动，开始 AI 训练复盘。',
  }) {
    _seedWelcomeMessage();
  }

  final AgentRepository repository;
  final String welcomeText;

  Future<void> Function(
    WriteApprovalRequest request,
    Map<String, dynamic> effectiveParams,
  )?
  onApprovalApplied;

  Future<bool> Function(String deepLink)? onOpenDeepLink;

  List<AgentModelInfo> _models = const <AgentModelInfo>[];
  String _selectedModelId = 'pi-coach-pro';
  final List<AgentContextChip> _contexts = <AgentContextChip>[];
  final Set<String> _automaticContexts = <String>{};
  final List<AgentMessage> _messages = <AgentMessage>[];
  bool _isStreaming = false;
  String? _activeSessionId;
  String? _activeMessageId;
  StreamSubscription<AgentStreamEvent>? _streamSub;
  final StringBuffer _pendingTokens = StringBuffer();
  Timer? _tokenFlush;
  String? _highlightedApprovalId;
  final Set<String> _resolvingApprovals = <String>{};
  bool _disposed = false;

  List<AgentModelInfo> get models => _models;
  String get selectedModelId => _selectedModelId;
  List<AgentContextChip> get contexts =>
      List<AgentContextChip>.unmodifiable(_contexts);
  List<AgentMessage> get messages => List<AgentMessage>.unmodifiable(_messages);
  bool get isStreaming => _isStreaming;
  String? get highlightedApprovalId => _highlightedApprovalId;
  bool isResolvingApproval(String id) => _resolvingApprovals.contains(id);

  Future<void> initialize() async {
    final models = await repository.fetchModels();
    if (_disposed) return;
    _models = models;
    if (_models.isNotEmpty) {
      final def = _models.firstWhere(
        (m) => m.isDefault,
        orElse: () => _models.first,
      );
      _selectedModelId = def.id;
    }
    notifyListeners();
  }

  void _seedWelcomeMessage() {
    _messages.add(
      AgentMessage(
        id: 'msg_welcome',
        role: AgentMessageRole.assistant,
        createdAt: DateTime.now(),
        content: welcomeText,
      ),
    );
  }

  void selectModel(String modelId) {
    _selectedModelId = modelId;
    notifyListeners();
  }

  /// Auto-attaches or updates the primary context chip based on the current page.
  void syncPrimaryContext(AgentContextChip chip) {
    _contexts.removeWhere(
      (c) => c.type == chip.type && _automaticContexts.remove(c.key),
    );
    if (!_contexts.any((c) => c.key == chip.key)) {
      _automaticContexts.add(chip.key);
      _insertContext(chip);
    }
    notifyListeners();
  }

  void _insertContext(AgentContextChip chip) {
    _contexts.insert(0, chip);
    if (_contexts.length > contextLimit) {
      _automaticContexts.remove(_contexts.removeLast().key);
    }
  }

  void attachContext(AgentContextChip chip) {
    _automaticContexts.remove(chip.key);
    if (!_contexts.any((c) => c.key == chip.key)) _insertContext(chip);
    notifyListeners();
  }

  bool get canAttachMention =>
      _contexts.length - _automaticContexts.length < contextLimit;

  bool attachMention(AgentContextChip chip) {
    final alreadyAttached = _contexts.any(
      (c) => c.key == chip.key && !_automaticContexts.contains(c.key),
    );
    if (!alreadyAttached && !canAttachMention) return false;
    _contexts.removeWhere((c) => _automaticContexts.contains(c.key));
    _automaticContexts.clear();
    attachContext(chip);
    return true;
  }

  void removeContext(String key) {
    _contexts.removeWhere((c) => c.key == key);
    _automaticContexts.remove(key);
    notifyListeners();
  }

  void clearThread({bool clearContexts = false}) {
    abort();
    _messages.clear();
    _highlightedApprovalId = null;
    if (clearContexts) {
      _contexts.clear();
      _automaticContexts.clear();
    }
    _seedWelcomeMessage();
    notifyListeners();
  }

  void focusApproval(String approvalId) {
    _highlightedApprovalId = approvalId;
    notifyListeners();
  }

  Future<void> sendPrompt(String prompt) async {
    final trimmed = prompt.trim();
    if (trimmed.isEmpty || _disposed || _isStreaming) return;

    final now = DateTime.now();
    final turnId = now.microsecondsSinceEpoch;
    final sessionId = 'sess_$turnId';
    _activeSessionId = sessionId;
    final history = <AgentMessage>[];
    for (var i = 1; i + 1 < _messages.length; i += 2) {
      final previous = _messages[i + 1];
      if (previous.error == null) history.addAll([_messages[i], previous]);
    }

    _messages.add(
      AgentMessage(
        id: 'user_$turnId',
        role: AgentMessageRole.user,
        content: trimmed,
        createdAt: now,
        contexts: List<AgentContextChip>.from(_contexts),
      ),
    );

    final assistantMsgId = 'ast_$turnId';
    _activeMessageId = assistantMsgId;
    _messages.add(
      AgentMessage(
        id: assistantMsgId,
        role: AgentMessageRole.assistant,
        content: '',
        createdAt: now,
        isStreaming: true,
      ),
    );
    _isStreaming = true;
    notifyListeners();

    final stream = repository.sendMessage(
      sessionId: sessionId,
      prompt: trimmed,
      modelId: _selectedModelId,
      contexts: List<AgentContextChip>.from(_contexts),
      history: history,
    );

    _streamSub = stream.listen(
      (event) => _applyStreamEvent(assistantMsgId, event),
      onError: (Object error) => _finishStreaming(
        assistantMsgId,
        error: error is AgentRequestException ? error.message : 'AI 回复失败，请重试。',
        outcomeUnknown: error is AgentRequestException && error.outcomeUnknown,
      ),
      onDone: () => _finishStreaming(assistantMsgId),
      cancelOnError: true,
    );
  }

  void _applyStreamEvent(String messageId, AgentStreamEvent event) {
    if (_activeMessageId != messageId) return;
    final idx = _messages.indexWhere((m) => m.id == messageId);
    if (idx == -1) return;
    final current = _messages[idx];

    switch (event) {
      case AgentToolStartEvent(
        :final traceId,
        :final toolName,
        :final description,
      ):
        final traces = List<AgentToolTrace>.from(current.toolTraces)
          ..add(
            AgentToolTrace(
              id: traceId,
              toolName: toolName,
              description: description,
              isRunning: true,
            ),
          );
        _messages[idx] = current.copyWith(toolTraces: traces);
        break;
      case AgentToolEndEvent(:final traceId, :final resultSummary):
        final traces = current.toolTraces
            .map(
              (t) => t.id == traceId
                  ? t.copyWith(isRunning: false, resultSummary: resultSummary)
                  : t,
            )
            .toList();
        _messages[idx] = current.copyWith(toolTraces: traces);
        break;
      case AgentTokenDeltaEvent(:final delta):
        _pendingTokens.write(delta);
        _tokenFlush ??= Timer(const Duration(milliseconds: 50), () {
          _appendPendingTokens(idx);
          notifyListeners();
        });
        return;
      case AgentInsightCardsEvent(:final cards):
        _messages[idx] = current.copyWith(insightCards: cards);
        break;
      case AgentReferencesEvent(:final references):
        _messages[idx] = current.copyWith(references: references);
        break;
      case AgentApprovalRequiredEvent(:final approval):
        _messages[idx] = current.copyWith(approval: approval);
        break;
      case AgentDoneEvent():
        return;
    }
    notifyListeners();
  }

  void _appendPendingTokens(int index) {
    _tokenFlush?.cancel();
    _tokenFlush = null;
    if (_pendingTokens.isEmpty) return;
    final message = _messages[index];
    _messages[index] = message.copyWith(
      content: '${message.content}$_pendingTokens',
    );
    _pendingTokens.clear();
  }

  void _finishStreaming(
    String messageId, {
    String? error,
    bool outcomeUnknown = false,
  }) {
    if (_disposed || _activeMessageId != messageId) return;
    _activeMessageId = null;
    final idx = _messages.indexWhere((m) => m.id == messageId);
    if (idx != -1) {
      _appendPendingTokens(idx);
      final message = _messages[idx];
      _messages[idx] = message.copyWith(
        isStreaming: false,
        error: error,
        requestOutcomeUnknown: outcomeUnknown,
        toolTraces: message.toolTraces.map((trace) {
          return trace.isRunning
              ? trace.copyWith(isRunning: false, resultSummary: '已结束')
              : trace;
        }).toList(),
      );
    }
    _isStreaming = false;
    _activeSessionId = null;
    _streamSub = null;
    notifyListeners();
  }

  Future<void> abort() async {
    final session = _activeSessionId;
    final messageId = _activeMessageId;
    if (session == null || messageId == null) return;
    final subscription = _streamSub;
    final aborting = repository.abortGeneration(session);
    _finishStreaming(
      messageId,
      error: '已中止生成；请求可能仍在处理。请检查结果后再决定是否重发。',
      outcomeUnknown: true,
    );
    try {
      await aborting;
    } finally {
      await subscription?.cancel();
    }
  }

  AgentMessage? failedUserMessageFor(String assistantMessageId) {
    final assistantIndex = _messages.indexWhere(
      (message) => message.id == assistantMessageId,
    );
    if (assistantIndex <= 0 || _messages[assistantIndex].error == null) {
      return null;
    }
    final userMessage = _messages[assistantIndex - 1];
    return userMessage.role == AgentMessageRole.user ? userMessage : null;
  }

  void restoreContexts(List<AgentContextChip> snapshot) {
    _contexts
      ..clear()
      ..addAll(snapshot.take(contextLimit));
    _automaticContexts.clear();
    notifyListeners();
  }

  Future<void> resolveApproval(
    String messageId,
    WriteApprovalRequest request, {
    required ApprovalStatus decision,
    Map<String, dynamic>? modifiedParams,
  }) async {
    final current = _messages.where((message) => message.id == messageId);
    if (current.firstOrNull?.approval?.status != ApprovalStatus.pending ||
        !_resolvingApprovals.add(request.approvalId)) {
      return;
    }
    notifyListeners();
    try {
      await _applyApproval(messageId, request, decision, modifiedParams);
    } finally {
      _resolvingApprovals.remove(request.approvalId);
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> _applyApproval(
    String messageId,
    WriteApprovalRequest request,
    ApprovalStatus decision,
    Map<String, dynamic>? modifiedParams,
  ) async {
    final effectiveParams = <String, dynamic>{
      ...request.params,
      ...?modifiedParams,
    };

    await repository.resolveApproval(
      request.approvalId,
      decision: decision,
      modifiedParams: modifiedParams,
    );

    if ((decision == ApprovalStatus.approved ||
            decision == ApprovalStatus.modified) &&
        onApprovalApplied != null) {
      await onApprovalApplied!(request, effectiveParams);
    }

    final idx = _messages.indexWhere((m) => m.id == messageId);
    if (idx != -1 && _messages[idx].approval != null) {
      final updatedDiffs = modifiedParams == null
          ? request.diffs
          : request.diffs.map((d) {
              if (modifiedParams.containsKey(d.fieldKey)) {
                return ApprovalFieldDiff(
                  fieldKey: d.fieldKey,
                  label: d.label,
                  beforeValue: d.beforeValue,
                  afterValue: '${modifiedParams[d.fieldKey]}',
                );
              }
              return d;
            }).toList();
      _messages[idx] = _messages[idx].copyWith(
        approval: request.copyWith(
          status: decision,
          params: effectiveParams,
          diffs: updatedDiffs,
        ),
      );
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _tokenFlush?.cancel();
    repository.dispose();
    _streamSub?.cancel();
    super.dispose();
  }
}
