import 'package:material_ui/material_ui.dart';
import 'package:sports_sigma_app/training.dart';

import '../core/core.dart';
import '../core/entry.dart';
import '../core/records.dart';
import 'module.dart';
import 'agent.dart';

abstract class EnduranceModule extends SportModule implements EnduranceProfile {
  const EnduranceModule();
  Map<String, String> metrics(ActivitySummary a);
  @override
  String get label => type.labelZh;
  @override
  String get viewLabel => '训练与报告';
  @override
  String get createLabel => '记录$label';
  @override
  Future<void> view(BuildContext context, SportContext sports) =>
      push<void>(context, _Sessions(sports, this));
  @override
  Future<void> create(BuildContext context, SportContext sports) async {
    final a = await editWorkout(context, sports.log, type);
    if (context.mounted && a != null) await open(context, sports, a);
  }

  @override
  Future<void> open(
    BuildContext context,
    SportContext sports,
    ActivitySummary a,
  ) => push<void>(context, _Detail(sports, a, this));
}

class _Sessions extends StatefulWidget {
  const _Sessions(this.sports, this.module);
  final EnduranceModule module;
  final SportContext sports;
  @override
  State<_Sessions> createState() => _SessionsState();
}

class _SessionsState extends State<_Sessions> {
  bool reports = false;
  @override
  Widget build(BuildContext context) {
    final sports = widget.sports;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.module.label),
        actions: [
          IconButton(
            tooltip: widget.module.createLabel,
            icon: const Icon(Icons.add),
            onPressed: () => widget.module.create(context, sports),
          ),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
            child: SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: false, label: Text('训练记录')),
                ButtonSegment(value: true, label: Text('分析报告')),
              ],
              showSelectedIcon: false,
              selected: {reports},
              onSelectionChanged: (v) => setState(() => reports = v.first),
            ),
          ),
          Expanded(
            child: reports
                ? ListView(
                    padding: const EdgeInsets.all(18),
                    children: [
                      _Reports(
                        EnduranceAgent(sports.log, sports.sigma, widget.module),
                      ),
                    ],
                  )
                : WorkoutList(
                    widget.module.type,
                    sports,
                    module: widget.module,
                  ),
          ),
        ],
      ),
    );
  }
}

class _Detail extends StatefulWidget {
  const _Detail(this.sports, this.run, this.module);
  final EnduranceModule module;
  final SportContext sports;
  final ActivitySummary run;
  @override
  State<_Detail> createState() => _DetailState();
}

