import 'package:material_ui/material_ui.dart';
import 'package:sports_sigma_app/training.dart';

import 'core.dart';
import 'records.dart';

Future<ActivitySummary?> editWorkout(
  BuildContext context,
  TrainingLog log,
  SportType sport, {
  ActivitySummary? existing,
}) => push<ActivitySummary>(context, _Editor(log, sport, existing: existing));
Future<void> editBody(
  BuildContext context,
  TrainingLog log, {
  DateTime? date,
}) => push<void>(context, _Editor(log, null, day: date));

class _Editor extends StatefulWidget {
  const _Editor(this.log, this.sport, {this.existing, this.day});
  final TrainingLog log;
  final SportType? sport;
  final ActivitySummary? existing;
  final DateTime? day;
  @override
  State<_Editor> createState() => _EditorState();
}

class _EditorState extends State<_Editor> {
  final form = GlobalKey<FormState>();
  final fields = <String, TextEditingController>{};
  bool busy = false;
  late DateTime date;
  bool get body => widget.sport == null;
  String get day => isoDay(date);
  @override
  void initState() {
    super.initState();
    final a = widget.existing;
    date = widget.day ?? (a == null ? DateTime.now() : DateTime.parse(a.date));
    if (body) {
      loadBody();
      return;
    }
    put('训练名称', a?.title);
    put('时长', a == null ? null : a.durationSeconds ~/ 60);
    put('距离', a == null || a.distanceKm == 0 ? null : a.distanceKm);
    put('训练负荷', a?.hasTrainingLoad == true ? a?.trainingLoad : null);
    put('消耗', a?.caloriesKcal);
    put('平均心率', a?.avgHr);
    put('训练笔记', a?.notes);
    put('平均功率', a?.avgPowerW);
    put('平均踏频', a?.avgCadence);
    put('累计爬升', a?.elevationGainM);
  }

  void put(String label, Object? value) =>
      (fields[label] ??= TextEditingController()).text =
          value?.toString() ?? '';
  void loadBody() {
    final b = widget.log.body[day];
    put('体重', b?.weightKg);
    put('静息心率', b?.restingHr);
    put('心率变异性', b?.hrvMs);
    put('睡眠', b?.sleepHours);
  }

  @override
  void dispose() {
    for (final c in fields.values) {
      c.dispose();
    }
    super.dispose();
  }

  String get(String label) => fields[label]!.text.trim();
  int? integer(String label) => int.tryParse(get(label));
  double? decimal(String label) => double.tryParse(get(label));
  Future<void> save() async {
    if (!form.currentState!.validate()) return;
    if (body && fields.values.every((c) => c.text.trim().isEmpty)) {
      toast(context, '请至少填写一项身体数据');
      return;
    }
    setState(() => busy = true);
    try {
      if (body) {
        await widget.log.saveBody(
          WellnessEntry(
            date: day,
            weightKg: decimal('体重'),
            restingHr: integer('静息心率'),
            hrvMs: decimal('心率变异性'),
            sleepHours: decimal('睡眠'),
          ),
        );
        if (mounted) Navigator.pop(context);
      } else {
        final seconds = integer('时长')! * 60;
        final dist = decimal('距离') ?? 0;
        final load = integer('训练负荷');
        final a = ActivitySummary(
          id:
              widget.existing?.id ??
              'manual${DateTime.now().microsecondsSinceEpoch}',
          date: day,
          title: get('训练名称').isEmpty
              ? '${widget.sport!.labelZh}训练'
              : get('训练名称'),
          sport: widget.sport!,
          durationSeconds: seconds,
          distanceKm: dist,
          trainingLoad: load ?? 0,
          hasTrainingLoad: load != null,
          primaryZone: IntensityZone.z2,
          caloriesKcal: integer('消耗'),
          avgHr: integer('平均心率'),
          avgPowerW: integer('平均功率'),
          avgCadence: integer('平均踏频'),
          elevationGainM: decimal('累计爬升'),
          notes: get('训练笔记'),
          avgPaceSecPerKm: dist > 0 ? (seconds / dist).round() : null,
        );
        await widget.log.save(a);
        if (mounted) Navigator.pop(context, a);
      }
    } catch (_) {
      if (mounted) {
        setState(() => busy = false);
        toast(context, '保存失败，请检查手机存储空间');
      }
    }
  }

