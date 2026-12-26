part of 'ai_coach_panel.dart';

typedef _MentionQuery = ({int start, int end, String query});

final _asciiWord = RegExp(r'[A-Za-z0-9_.+%-]');
final _mentionSuffix = RegExp(r'[@＠]([^@＠\r\n]*)$');

_MentionQuery? _mentionAtCursor(TextEditingValue value) {
  final selection = value.selection;
  if (!selection.isValid ||
      !selection.isCollapsed ||
      selection.end > value.text.length) {
    return null;
  }
  final end = selection.end;
  final match = _mentionSuffix.firstMatch(value.text.substring(0, end));
  if (match == null ||
      (match.start > 0 && _asciiWord.hasMatch(value.text[match.start - 1]))) {
    return null;
  }
  return (start: match.start, end: end, query: match[1]!.trim());
}

class _AgentMentionMenu extends StatefulWidget {
  const _AgentMentionMenu({
    required this.matches,
    required this.highlightedIndex,
    required this.scrollController,
    required this.isLoading,
    required this.hasError,
    required this.canAttach,
    required this.onSelect,
  });

  final List<AgentContextChip> matches;
  final int highlightedIndex;
  final ScrollController scrollController;
  final bool isLoading;
  final bool hasError;
  final bool canAttach;
  final ValueChanged<AgentContextChip> onSelect;

  @override
  State<_AgentMentionMenu> createState() => _AgentMentionMenuState();
}

class _AgentMentionMenuState extends State<_AgentMentionMenu> {
  final _highlightKey = GlobalKey();

  @override
  void didUpdateWidget(covariant _AgentMentionMenu oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.highlightedIndex == widget.highlightedIndex) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final selected = _highlightKey.currentContext;
      if (!mounted || selected == null) return;
      Scrollable.ensureVisible(selected, alignment: 0.5);
    });
  }

  @override
  Widget build(BuildContext context) {
    final message = !widget.canAttach
        ? '已附带 3 项记录。移除一项后可继续选择。'
        : widget.isLoading
        ? '正在查找训练记录…'
        : widget.hasError
        ? '暂时无法读取训练记录。请重试。'
        : '没有匹配项。可输入活动名称或完整日期。';
    return TextFieldTapRegion(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 4, 14, 4),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760, maxHeight: 245),
          child: Material(
            color: context.sigma.surfaceElevated,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: context.sigma.hairlineBorderStrong),
            ),
            clipBehavior: Clip.antiAlias,
            elevation: 6,
            child: SingleChildScrollView(
              controller: widget.scrollController,
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (widget.matches.isEmpty || !widget.canAttach)
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text(message, style: context.sigma.caption),
                    )
                  else
                    for (var i = 0; i < widget.matches.length; i++) ...[
                      if (i == 0 ||
                          widget.matches[i].type != widget.matches[i - 1].type)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(12, 6, 12, 2),
                          child: Text(
                            widget.matches[i].type == AgentContextType.day
                                ? '日期'
                                : '活动',
                            style: context.sigma.microLabel,
                          ),
                        ),
                      _buildOption(
                        widget.matches[i],
                        i == widget.highlightedIndex,
                      ),
                    ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildOption(AgentContextChip chip, bool highlighted) {
    return Semantics(
      key: highlighted ? _highlightKey : null,
      selected: highlighted,
      button: true,
      label:
          '${chip.type == AgentContextType.day ? '日期' : '活动'}：${chip.label}${chip.subtitle == null ? '' : '，${chip.subtitle}'}',
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () => widget.onSelect(chip),
        child: Ink(
          decoration: BoxDecoration(
            color: highlighted
                ? context.sigma.accentAcidMuted
                : Colors.transparent,
            border: Border.all(
              color: highlighted
                  ? context.sigma.accentAcid.withValues(alpha: 0.52)
                  : Colors.transparent,
            ),
            borderRadius: BorderRadius.circular(8),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Icon(
                    chip.type == AgentContextType.day
                        ? Icons.calendar_today_outlined
                        : Icons.bolt_outlined,
                    size: 17,
                    color: context.sigma.accentAcid,
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          chip.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.sigma.body,
                        ),
                        if (chip.subtitle case final subtitle?)
                          Text(
                            subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.sigma.caption,
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  Icon(
                    Icons.add_circle_outline_rounded,
                    size: 18,
                    color: context.sigma.accentAcid,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
