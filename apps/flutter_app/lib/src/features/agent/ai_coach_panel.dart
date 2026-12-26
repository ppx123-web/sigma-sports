import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../models/agent.dart';
import '../../models/enums.dart';
import '../../state/agent_controller.dart';
import '../../theme/sigma_colors.dart';
import '../../theme/sigma_typography.dart';
import '../../widgets/sigma_card.dart';

part 'agent_mention_menu.dart';

/// AI Coach and write approvals in the desktop sidebar or full-screen view.
class AiCoachPanel extends StatefulWidget {
  const AiCoachPanel({
    super.key,
    required this.controller,
    required this.isFullScreen,
    required this.findTrainingContexts,
    this.onToggleFullScreen,
    this.onClose,
    this.onOpenSettings,
    this.isDevMode = false,
  });

  final AgentController controller;
  final Future<List<AgentContextChip>> Function(String query)
  findTrainingContexts;
  final bool isFullScreen;
  final VoidCallback? onToggleFullScreen;
  final VoidCallback? onClose;
  final VoidCallback? onOpenSettings;
  final bool isDevMode;

  @override
  State<AiCoachPanel> createState() => _AiCoachPanelState();
}

class _AiCoachPanelState extends State<AiCoachPanel> {
  final TextEditingController _inputCtrl = TextEditingController();
  final FocusNode _inputFocus = FocusNode();
  final ScrollController _scrollCtrl = ScrollController();
  final ScrollController _mentionScroll = ScrollController();
  _MentionQuery? _mention;
  List<AgentContextChip> _matches = const [];
  Timer? _mentionDebounce;
  int _searchRevision = 0;
  int _highlightedMatch = 0;
  bool _searching = false;
  bool _mentionError = false;
  bool _scrollQueued = false;
  int _visibleTurns = 0;
  String? _uncertainDraftKey;

  @override
  void initState() {
    super.initState();
    _inputCtrl.addListener(_updateMention);
    _inputFocus.addListener(_updateMention);
    widget.controller.addListener(_followResponse);
    _followResponse();
  }