  Widget field(
    String label, [
    String? unit,
    num max = 99999,
    bool fractional = false,
    num min = 0,
  ]) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: TextFormField(
      controller: fields[label],
      keyboardType: unit == null
          ? TextInputType.text
          : TextInputType.numberWithOptions(decimal: fractional),
      textInputAction: TextInputAction.next,
      maxLines: label == '训练笔记' ? 3 : 1,
      maxLength: unit == null ? (label == '训练笔记' ? 500 : 60) : null,
      decoration: InputDecoration(
        labelText: label,
        floatingLabelBehavior: FloatingLabelBehavior.always,
        suffixText: unit,
        counterText: '',
        hintText: label == '时长' ? '必填' : '选填',
      ),
      validator: (value) {
        if (unit == null) return null;
        final v = value?.trim() ?? '';
        if (v.isEmpty) return label == '时长' ? '请填写时长' : null;
        final x = fractional ? double.tryParse(v) : int.tryParse(v);
        if (x == null || !x.isFinite || x < min || x > max) {
          return '请填 $min–$max${fractional ? '' : ' 的整数'}';
        }
        return null;
      },
    ),
  );
  Widget pair(Widget a, Widget b) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(child: a),
      const SizedBox(width: 12),
      Expanded(child: b),
    ],
  );
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(
        body
            ? '身体记录'
            : '${widget.existing == null ? '记录' : '编辑'}${widget.sport!.labelZh}',
      ),
    ),
    body: Form(
      key: form,
      child: ListView(
        padding: EdgeInsets.fromLTRB(
          18,
          18,
          18,
          18 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          context.panel([
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.calendar_month_rounded, color: context.tint),
              title: Text(day),
              trailing: const Icon(Icons.expand_more),
              onTap: () async {
                final result = await showDatePicker(
                  context: context,
                  initialDate: date,
                  firstDate: DateTime(1970),
                  lastDate: DateTime.now(),
                );
                if (result != null && mounted) {
                  setState(() {
                    date = result;
                    if (body) loadBody();
                  });
                }
              },
            ),
            g16,
            if (body) ...[
              pair(
                field('体重', 'kg', 600, true, 1),
                field('静息心率', 'bpm', 300, false, 1),
              ),
              pair(
                field('心率变异性', 'ms', 2000, true),
                field('睡眠', 'h', 24, true),
              ),
              context.sub('按日期保存在本机。同一天优先展示手动填写的项目，留空的项目使用同步值。'),
            ] else ...[
              field('训练名称'),
              pair(
                field('时长', '分钟', 10080, false, 1),
                field('距离', 'km', 5000, true),
              ),
              pair(field('训练负荷', 'TSS', 10000), field('消耗', 'kcal', 99999)),
              if (widget.sport == SportType.cycling) ...[
                pair(field('平均功率', 'W', 3000), field('平均踏频', 'rpm', 300)),
                pair(
                  field('平均心率', 'bpm', 300, false, 1),
                  field('累计爬升', 'm', 50000, true),
                ),
              ] else
                field('平均心率', 'bpm', 300, false, 1),
              field('训练笔记'),
              context.sub('仅保存在本机。已从 Intervals.icu 同步的训练无需重复记录。未知的指标请留空。'),
            ],
          ]),
          g24,
          FilledButton(
            onPressed: busy ? null : save,
            child: const Text('保存到本机'),
          ),
        ],
      ),
    ),
  );
}
