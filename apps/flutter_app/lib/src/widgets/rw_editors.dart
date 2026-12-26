import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart';

import '../models/activity.dart';
import '../models/calendar_event.dart';
import '../models/enums.dart';
import '../models/wellness.dart';
import '../theme/sigma_colors.dart';
import '../theme/sigma_typography.dart';

/// Quick minimalist Wellness R&W modal (`PUT /api/v1/wellness/{date}`).
Future<WellnessEntry?> showWellnessEditorModal(
  BuildContext context, {
  required String date,
  WellnessEntry? existing,
  bool isDevMode = false,
}) {
  return showDialog<WellnessEntry>(
    context: context,
    builder: (ctx) => _WellnessEditorDialog(
      date: date,
      existing: existing,
      isDevMode: isDevMode,
    ),
  );
}

class _WellnessEditorDialog extends StatefulWidget {
  const _WellnessEditorDialog({
    required this.date,
    required this.isDevMode,
    this.existing,
  });

  final String date;
  final WellnessEntry? existing;
  final bool isDevMode;

  @override
  State<_WellnessEditorDialog> createState() => _WellnessEditorDialogState();
}

class _WellnessEditorDialogState extends State<_WellnessEditorDialog> {
  late final TextEditingController _weightCtrl;
  late final TextEditingController _hrvCtrl;
  late final TextEditingController _rhrCtrl;
  late final TextEditingController _sleepCtrl;
  late final TextEditingController _notesCtrl;
  int? _soreness;
  int? _fatigue;
  String? _error;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _weightCtrl = TextEditingController(
      text: e?.weightKg?.toString() ?? (widget.isDevMode ? '67.2' : ''),
    );
    _hrvCtrl = TextEditingController(
      text: e?.hrvMs?.toString() ?? (widget.isDevMode ? '63' : ''),
    );
    _rhrCtrl = TextEditingController(
      text: e?.restingHr?.toString() ?? (widget.isDevMode ? '48' : ''),
    );
    _sleepCtrl = TextEditingController(
      text: e?.sleepHours?.toString() ?? (widget.isDevMode ? '7.5' : ''),
    );
    _notesCtrl = TextEditingController(text: e?.notes ?? '');
    _soreness = e?.soreness ?? (widget.isDevMode ? 2 : null);
    _fatigue = e?.fatigue ?? (widget.isDevMode ? 2 : null);
  }

  @override
  void dispose() {
    _weightCtrl.dispose();
    _hrvCtrl.dispose();
    _rhrCtrl.dispose();
    _sleepCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Text(
                      '健康与恢复录入 · ${widget.date}',
                      style: context.sigma.pageTitle.copyWith(fontSize: 16),
                    ),
                    const Spacer(),
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close_rounded, size: 18),
                    ),
                  ],
                ),
                Text(
                  widget.isDevMode ? '保存到本次运行的示例数据' : '保存将立即写入 Intervals.icu',
                  style: context.sigma.caption,
                ),
                const SizedBox(height: 16),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: TextField(
                        controller: _hrvCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'HRV (ms)',
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextField(
                        controller: _rhrCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: '静息心率 (bpm)',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: TextField(
                        controller: _sleepCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(
                          labelText: '睡眠时长 (h)',
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextField(
                        controller: _weightCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(labelText: '体重 (kg)'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                _buildScaleRow(
                  '肌肉酸痛 SORENESS',
                  _soreness,
                  (v) => setState(() => _soreness = v),
                ),
                const SizedBox(height: 10),
                _buildScaleRow(
                  '主观疲劳 FATIGUE',
                  _fatigue,
                  (v) => setState(() => _fatigue = v),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _notesCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: '当日状态备注',
                    hintText: '如：晨起精神不错 / 股四头肌略紧',
                  ),
                ),
                if (_error case final message?)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      message,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                const SizedBox(height: 18),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: <Widget>[
                    OutlinedButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('取消'),
                    ),
                    const SizedBox(width: 10),
                    FilledButton(
                      onPressed: () {
                        final weight = double.tryParse(_weightCtrl.text.trim());
                        final hrv = double.tryParse(_hrvCtrl.text.trim());
                        final rhr = int.tryParse(_rhrCtrl.text.trim());
                        final sleep = double.tryParse(_sleepCtrl.text.trim());
                        final fields = {
                          _weightCtrl: weight,
                          _hrvCtrl: hrv,
                          _rhrCtrl: rhr,
                          _sleepCtrl: sleep,
                        };
                        final invalid = fields.entries.any((entry) {
                          final value = entry.value;
                          return entry.key.text.trim().isNotEmpty &&
                              (value == null || !value.isFinite || value < 0);
                        });
                        if (invalid || (sleep != null && sleep > 24)) {
                          setState(() => _error = '请输入有效的数值，睡眠时长为 0 至 24 小时。');
                          return;
                        }
                        final note = _notesCtrl.text.trim();
                        if (fields.values.every((value) => value == null) &&
                            _soreness == null &&
                            _fatigue == null &&
                            note.isEmpty &&
                            widget.existing?.notes?.isNotEmpty != true) {
                          setState(() => _error = '请填写至少一项恢复记录。');
                          return;
                        }
                        Navigator.of(context).pop(
                          WellnessEntry(
                            date: widget.date,
                            weightKg: weight,
                            hrvMs: hrv,
                            restingHr: rhr,
                            sleepHours: sleep,
                            soreness: _soreness,
                            fatigue: _fatigue,
                            notes:
                                note.isEmpty && widget.existing?.notes == null
                                ? null
                                : note,
                            updatedAt: DateTime.now(),
                          ),
                        );
                      },
                      child: Text(widget.isDevMode ? '保存' : '保存并写透'),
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

  Widget _buildScaleRow(String label, int? value, ValueChanged<int> onChanged) {
    return Row(
      children: <Widget>[
        SizedBox(
          width: 132,
          child: Text(label, style: context.sigma.microLabel),
        ),
        ...List<Widget>.generate(widget.isDevMode ? 5 : 4, (i) {
          final level = i + 1;
          final active = level == value;
          return Padding(
            padding: const EdgeInsets.only(right: 6),
            child: InkWell(
              onTap: () => onChanged(level),
              borderRadius: BorderRadius.circular(8),
              child: Container(
                width: 32,
                height: 28,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: active
                      ? context.sigma.accentAcidMuted
                      : context.sigma.surfaceSecondary,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: active
                        ? context.sigma.accentAcid
                        : context.sigma.hairlineBorder,
                  ),
                ),
                child: Text(
                  '$level',
                  style: context.sigma.compactMetric.copyWith(
                    color: active
                        ? context.sigma.accentAcid
                        : context.sigma.textSecondary,
                  ),
                ),
              ),
            ),
          );
        }),
      ],
    );
  }
}

/// Quick Planned Workout / Calendar Note editor (`POST/PATCH/DELETE /api/v1/events`).
enum EventDialogAction { save, delete }

class EventDialogResult {
  const EventDialogResult({required this.action, this.event});
  final EventDialogAction action;
  final CalendarEvent? event;
}

Future<EventDialogResult?> showCalendarEventEditorModal(
  BuildContext context, {
  required String defaultDate,
  CalendarEvent? existing,
  bool isDevMode = false,
}) {
  return showDialog<EventDialogResult>(
    context: context,
    builder: (ctx) => _CalendarEventEditorDialog(
      defaultDate: defaultDate,
      existing: existing,
      isDevMode: isDevMode,
    ),
  );
}

class _CalendarEventEditorDialog extends StatefulWidget {
  const _CalendarEventEditorDialog({
    required this.defaultDate,
    required this.isDevMode,
    this.existing,
  });

  final String defaultDate;
  final CalendarEvent? existing;
  final bool isDevMode;

  @override
  State<_CalendarEventEditorDialog> createState() =>
      _CalendarEventEditorDialogState();
}

class _CalendarEventEditorDialogState
    extends State<_CalendarEventEditorDialog> {
  late CalendarEventType _type;
  late SportType _sport;
  late IntensityZone _zone;
  late final TextEditingController _dateCtrl;
  late final TextEditingController _titleCtrl;
  late final TextEditingController _durationMinCtrl;
  late final TextEditingController _loadCtrl;
  late final TextEditingController _descCtrl;
  String? _error;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _type = e?.type ?? CalendarEventType.plannedWorkout;
    _sport = e?.sport ?? SportType.cycling;
    _zone = e?.targetZone ?? IntensityZone.z2;
    _dateCtrl = TextEditingController(text: e?.date ?? widget.defaultDate);
    _titleCtrl = TextEditingController(
      text: e?.title ?? (widget.isDevMode ? '计划 · Z2 有氧基础' : ''),
    );
    _durationMinCtrl = TextEditingController(
      text: ((e?.plannedDurationSeconds ?? 3600) ~/ 60).toString(),
    );
    _loadCtrl = TextEditingController(text: (e?.plannedLoad ?? 60).toString());
    _descCtrl = TextEditingController(text: e?.description ?? '');
  }

  @override
  void dispose() {
    _dateCtrl.dispose();
    _titleCtrl.dispose();
    _durationMinCtrl.dispose();
    _loadCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.existing != null;
    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Text(
                      isEdit ? '编辑计划课表 / 备注' : '新增计划课表或日历备注',
                      style: context.sigma.pageTitle.copyWith(fontSize: 16),
                    ),
                    const Spacer(),
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close_rounded, size: 18),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                SegmentedButton<CalendarEventType>(
                  segments: CalendarEventType.values
                      .map(
                        (t) => ButtonSegment<CalendarEventType>(
                          value: t,
                          label: Text(t.labelZh),
                        ),
                      )
                      .toList(),
                  selected: <CalendarEventType>{_type},
                  onSelectionChanged: (set) =>
                      setState(() => _type = set.first),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _titleCtrl,
                  decoration: const InputDecoration(labelText: '标题'),
                ),
                const SizedBox(height: 12),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: TextField(
                        controller: _dateCtrl,
                        decoration: const InputDecoration(
                          labelText: '日期 (YYYY-MM-DD)',
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: DropdownButtonFormField<SportType>(
                        initialValue: _sport,
                        decoration: const InputDecoration(labelText: '运动项目'),
                        items: SportType.values
                            .map(
                              (s) => DropdownMenuItem<SportType>(
                                value: s,
                                child: Text(s.labelZh),
                              ),
                            )
                            .toList(),
                        onChanged: (v) {
                          if (v != null) setState(() => _sport = v);
                        },
                      ),
                    ),
                  ],
                ),
                if (_type != CalendarEventType.note) ...<Widget>[
                  const SizedBox(height: 12),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: TextField(
                          controller: _durationMinCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: '计划时长 (min)',
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: _loadCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: '目标负荷 (Load)',
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 6,
                    children: IntensityZone.values.take(6).map((z) {
                      final active = z == _zone;
                      return ChoiceChip(
                        label: Text(z.code),
                        selected: active,
                        selectedColor: context.sigma.tone(z.color).withValues(alpha: 0.25),
                        onSelected: (_) => setState(() => _zone = z),
                      );
                    }).toList(),
                  ),
                ],
                const SizedBox(height: 12),
                TextField(
                  controller: _descCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(labelText: '课表描述 / 备注'),
                ),
                if (_error case final message?)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      message,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                const SizedBox(height: 18),
                Row(
                  children: <Widget>[
                    if (isEdit)
                      TextButton.icon(
                        onPressed: () async {
                          final confirmed =
                              widget.isDevMode ||
                              await showDialog<bool>(
                                    context: context,
                                    builder: (dialogContext) => AlertDialog(
                                      title: const Text('删除日历条目？'),
                                      content: Text(
                                        '「${widget.existing!.title}」将从 Intervals.icu 日历删除。',
                                      ),
                                      actions: [
                                        TextButton(
                                          onPressed: () =>
                                              Navigator.of(dialogContext)
                                                  .pop(false),
                                          child: const Text('取消'),
                                        ),
                                        FilledButton(
                                          onPressed: () =>
                                              Navigator.of(dialogContext)
                                                  .pop(true),
                                          child: const Text('删除'),
                                        ),
                                      ],
                                    ),
                                  ) ==
                                  true;
                          if (!context.mounted || !confirmed) return;
                          Navigator.of(context).pop(
                            const EventDialogResult(
                              action: EventDialogAction.delete,
                            ),
                          );
                        },
                        icon: Icon(
                          Icons.delete_outline_rounded,
                          size: 16,
                          color: context.sigma.statusFatigue,
                        ),
                        label: Text(
                          '删除',
                          style: TextStyle(color: context.sigma.statusFatigue),
                        ),
                      ),
                    const Spacer(),
                    OutlinedButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('取消'),
                    ),
                    const SizedBox(width: 10),
                    FilledButton(
                      onPressed: () {
                        final mins = int.tryParse(_durationMinCtrl.text.trim());
                        final load = int.tryParse(_loadCtrl.text.trim());
                        final name = _titleCtrl.text.trim();
                        final date = _dateCtrl.text.trim();
                        final parsedDate = DateTime.tryParse(date);
                        if (name.isEmpty ||
                            parsedDate == null ||
                            date !=
                                parsedDate.toIso8601String().split('T').first) {
                          setState(() => _error = '请输入标题和有效日期（YYYY-MM-DD）。');
                          return;
                        }
                        final isNote = _type == CalendarEventType.note;
                        if (!isNote &&
                            (mins == null ||
                                mins < 0 ||
                                load == null ||
                                load < 0)) {
                          setState(() => _error = '请输入有效的时长和负荷。');
                          return;
                        }
                        final ev = CalendarEvent(
                          id: widget.existing?.id ?? '',
                          date: date,
                          type: _type,
                          title: name,
                          sport: _sport,
                          plannedDurationSeconds: isNote ? 0 : mins! * 60,
                          plannedLoad: isNote ? 0 : load!,
                          targetZone: _zone,
                          description: _descCtrl.text.trim(),
                        );
                        Navigator.of(context).pop(
                          EventDialogResult(
                            action: EventDialogAction.save,
                            event: ev,
                          ),
                        );
                      },
                      child: Text(
                        widget.isDevMode ? '保存' : (isEdit ? '更新并写透' : '创建并写透'),
                      ),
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

/// Activity R&W Edit Drawer/Dialog (`PATCH /api/v1/activities/{id}`).
Future<ActivityUpdatePatch?> showActivityEditModal(
  BuildContext context, {
  required ActivitySummary activity,
  bool isDevMode = false,
}) {
  return showDialog<ActivityUpdatePatch>(
    context: context,
    builder: (ctx) =>
        _ActivityEditDialog(activity: activity, isDevMode: isDevMode),
  );
}

class _ActivityEditDialog extends StatefulWidget {
  const _ActivityEditDialog({required this.activity, required this.isDevMode});
  final ActivitySummary activity;
  final bool isDevMode;

  @override
  State<_ActivityEditDialog> createState() => _ActivityEditDialogState();
}

class _ActivityEditDialogState extends State<_ActivityEditDialog> {
  late final TextEditingController _titleCtrl;
  late final TextEditingController _notesCtrl;
  late final TextEditingController _tagsCtrl;
  int? _rpe;
  int? _feel;

  @override
  void initState() {
    super.initState();
    _titleCtrl = TextEditingController(text: widget.activity.title);
    _notesCtrl = TextEditingController(text: widget.activity.notes);
    _tagsCtrl = TextEditingController(text: widget.activity.tags.join(', '));
    final rpe = widget.activity.rpe;
    final feel = widget.activity.feel;
    _rpe = rpe != null && rpe >= 1 && rpe <= 10 ? rpe : null;
    _feel = feel != null && feel >= 1 && feel <= 5 ? feel : null;
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _notesCtrl.dispose();
    _tagsCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 500),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Text(
                      '编辑活动与训练复盘',
                      style: context.sigma.pageTitle.copyWith(fontSize: 16),
                    ),
                    const Spacer(),
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close_rounded, size: 18),
                    ),
                  ],
                ),
                Text(
                  widget.isDevMode ? '保存到本次运行的示例数据' : '保存将立即写入 Intervals.icu',
                  style: context.sigma.caption,
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _titleCtrl,
                  decoration: const InputDecoration(labelText: '活动名称'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _notesCtrl,
                  maxLines: 4,
                  decoration: const InputDecoration(
                    labelText: '训练复盘笔记 (Markdown)',
                    alignLabelWithHint: true,
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: <Widget>[
                    Text('RPE (1~10)', style: context.sigma.microLabel),
                    const Spacer(),
                    Text(
                      _rpe == null ? '未记录' : '$_rpe / 10',
                      style: context.sigma.compactMetric.copyWith(
                        color: context.sigma.accentAcid,
                      ),
                    ),
                  ],
                ),
                Slider(
                  value: (_rpe ?? 5).toDouble(),
                  min: 1,
                  max: 10,
                  divisions: 9,
                  activeColor: context.sigma.accentAcid,
                  onChanged: (v) => setState(() => _rpe = v.round()),
                ),
                const SizedBox(height: 6),
                Row(
                  children: <Widget>[
                    Text('主观感觉 FEEL (1~5)', style: context.sigma.microLabel),
                    const Spacer(),
                    Text(
                      _feel == null ? '未记录' : '$_feel / 5',
                      style: context.sigma.compactMetric.copyWith(
                        color: context.sigma.accentForest,
                      ),
                    ),
                  ],
                ),
                Slider(
                  value: (_feel ?? 3).toDouble(),
                  min: 1,
                  max: 5,
                  divisions: 4,
                  activeColor: context.sigma.accentForest,
                  onChanged: (v) => setState(() => _feel = v.round()),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _tagsCtrl,
                  decoration: const InputDecoration(
                    labelText: '标签 (逗号分隔)',
                    hintText: '阈值, 室外, 补给测试',
                  ),
                ),
                const SizedBox(height: 18),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: <Widget>[
                    OutlinedButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('取消'),
                    ),
                    const SizedBox(width: 10),
                    FilledButton(
                      onPressed: () {
                        final tags = _tagsCtrl.text
                            .split(',')
                            .map((s) => s.trim())
                            .where((s) => s.isNotEmpty)
                            .toList();
                        final activity = widget.activity;
                        final title = _titleCtrl.text.trim();
                        final notes = _notesCtrl.text.trim();
                        final patch = ActivityUpdatePatch(
                          title: title.isEmpty || title == activity.title
                              ? null
                              : title,
                          notes: notes == activity.notes ? null : notes,
                          rpe: _rpe == activity.rpe ? null : _rpe,
                          feel: _feel == activity.feel ? null : _feel,
                          tags: listEquals(tags, activity.tags) ? null : tags,
                        );
                        Navigator.of(context)
                            .pop(patch.toJson().isEmpty ? null : patch);
                      },
                      child: Text(widget.isDevMode ? '保存' : '保存并写透'),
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