class _DetailState extends State<_Detail> {
  late ActivitySummary a = widget.run;
  late final agent = EnduranceAgent(
    widget.sports.log,
    widget.sports.sigma,
    widget.module,
  );
  bool busy = false;
  Future<void> analyze() async {
    if (!config.keys[config.provider]) {
      await push(context, const Preferences());
      if (mounted) setState(() {});
      return;
    }
    final provider = config.provider, model = config.models[provider];
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('生成${widget.module.label}报告？'),
        content: Text(
          '将本次训练的时长、距离、心率、配速或功率、踏频、爬升、训练笔记和可用分段（最多前 80 圈）发送给 ${providers[provider]} 的 $model。使用你的 API 额度，不发送 GPS 路线。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('确认生成'),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    setState(() => busy = true);
    try {
      final row = await agent.analyze(a, provider, model);
      if (mounted) await push(context, _Report(row));
    } catch (e) {
      if (mounted) {
        toast(context, e is Problem ? e.message : '生成或保存失败，请检查网络和本机存储。');
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final sports = widget.sports;
    final local = TrainingLog.local(a);
    return Scaffold(
      appBar: AppBar(
        title: Text('${widget.module.label}分析'),
        actions: [
          IconButton(
            tooltip: '模型设置',
            icon: const Icon(Icons.tune),
            onPressed: busy
                ? null
                : () async {
                    await push(context, const Preferences());
                    if (mounted) setState(() {});
                  },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          Text(a.title, style: context.face(26, context.ink, FontWeight.w800)),
          g8,
          context.sub(
            '${a.date}    /    ${local ? '本机手动记录' : 'Intervals.icu'}',
          ),
          g16,
          context.panel([
            Row(
              children: [
                Expanded(
                  child: _metric(
                    '距离 · km',
                    a.distanceKm > 0 ? a.distanceKm.toStringAsFixed(2) : '—',
                  ),
                ),
                Expanded(
                  child: _metric('运动时长', compactDuration(a.durationSeconds)),
                ),
                for (final m in widget.module.metrics(a).entries.take(1))
                  Expanded(child: _metric(m.key, m.value)),
              ],
            ),
            g16,
            Row(
              children: [
                Expanded(child: _metric('心率 · bpm', metric(a.avgHr))),
                Expanded(
                  child: _metric(
                    '负荷 · TSS',
                    metric(a.hasTrainingLoad ? a.trainingLoad : null),
                  ),
                ),
                Expanded(child: _metric('热量 · kcal', metric(a.caloriesKcal))),
              ],
            ),
            if (widget.module.metrics(a).length > 1) ...[
              g16,
              Row(
                children: [
                  for (final m in widget.module.metrics(a).entries.skip(1))
                    Expanded(child: _metric(m.key, m.value)),
                ],
              ),
            ],
            if (a.notes.isNotEmpty) ...[
              g16,
              Text(a.notes, style: context.face(14)),
            ],
            g16,
            OutlinedButton.icon(
              icon: Icon(local ? Icons.edit_outlined : Icons.show_chart),
              label: Text(local ? '编辑记录' : '查看曲线、分段与训练教练'),
              onPressed: busy
                  ? null
                  : () async {
                      if (!local) {
                        sports.openSigma(a);
                        return;
                      }
                      final updated = await editWorkout(
                        context,
                        sports.log,
                        a.sport,
                        existing: a,
                      );
                      if (updated != null && mounted) {
                        setState(() => a = updated);
                      }
                    },
            ),
            g8,
            sports.media(a),
          ]),
          g16,
          context.panel([
            Row(
              children: [
                Icon(
                  Icons.auto_awesome,
                  color: widget.module.accent(context),
                  size: 20,
                ),
                const SizedBox(width: 8),
                context.heading('${widget.module.label} AI 教练'),
              ],
            ),
            g8,
            context.sub(
              local
                  ? '按实填数据分析节奏和强度，给出调整方法与下次训练建议。'
                  : '根据原始圈和同步分段分析${widget.module.description}。',
            ),
            g16,
            if (busy) ...[
              const LinearProgressIndicator(),
              g8,
              context.sub('正在分析，报告会保存到本机…'),
            ] else
              FilledButton(
                onPressed: analyze,
                child: Text(
                  config.keys[config.provider]
                      ? '生成${widget.module.label}报告 · ${providers[config.provider]}'
                      : '配置 AI 模型',
                ),
              ),
          ]),
          g24,
          context.heading('历史报告'),
          g8,
          _Reports(agent, id: a.id),
        ],
      ),
    );
  }

  Widget _metric(String name, String value) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(name, style: context.face(12, context.grey)),
      FittedBox(
        child: Text(
          value,
          style: context.face(21, context.ink, FontWeight.w700),
        ),
      ),
    ],
  );
}

class _Reports extends StatelessWidget {
  const _Reports(this.agent, {this.id});
  final EnduranceAgent agent;
  final String? id;
  @override
  Widget build(BuildContext context) => FutureBuilder<List<Json>>(
    future: agent.history(id: id),
    builder: (context, snap) {
      if (snap.hasError) return context.sub('无法读取报告，请检查存储空间。');
      if (!snap.hasData) return const LinearProgressIndicator();
      if (snap.data!.isEmpty) {
        return context.sub('还没有${agent.module.label}报告。选择一条训练记录，生成 AI 分析。');
      }
      return Column(
        children: [
          for (final r in snap.data!)
            ListTile(
              leading: Icon(Icons.article_outlined, color: context.tint),
              title: Text(r['title']),
              subtitle: context.sub(
                '${r["created"].substring(0, 16).replaceFirst("T", " ")}  ·  ${r["model"]}',
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => push(context, _Report(r)),
            ),
        ],
      );
    },
  );
}

class _Report extends StatelessWidget {
  const _Report(this.r);
  final Json r;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text('${r["sport"] == "cycling" ? "骑行" : "跑步"}报告')),
    body: ListView(
      padding: const EdgeInsets.all(18),
      children: [
        context.heading(r['title']),
        g8,
        context.sub('${r["date"]}  ·  ${r["model"]}  ·  AI 生成'),
        g24,
        for (final e in reviewSections.entries) ...[
          context.panel([
            Text(
              e.value,
              style: context.face(16, context.tint, FontWeight.bold),
            ),
            g8,
            SelectableText(
              r['sections'][e.key],
              style: context.face(16).copyWith(height: 1.65),
            ),
          ]),
          g16,
        ],
        context.sub('训练摘要在生成时保存。请结合实际感受核对建议。'),
      ],
    ),
  );
}