  @override
  void didUpdateWidget(covariant AiCoachPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_followResponse);
      widget.controller.addListener(_followResponse);
      _visibleTurns = 0;
      _followResponse();
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_followResponse);
    _mentionDebounce?.cancel();
    _inputCtrl.removeListener(_updateMention);
    _inputFocus.removeListener(_updateMention);
    _inputCtrl.dispose();
    _inputFocus.dispose();
    _mentionScroll.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _updateMention() {
    final next = _inputFocus.hasFocus
        ? _mentionAtCursor(_inputCtrl.value)
        : null;
    if (next == _mention) return;
    _mentionDebounce?.cancel();
    final revision = ++_searchRevision;
    setState(() {
      _mention = next;
      _matches = const [];
      _highlightedMatch = 0;
      _searching = next != null;
      _mentionError = false;
    });
    if (_mentionScroll.hasClients) _mentionScroll.jumpTo(0);
    if (next == null) return;
    _mentionDebounce = Timer(
      Duration(milliseconds: next.query.isEmpty ? 0 : 160),
      () async {
        try {
          final results = await widget.findTrainingContexts(next.query);
          if (!mounted || revision != _searchRevision) return;
          setState(() {
            _matches = results;
            _searching = false;
          });
        } catch (_) {
          if (!mounted || revision != _searchRevision) return;
          setState(() {
            _searching = false;
            _mentionError = true;
          });
        }
      },
    );
  }

  void _dismissMention() {
    _mentionDebounce?.cancel();
    _searchRevision++;
    setState(() {
      _mention = null;
      _matches = const [];
    });
  }

  void _startMention() {
    final value = _inputCtrl.value;
    final selection = value.selection;
    final start = selection.isValid ? selection.start : value.text.length;
    final end = selection.isValid ? selection.end : start;
    final prefix = start > 0 && _asciiWord.hasMatch(value.text[start - 1])
        ? ' @'
        : '@';
    _inputFocus.requestFocus();
    _inputCtrl.value = TextEditingValue(
      text: value.text.replaceRange(start, end, prefix),
      selection: TextSelection.collapsed(offset: start + prefix.length),
    );
  }

  void _chooseMention(AgentContextChip chip) {
    final mention = _mention;
    if (mention == null || !widget.controller.attachMention(chip)) return;
    final text = _inputCtrl.text.replaceRange(mention.start, mention.end, '');
    _dismissMention();
    _inputCtrl.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: mention.start),
    );
    _inputFocus.requestFocus();
  }

  KeyEventResult _handleMentionKey(FocusNode _, KeyEvent event) {
    if (_mention == null ||
        event is KeyUpEvent ||
        (_inputCtrl.value.isComposingRangeValid &&
            !_inputCtrl.value.composing.isCollapsed)) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape) {
      _dismissMention();
      return KeyEventResult.handled;
    }
    if (_matches.isEmpty) return KeyEventResult.ignored;
    if (key == LogicalKeyboardKey.arrowUp ||
        key == LogicalKeyboardKey.arrowDown) {
      final delta = key == LogicalKeyboardKey.arrowDown ? 1 : -1;
      setState(() {
        _highlightedMatch = (_highlightedMatch + delta) % _matches.length;
      });
      return KeyEventResult.handled;
    }
    if ((key == LogicalKeyboardKey.enter ||
            key == LogicalKeyboardKey.numpadEnter) &&
        !HardwareKeyboard.instance.isShiftPressed) {
      _chooseMention(_matches[_highlightedMatch]);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _submit() {
    unawaited(_submitAfterConfirmation());
  }

  String _draftKey(String text, List<AgentContextChip> contexts) =>
      '$text\u0000${contexts.map((context) => context.key).join(',')}';

  Future<void> _submitAfterConfirmation() async {
    final text = _inputCtrl.text.trim();
    if (text.isEmpty || widget.controller.isStreaming) return;
    final contexts = widget.controller.contexts;
    final uncertainKey = _draftKey(text, contexts);
    if (_uncertainDraftKey == uncertainKey) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('请求结果未知'),
          content: const Text(
            '上次请求可能已经完成。重新发送可能重复生成结果或写入待审批更改。确认检查过对话与数据并仍要发送吗？',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('先检查'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('仍要发送'),
            ),
          ],
        ),
      );
      if (!mounted || confirmed != true) return;
    }
    if (_uncertainDraftKey == uncertainKey) _uncertainDraftKey = null;
    _inputCtrl.clear();
    widget.controller.sendPrompt(text);
  }

  void _restoreFailedDraft(AgentMessage assistantMessage) {
    final original = widget.controller.failedUserMessageFor(
      assistantMessage.id,
    );
    if (original == null) return;
    widget.controller.restoreContexts(original.contexts);
    _inputCtrl.value = TextEditingValue(
      text: original.content,
      selection: TextSelection.collapsed(offset: original.content.length),
    );
    _uncertainDraftKey = assistantMessage.requestOutcomeUnknown
        ? _draftKey(original.content, original.contexts)
        : null;
    _inputFocus.requestFocus();
  }

  void _insertExample(String prompt) {
    _inputCtrl.value = TextEditingValue(
      text: prompt,
      selection: TextSelection.collapsed(offset: prompt.length),
    );
    _inputFocus.requestFocus();
  }

  bool _hasWelcomeOnly(List<AgentMessage> messages) =>
      messages.length == 1 && messages.single.id == 'msg_welcome';

  Future<void> _confirmClearContext(AgentController controller) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('清除上下文？'),
        content: const Text('将清空这次对话、附带的训练记录和输入内容。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('清除'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true || widget.controller != controller) {
      return;
    }
    _inputCtrl.clear();
    controller.clearThread(clearContexts: true);
  }

  void _followResponse() {
    final count = widget.controller.messages.length;
    final newTurn = count != _visibleTurns;
    _visibleTurns = count;
    if (_scrollQueued ||
        (!newTurn &&
            _scrollCtrl.hasClients &&
            _scrollCtrl.position.extentAfter > 96)) {
      return;
    }
    _scrollQueued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scrollQueued = false;
      if (mounted && _scrollCtrl.hasClients) {
        final position = _scrollCtrl.position;
        if (!position.isScrollingNotifier.value &&
            position.pixels != position.maxScrollExtent) {
          position.jumpTo(position.maxScrollExtent);
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      // Keep the editable field mounted across transcript updates.
      child: _buildInputField(),
      builder: (context, inputField) {
        final ctrl = widget.controller;
        return Container(
          color: context.sigma.canvasDesktop,
          child: Column(
            children: <Widget>[
              _buildHeader(ctrl),
              Divider(height: 1, color: context.sigma.hairlineBorder),
              _buildActivityScope(ctrl),
              Expanded(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ListView.separated(
                      controller: _scrollCtrl,
                      padding: EdgeInsets.symmetric(
                        horizontal: widget.isFullScreen ? 28 : 14,
                        vertical: 16,
                      ),
                      itemCount:
                          ctrl.messages.length +
                          (_hasWelcomeOnly(ctrl.messages) ? 1 : 0),
                      separatorBuilder: (_, _) => const SizedBox(height: 14),
                      itemBuilder: (context, idx) {
                        if (idx == ctrl.messages.length) {
                          return _WelcomeExamples(onChoose: _insertExample);
                        }
                        final msg = ctrl.messages[idx];
                        return Align(
                          alignment: msg.role == AgentMessageRole.user
                              ? Alignment.centerRight
                              : Alignment.centerLeft,
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                              maxWidth: widget.isFullScreen ? 760 : 410,
                            ),
                            child: msg.role == AgentMessageRole.user
                                ? _UserBubble(message: msg)
                                : _AssistantTurn(
                                    message: msg,
                                    isDevMode: widget.isDevMode,
                                    onRestoreDraft: () =>
                                        _restoreFailedDraft(msg),
                                    resolvingApproval:
                                        msg.approval != null &&
                                        ctrl.isResolvingApproval(
                                          msg.approval!.approvalId,
                                        ),
                                    highlightedApprovalId:
                                        ctrl.highlightedApprovalId,
                                    onOpenLink: (link) =>
                                        ctrl.onOpenDeepLink?.call(link),
                                    onResolveApproval:
                                        (req, decision, params) =>
                                            ctrl.resolveApproval(
                                              msg.id,
                                              req,
                                              decision: decision,
                                              modifiedParams: params,
                                            ),
                                  ),
                          ),
                        );
                      },
                    ),
                    if (_mention != null)
                      Align(
                        alignment: Alignment.bottomCenter,
                        child: _AgentMentionMenu(
                          matches: _matches,
                          highlightedIndex: _highlightedMatch,
                          scrollController: _mentionScroll,
                          isLoading: _searching,
                          hasError: _mentionError,
                          canAttach: ctrl.canAttachMention,
                          onSelect: _chooseMention,
                        ),
                      ),
                  ],
                ),
              ),
              Divider(height: 1, color: context.sigma.hairlineBorder),
              _buildComposer(ctrl, inputField!),
            ],
          ),
        );
      },
    );
  }

  Widget _buildHeader(AgentController ctrl) {
    final compact =
        widget.isFullScreen && MediaQuery.sizeOf(context).width < 480;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        children: <Widget>[
          Icon(
            Icons.auto_awesome_rounded,
            size: 17,
            color: context.sigma.accentAcid,
          ),
          const SizedBox(width: 8),
          Text('AI 教练', style: context.sigma.sectionTitle),
          const SizedBox(width: 10),
          if (!compact && ctrl.models.isNotEmpty)
            Expanded(
              child: Container(
                height: 48,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                decoration: BoxDecoration(
                  color: context.sigma.surfacePrimary,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: context.sigma.hairlineBorder),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    value: ctrl.selectedModelId,
                    isDense: true,
                    isExpanded: true,
                    dropdownColor: context.sigma.surfaceSecondary,
                    style: context.sigma.caption.copyWith(
                      color: context.sigma.textPrimary,
                    ),
                    items: ctrl.models
                        .map(
                          (m) => DropdownMenuItem<String>(
                            value: m.id,
                            child: Text(
                              m.displayName,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: (val) {
                      if (val != null) ctrl.selectModel(val);
                    },
                  ),
                ),
              ),
            )
          else
            const Spacer(),
          const SizedBox(width: 4),
          if (compact)
            PopupMenuButton<String>(
              tooltip: '更多对话选项',
              onSelected: (action) {
                if (action.startsWith('model:')) {
                  ctrl.selectModel(action.substring('model:'.length));
                  return;
                }
                switch (action) {
                  case 'clear':
                    _confirmClearContext(ctrl);
                    break;
                  case 'settings':
                    widget.onOpenSettings?.call();
                    break;
                  case 'fullscreen':
                    widget.onToggleFullScreen?.call();
                    break;
                }
              },
              itemBuilder: (context) => [
                if (ctrl.models.isNotEmpty) ...[
                  const PopupMenuItem<String>(
                    enabled: false,
                    height: 40,
                    child: Text('切换模型'),
                  ),
                  ...ctrl.models.map(
                    (model) => PopupMenuItem<String>(
                      value: 'model:${model.id}',
                      height: 48,
                      child: ListTile(
                        leading: Icon(
                          ctrl.selectedModelId == model.id
                              ? Icons.radio_button_checked_rounded
                              : Icons.radio_button_unchecked_rounded,
                        ),
                        title: Text(model.displayName),
                        contentPadding: EdgeInsets.zero,
                      ),
                    ),
                  ),
                  const PopupMenuDivider(),
                ],
                const PopupMenuItem(
                  value: 'clear',
                  height: 48,
                  child: ListTile(
                    leading: Icon(Icons.delete_outline_rounded),
                    title: Text('清除对话与引用'),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
                if (widget.onOpenSettings != null)
                  const PopupMenuItem(
                    value: 'settings',
                    height: 48,
                    child: ListTile(
                      leading: Icon(Icons.settings_outlined),
                      title: Text('配置 DeepSeek API Key'),
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                if (widget.onToggleFullScreen != null)
                  PopupMenuItem(
                    value: 'fullscreen',
                    height: 48,
                    child: ListTile(
                      leading: Icon(
                        widget.isFullScreen
                            ? Icons.close_fullscreen_rounded
                            : Icons.open_in_full_rounded,
                      ),
                      title: Text(widget.isFullScreen ? '切回右侧分栏' : '全屏模式'),
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
              ],
              child: const SizedBox(
                width: 48,
                height: 48,
                child: Icon(Icons.more_vert_rounded),
              ),
            )
          else ...<Widget>[
            IconButton(
              onPressed: ctrl.contexts.isEmpty && ctrl.messages.length <= 1
                  ? null
                  : () => _confirmClearContext(ctrl),
              icon: const Icon(Icons.delete_outline_rounded, size: 18),
              tooltip: '清除上下文',
            ),
            if (widget.onOpenSettings != null)
              IconButton(
                onPressed: widget.onOpenSettings,
                icon: const Icon(Icons.settings_outlined, size: 17),
                tooltip: '配置 DeepSeek API Key',
              ),
            if (widget.onToggleFullScreen != null)
              IconButton(
                onPressed: widget.onToggleFullScreen,
                icon: Icon(
                  widget.isFullScreen
                      ? Icons.close_fullscreen_rounded
                      : Icons.open_in_full_rounded,
                  size: 16,
                ),
                tooltip: widget.isFullScreen ? '切回右侧分栏' : '全屏模式',
              ),
          ],
          if (widget.onClose != null)
            IconButton(
              onPressed: widget.onClose,
              icon: Icon(
                widget.isFullScreen
                    ? Icons.arrow_back_rounded
                    : Icons.close_rounded,
                size: 17,
              ),
              tooltip: widget.isFullScreen ? '返回训练数据' : '收起侧栏',
            ),
        ],
      ),
    );
  }

  Widget _buildActivityScope(AgentController ctrl) {
    final activity = ctrl.contexts
        .where((context) => context.type == AgentContextType.activity)
        .firstOrNull;
    if (activity == null) return const SizedBox.shrink();
    final subtitle = activity.subtitle ?? '';
    return Semantics(
      container: true,
      label: '本次复盘活动：${activity.label}，$subtitle',
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        color: context.sigma.surfaceSecondary,
        child: Row(
          children: [
            Icon(
              Icons.directions_run_rounded,
              size: 18,
              color: context.sigma.accentForest,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '本次复盘 · ${activity.label}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.sigma.body.copyWith(
                      color: context.sigma.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.sigma.caption,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInputField() {
    return Focus(
      canRequestFocus: false,
      onKeyEvent: _handleMentionKey,
      child: TextField(
        controller: _inputCtrl,
        focusNode: _inputFocus,
        minLines: 1,
        maxLines: 3,
        textInputAction: TextInputAction.send,
        onEditingComplete: () {},
        onSubmitted: (_) {
          if (_mention != null && _matches.isNotEmpty) {
            _chooseMention(_matches[_highlightedMatch]);
          } else if (!widget.controller.isStreaming) {
            _inputFocus.unfocus();
            _submit();
          }
        },
        decoration: const InputDecoration(
          hintText: '问教练，输入 @ 引用记录',
          isDense: true,
        ),
      ),
    );
  }

  Widget _buildComposer(AgentController ctrl, Widget inputField) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        widget.isFullScreen ? 28 : 12,
        10,
        widget.isFullScreen ? 28 : 12,
        12,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: widget.isFullScreen ? 760 : double.infinity,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              if (ctrl.contexts.isNotEmpty) ...<Widget>[
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: ctrl.contexts.map((chip) {
                    return Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: context.sigma.surfaceSecondary,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: context.sigma.accentForest.withValues(
                            alpha: 0.3,
                          ),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Icon(
                            Icons.push_pin_outlined,
                            size: 12,
                            color: context.sigma.accentForest,
                          ),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              '${chip.type == AgentContextType.day
                                  ? '日期'
                                  : chip.type == AgentContextType.activity
                                  ? '活动'
                                  : '训练周'} · ${chip.label}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: context.sigma.caption.copyWith(
                                color: context.sigma.textPrimary,
                              ),
                            ),
                          ),
                          const SizedBox(width: 4),
                          IconButton(
                            onPressed: () => ctrl.removeContext(chip.key),
                            tooltip: '移除${chip.label}上下文',
                            constraints: const BoxConstraints.tightFor(
                              width: 48,
                              height: 48,
                            ),
                            padding: EdgeInsets.zero,
                            icon: Icon(
                              Icons.close_rounded,
                              size: 12,
                              color: context.sigma.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 8),
              ],
              Row(
                children: <Widget>[
                  IconButton(
                    onPressed: _startMention,
                    icon: const Icon(Icons.alternate_email_rounded, size: 18),
                    tooltip: '引用训练记录',
                  ),
                  Expanded(child: inputField),
                  const SizedBox(width: 8),
                  Tooltip(
                    message: ctrl.isStreaming ? '中止回复' : '发送消息',
                    child: FilledButton(
                      onPressed: ctrl.isStreaming ? ctrl.abort : _submit,
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(48, 48),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                      ),
                      child: Icon(
                        ctrl.isStreaming
                            ? Icons.stop_rounded
                            : Icons.arrow_upward_rounded,
                        size: 18,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _UserBubble extends StatelessWidget {
  const _UserBubble({required this.message});
  final AgentMessage message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
      decoration: BoxDecoration(
        color: context.sigma.surfaceElevated,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: context.sigma.hairlineBorderStrong),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: <Widget>[
          if (message.contexts.isNotEmpty) ...<Widget>[
            Wrap(
              spacing: 6,
              children: message.contexts
                  .map(
                    (c) => Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Icon(
                          Icons.push_pin_outlined,
                          size: 11,
                          color: context.sigma.accentForest,
                        ),
                        const SizedBox(width: 3),
                        Text(
                          '${c.type == AgentContextType.day
                              ? '日期'
                              : c.type == AgentContextType.activity
                              ? '活动'
                              : '训练周'} · ${c.label}',
                          style: context.sigma.caption.copyWith(
                            color: context.sigma.accentForest,
                            fontSize: 10.5,
                          ),
                        ),
                      ],
                    ),
                  )
                  .toList(),
            ),
            const SizedBox(height: 4),
          ],
          Text(message.content, style: context.sigma.body),
        ],
      ),
    );
  }
}

class _AssistantTurn extends StatefulWidget {
  const _AssistantTurn({
    required this.message,
    required this.highlightedApprovalId,
    required this.onOpenLink,
    required this.onResolveApproval,
    required this.resolvingApproval,
    required this.isDevMode,
    required this.onRestoreDraft,
  });

  final AgentMessage message;
  final String? highlightedApprovalId;
  final ValueChanged<String> onOpenLink;
  final bool resolvingApproval;
  final bool isDevMode;
  final Future<void> Function(
    WriteApprovalRequest req,
    ApprovalStatus decision,
    Map<String, dynamic>? modifiedParams,
  )
  onResolveApproval;
  final VoidCallback onRestoreDraft;

  @override
  State<_AssistantTurn> createState() => _AssistantTurnState();
}

class _AssistantTurnState extends State<_AssistantTurn> {
  static const _collapsedRuneLimit = 240;
  bool _expanded = false;

  bool get _canCollapse =>
      widget.message.content.runes.length > _collapsedRuneLimit;

  @override
  Widget build(BuildContext context) {
    final message = widget.message;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        // Collapsible tool call & thinking capsule
        if (message.toolTraces.isNotEmpty) ...<Widget>[
          _ToolTraceCapsule(traces: message.toolTraces),
          const SizedBox(height: 10),
        ],

        // Sigma Sig-style structured coach insight cards
        ...message.insightCards.map(
          (card) => Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _CoachInsightCard(card: card, onOpenLink: widget.onOpenLink),
          ),
        ),

        // Markdown text response
        if (message.content.isNotEmpty)
          SigmaCard(
            padding: const EdgeInsets.all(13),
            child: _CoachMarkdown(
              onOpenLink: widget.onOpenLink,
              selectable: !message.isStreaming,
              text: _canCollapse && !_expanded
                  ? '${String.fromCharCodes(message.content.runes.take(_collapsedRuneLimit)).trimRight()}\n\n…'
                  : message.content,
            ),
          ),
        if (message.content.isNotEmpty && !message.isStreaming)
          Wrap(
            spacing: 4,
            runSpacing: 0,
            children: [
              if (_canCollapse)
                TextButton.icon(
                  onPressed: () => setState(() => _expanded = !_expanded),
                  style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                  icon: Icon(
                    _expanded
                        ? Icons.unfold_less_rounded
                        : Icons.unfold_more_rounded,
                    size: 18,
                  ),
                  label: Text(_expanded ? '收起' : '展开全文'),
                ),
              TextButton.icon(
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: message.content));
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context)
                      .showSnackBar(const SnackBar(content: Text('已复制完整回复')));
                },
                style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                icon: const Icon(Icons.content_copy_rounded, size: 16),
                label: const Text('复制'),
              ),
            ],
          ),
        if (message.references.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final reference in message.references)
                  SigmaPill(
                    label: reference.label,
                    color: context.sigma.zone2,
                    onTap: () => widget.onOpenLink(reference.deepLink),
                  ),
              ],
            ),
          ),
        if (message.error case final error?)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(error, style: context.sigma.bodySecondary),
                TextButton.icon(
                  onPressed: widget.onRestoreDraft,
                  style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                  icon: const Icon(Icons.edit_note_rounded),
                  label: const Text('恢复原草稿和引用'),
                ),
              ],
            ),
          ),

        // Streaming indicator
        if (message.isStreaming)
          Padding(
            padding: const EdgeInsets.only(top: 6, left: 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                SizedBox(
                  width: 11,
                  height: 11,
                  child: CircularProgressIndicator(
                    strokeWidth: 1.8,
                    color: context.sigma.accentAcid,
                  ),
                ),
                const SizedBox(width: 8),
                Text('正在生成回复…', style: context.sigma.caption),
              ],
            ),
          ),

        // Inline Write Approval Card (Agent R&W Core UX)
        if (message.approval != null) ...<Widget>[
          const SizedBox(height: 10),
          _WriteApprovalCard(
            request: message.approval!,
            isDevMode: widget.isDevMode,
            resolving: widget.resolvingApproval,
            highlighted:
                widget.highlightedApprovalId == message.approval!.approvalId,
            onResolve: (decision, params) async {
              try {
                await widget.onResolveApproval(
                  message.approval!,
                  decision,
                  params,
                );
              } catch (error) {
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      error is StateError ? error.message : '操作失败，请重试。',
                    ),
                  ),
                );
              }
            },
          ),
        ],
      ],
    );
  }
}

class _WelcomeExamples extends StatelessWidget {
  const _WelcomeExamples({required this.onChoose});

  final ValueChanged<String> onChoose;

  static const _examples = <String>[
    '这周训练负荷和计划差多少？',
    '分析这次活动的分段表现',
    '最近 4 周恢复情况如何？',
  ];

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      label: '对话示例',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('你可以试试', style: context.sigma.caption),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              for (final example in _examples)
                OutlinedButton(
                  onPressed: () => onChoose(example),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(48, 48),
                    foregroundColor: context.sigma.textPrimary,
                    side: BorderSide(
                      color: context.sigma.hairlineBorderStrong,
                    ),
                    backgroundColor: context.sigma.surfacePrimary,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                  child: Text(example),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ToolTraceCapsule extends StatefulWidget {
  const _ToolTraceCapsule({required this.traces});
  final List<AgentToolTrace> traces;

  @override
  State<_ToolTraceCapsule> createState() => _ToolTraceCapsuleState();
}

class _ToolTraceCapsuleState extends State<_ToolTraceCapsule> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final running = widget.traces.any((t) => t.isRunning);
    final latest = widget.traces.last;

    return Container(
      decoration: BoxDecoration(
        color: context.sigma.surfacePrimary,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: context.sigma.hairlineBorder),
      ),
      child: Column(
        children: <Widget>[
          InkWell(
            onTap: () => setState(() => _expanded = !_expanded),
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
              child: Row(
                children: <Widget>[
                  if (running)
                    SizedBox(
                      width: 12,
                      height: 12,
                      child: CircularProgressIndicator(
                        strokeWidth: 1.8,
                        color: context.sigma.accentForest,
                      ),
                    )
                  else
                    Icon(
                      Icons.check_circle_outline_rounded,
                      size: 14,
                      color: context.sigma.accentForest,
                    ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      running
                          ? latest.description
                          : '思考与工具调用过程 (${widget.traces.length} 步)',
                      style: context.sigma.caption.copyWith(
                        color: context.sigma.textSecondary,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Icon(
                    _expanded
                        ? Icons.keyboard_arrow_up_rounded
                        : Icons.keyboard_arrow_down_rounded,
                    size: 16,
                    color: context.sigma.textMuted,
                  ),
                ],
              ),
            ),
          ),
          if (_expanded) ...<Widget>[
            Divider(height: 1, color: context.sigma.hairlineBorder),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
              child: Column(
                children: widget.traces.map((t) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          t.isRunning ? '⏳' : '✓',
                          style: context.sigma.caption.copyWith(
                            color: context.sigma.accentForest,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                t.description,
                                style: context.sigma.caption.copyWith(
                                  color: context.sigma.textPrimary,
                                ),
                              ),
                              if (t.resultSummary != null)
                                Text(
                                  t.resultSummary!,
                                  style: context.sigma.caption,
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                }).toList(),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _CoachInsightCard extends StatelessWidget {
  const _CoachInsightCard({required this.card, required this.onOpenLink});

  final CoachInsightCardData card;
  final ValueChanged<String> onOpenLink;

  @override
  Widget build(BuildContext context) {
    final accent = switch (card.category) {
      InsightCategory.highlight => context.sigma.accentForest,
      InsightCategory.fatigue => context.sigma.statusFatigue,
      InsightCategory.recommendation => context.sigma.accentAcid,
    };

    return SigmaCard(
      padding: const EdgeInsets.all(14),
      borderColor: accent.withValues(alpha: 0.25),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              SigmaPill(label: card.category.labelZh, color: accent),
            ],
          ),
          const SizedBox(height: 8),
          Text(card.headline, style: context.sigma.sectionTitle),
          const SizedBox(height: 5),
          _CoachMarkdown(text: card.body, onOpenLink: onOpenLink),
          if (card.references.isNotEmpty) ...<Widget>[
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: card.references.map((ref) {
                return SigmaPill(
                  label: '[${ref.label}]',
                  color: context.sigma.zone2,
                  icon: Icons.north_east_rounded,
                  onTap: () => onOpenLink(ref.deepLink),
                );
              }).toList(),
            ),
          ],
        ],
      ),
    );
  }
}

class _WriteApprovalCard extends StatelessWidget {
  const _WriteApprovalCard({
    required this.request,
    required this.highlighted,
    required this.onResolve,
    required this.resolving,
    required this.isDevMode,
  });

  final WriteApprovalRequest request;
  final bool highlighted;
  final bool resolving;
  final bool isDevMode;
  final Future<void> Function(
    ApprovalStatus decision,
    Map<String, dynamic>? modifiedParams,
  )
  onResolve;

  @override
  Widget build(BuildContext context) {
    final pending = request.status == ApprovalStatus.pending;

    return SigmaCard(
      padding: const EdgeInsets.all(14),
      surfaceColor: context.sigma.surfaceSecondary,
      borderColor: highlighted
          ? context.sigma.accentAcid
          : (pending
                ? context.sigma.accentAcid.withValues(alpha: 0.5)
                : context.sigma.hairlineBorderStrong),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(
                Icons.verified_user_outlined,
                size: 16,
                color: context.sigma.accentAcid,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(request.title, style: context.sigma.sectionTitle),
              ),
              SigmaPill(
                label: request.riskLevel.labelZh,
                color: context.sigma.tone(request.riskLevel.color),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(request.operationType, style: context.sigma.caption),
          const SizedBox(height: 6),
          Text(request.summary, style: context.sigma.bodySecondary),
          const SizedBox(height: 10),
          // Before vs After diff table
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: context.sigma.surfacePrimary,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: context.sigma.hairlineBorder),
            ),
            child: Column(
              children: request.diffs.map((d) {
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      SizedBox(
                        width: 78,
                        child: Text(d.label, style: context.sigma.caption),
                      ),
                      Expanded(
                        child: RichText(
                          text: TextSpan(
                            style: context.sigma.tableNumber,
                            children: <InlineSpan>[
                              TextSpan(
                                text: d.beforeValue,
                                style: TextStyle(
                                  color: context.sigma.textMuted,
                                  decoration: TextDecoration.lineThrough,
                                ),
                              ),
                              TextSpan(
                                text: '  →  ',
                                style: TextStyle(color: context.sigma.textMuted),
                              ),
                              TextSpan(
                                text: d.afterValue,
                                style: TextStyle(
                                  color: context.sigma.accentAcid,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 12),
          if (pending)
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                FilledButton(
                  onPressed: resolving
                      ? null
                      : () => onResolve(ApprovalStatus.approved, null),
                  child: Text(isDevMode ? '批准并更新示例数据' : '批准并写入 Intervals.icu'),
                ),
                OutlinedButton(
                  onPressed: resolving
                      ? null
                      : () async {
                          final edited = await _showModifyParamsDialog(
                            context,
                            request,
                          );
                          if (edited != null) {
                            await onResolve(ApprovalStatus.modified, edited);
                          }
                        },
                  child: const Text('修改参数后执行'),
                ),
                TextButton(
                  onPressed: resolving
                      ? null
                      : () => onResolve(ApprovalStatus.rejected, null),
                  child: Text(
                    '拒绝',
                    style: TextStyle(color: context.sigma.statusFatigue),
                  ),
                ),
              ],
            )
          else
            SigmaPill(
              label: request.status.labelZh,
              color: request.status == ApprovalStatus.rejected
                  ? context.sigma.statusFatigue
                  : context.sigma.accentForest,
              icon: request.status == ApprovalStatus.rejected
                  ? Icons.block_rounded
                  : Icons.check_rounded,
            ),
        ],
      ),
    );
  }

  Future<Map<String, dynamic>?> _showModifyParamsDialog(
    BuildContext context,
    WriteApprovalRequest req,
  ) {
    final controllers = <String, TextEditingController>{
      for (final entry in req.params.entries)
        entry.key: TextEditingController(text: entry.value.toString()),
    };

    return showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => Dialog(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text('修改执行参数', style: context.sigma.pageTitle),
                const SizedBox(height: 12),
                ...controllers.entries.map(
                  (e) => Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: TextField(
                      controller: e.value,
                      decoration: InputDecoration(labelText: e.key),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: <Widget>[
                    OutlinedButton(
                      onPressed: () => Navigator.of(ctx).pop(),
                      child: const Text('取消'),
                    ),
                    const SizedBox(width: 10),
                    FilledButton(
                      onPressed: () {
                        final out = <String, dynamic>{};
                        controllers.forEach((k, c) {
                          final raw = c.text.trim();
                          out[k] = req.params[k] is int
                              ? int.tryParse(raw) ?? raw
                              : raw;
                        });
                        Navigator.of(ctx).pop(out);
                      },
                      child: const Text('确认并执行'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CoachMarkdown extends StatelessWidget {
  const _CoachMarkdown({
    required this.text,
    required this.onOpenLink,
    this.selectable = true,
  });
  final String text;
  final ValueChanged<String> onOpenLink;
  final bool selectable;

  @override
  Widget build(BuildContext context) {
    return MarkdownBody(
      data: text,
      selectable: selectable,
      styleSheet: MarkdownStyleSheet(
        p: context.sigma.body,
        h1: context.sigma.sectionTitle.copyWith(fontSize: 20),
        h2: context.sigma.sectionTitle.copyWith(fontSize: 17),
        h3: context.sigma.sectionTitle,
        a: context.sigma.body.copyWith(color: context.sigma.accentAcid),
        strong: context.sigma.body.copyWith(fontWeight: FontWeight.w700),
        code: context.sigma.caption.copyWith(
          fontFamily: 'monospace',
          color: context.sigma.textPrimary,
          backgroundColor: context.sigma.surfaceSecondary,
        ),
        blockSpacing: 9,
        listIndent: 18,
        tableHead: context.sigma.body.copyWith(fontWeight: FontWeight.w700),
        tableBody: context.sigma.body,
        tableBorder: TableBorder.all(color: context.sigma.hairlineBorderStrong),
        tableColumnWidth: const IntrinsicColumnWidth(),
        tableCellsPadding: const EdgeInsets.symmetric(
          horizontal: 8,
          vertical: 6,
        ),
        codeblockDecoration: BoxDecoration(
          borderRadius: BorderRadius.circular(7),
          color: context.sigma.surfaceSecondary,
        ),
        blockquoteDecoration: BoxDecoration(
          border: Border(
            left: BorderSide(color: context.sigma.accentForest, width: 3),
          ),
        ),
      ),
      imageBuilder: (_, _, alt) => Text(alt ?? ''),
      onTapLink: (_, href, _) async {
        final uri = href == null ? null : Uri.tryParse(href);
        if (uri == null) return;
        if (uri.scheme == 'sportsapp') {
          onOpenLink(uri.toString());
        } else if (uri.scheme == 'https' &&
            uri.host.isNotEmpty &&
            uri.userInfo.isEmpty) {
          await launchUrl(uri, mode: LaunchMode.externalApplication);
        }
      },
    );
  }
}
