import 'dart:math' as math;

import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:material_ui/material_ui.dart';
import 'package:sports_sigma_app/training.dart';

import '../core/core.dart';
import '../core/entry.dart';
import '../core/jobs.dart';
import '../weekly/studio.dart';
import '../core/records.dart';
import '../sports/module.dart';

part 'light_overview.dart';

class Overview extends StatefulWidget {
  const Overview({
    super.key,
    required this.sports,
    required this.modules,
    required this.add,
    required this.sync,
    required this.refresh,
    required this.calendar,
    required this.tasks,
    required this.pending,
  });
  final SportContext sports;
  final Map<SportType, SportModule> modules;
  final VoidCallback add, sync, tasks;
  final ValueChanged<DateTime> calendar;
  final Future<void> Function() refresh;
  final int pending;
  @override
  State<Overview> createState() => _OverviewState();
}

class _OverviewState extends State<Overview> {
  DateTime? selected;
  SportType? filter;
  int? selectedDay;
  DateTime get today => calendarDay(DateTime.now());
  DateTime get monday => selected ?? weekMonday(today);
  bool get current => monday == weekMonday(today);
  AppController get ctrl => widget.sports.sigma;
  bool get connected => ctrl.connectedAthleteId != null;
  void change(DateTime? date) {
    setState(() {
      selected = date;
      selectedDay = null;
    });
    if (connected &&
        ctrl.weeks.isNotEmpty &&
        isoDay(monday).compareTo(ctrl.weeks.last.weekStart) < 0) {
      ctrl.loadMoreHistoricalWeeks();
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.sports.totals.week(monday);
    final day = selectedDay == null
        ? (current ? today : monday.add(const Duration(days: 6)))
        : monday.add(Duration(days: selectedDay!));
    final body = widget.sports.log.wellness(isoDay(day), ctrl.weeks);
    final week = ctrl.weeks
        .where((w) => w.weekStart == isoDay(monday) && !w.isPlaceholder)
        .firstOrNull;
    final inView = selectedDay == null ? t : t.day(day);
    final feed = inView.activities.where(
      (a) => filter == null || filter == a.sport,
    );
    final historyUnavailable = connected && week == null;
    return RefreshIndicator(
      onRefresh: widget.refresh,
      child: ListView(
        key: const PageStorageKey('overview'),
        physics: const AlwaysScrollableScrollPhysics(),
        padding: context.tabInsets(top: context.isLight ? 16 : 8, bottom: 28),
        children: [
          if (context.isLight) ...[
            _lightHeader(context, widget),
            if (ctrl.syncStatus == SyncStatus.error ||
                ctrl.syncStatus == SyncStatus.offline)
              Text(ctrl.syncBannerText, style: context.face(12, context.warn)),
            g8,
          ] else ...[
            Row(
              children: [
                Container(
                  height: 29,
                  width: 29,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: context.tint,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Text(
                    'Σ',
                    style: context
                        .face(21, context.onAccent, FontWeight.w900)
                        .copyWith(height: 1),
                  ),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    'SIGMA SPORTS',
                    style: context
                        .face(16, context.ink, FontWeight.w900)
                        .copyWith(
                          letterSpacing: 1.3,
                          fontStyle: FontStyle.italic,
                        ),
                  ),
                ),
                IconButton(
                  tooltip: connected ? '同步训练' : '连接 Intervals.icu',
                  onPressed: widget.sync,
                  icon: ctrl.syncStatus == SyncStatus.syncing
                      ? const SizedBox.square(
                          dimension: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Icon(
                          connected ? Icons.sync : Icons.cloud_outlined,
                          color: context.grey,
                        ),
                ),
                IconButton.filled(
                  tooltip: '添加记录',
                  onPressed: widget.add,
                  icon: const Icon(Icons.add_rounded),
                ),
              ],
            ),
            if (ctrl.syncStatus == SyncStatus.error ||
                ctrl.syncStatus == SyncStatus.offline)
              Text(ctrl.syncBannerText, style: context.face(12, context.warn)),
            g8,
            Row(
              children: [
                Expanded(
                  child: Text(
                    current ? '本周总览' : '训练总览',
                    style: context.face(25, context.ink, FontWeight.w800),
                  ),
                ),
                IconButton(
                  onPressed: () =>
                      change(monday.subtract(const Duration(days: 7))),
                  icon: const Icon(Icons.chevron_left),
                  tooltip: '上一周',
                ),
                InkWell(
                  onTap: () => change(null),
                  child: Text(
                    dateRange(monday),
                    style: context.face(
                      13,
                      current ? context.grey : context.tint,
                      FontWeight.w600,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: current
                      ? null
                      : () => change(monday.add(const Duration(days: 7))),
                  icon: const Icon(Icons.chevron_right),
                  tooltip: '下一周',
                ),
              ],
            ),
            g8,
          ],
          _LoadCard(
            t,
            monday,
            selectedDay,
            (i) => setState(() => selectedDay = i == selectedDay ? null : i),
            week: week,
            calendar: connected ? () => widget.calendar(monday) : null,
          ),
          const SizedBox(height: 10),
          ValueListenableBuilder(
            valueListenable: weeklyTasks,
            builder: (context, list, _) {
              final active = list.where(activeTask).firstOrNull;
              final exporting = active != null;
              return Material(
                color: context.isLight ? context.card : const Color(0xff1a2621),
                borderRadius: BorderRadius.circular(14),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => push(
                    context,
                    WeeklyStudio(widget.sports, monday, history: exporting),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 13,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          context.isLight
                              ? CupertinoIcons.play_rectangle_fill
                              : Icons.movie_creation_outlined,
                          color: context.isLight
                              ? SigmaLight.indigo
                              : context.tint,
                          size: 20,
                        ),
                        const SizedBox(width: 9),
                        Expanded(
                          child: Text(
                            exporting
                                ? '周报视频 · ${active['progress']}%'
                                : '导出周报视频',
                            style: context.face(
                              context.isLight ? 16 : 14,
                              context.ink,
                              FontWeight.bold,
                            ),
                          ),
                        ),
                        Expanded(
                          child: Text(
                            exporting ? '后台任务' : '照片 · 视频 · AI 剪辑',
                            textAlign: TextAlign.end,
                            style: context.face(12, context.grey),
                          ),
                        ),
                        const SizedBox(width: 4),
                        Icon(
                          Icons.chevron_right,
                          color: context.grey,
                          size: 17,
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
          if (historyUnavailable) ...[
            g8,
            Text(
              ctrl.isLoadingMoreWeeks ? '正在加载本周记录…' : '本周同步数据尚未加载，当前仅汇总手动记录。',
              style: context.face(12, context.warn),
            ),
          ],
          if (!current)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () => change(null),
                child: const Text('回到本周'),
              ),
            ),
          g16,
          Material(
            color: context.card,
            borderRadius: BorderRadius.circular(18),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => editBody(context, widget.sports.log, date: day),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 13, 14, 15),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Icon(
                          context.isLight
                              ? CupertinoIcons.heart_fill
                              : Icons.monitor_heart_outlined,
                          color: context.isLight
                              ? SigmaLight.heart
                              : const Color(0xffff937e),
                          size: 19,
                        ),
                        const SizedBox(width: 7),
                        Text(
                          '身体数据',
                          style: context.face(16, context.ink, FontWeight.bold),
                        ),
                        const Spacer(),
                        Text(
                          day == today ? '今天' : shortDate(day),
                          style: context.face(12, context.grey),
                        ),
                        const SizedBox(width: 4),
                        Icon(
                          context.isLight
                              ? CupertinoIcons.chevron_right
                              : Icons.edit_outlined,
                          size: 15,
                          color: context.grey,
                        ),
                      ],
                    ),
                    const SizedBox(height: 13),
                    Row(
                      children: [
                        _measure(
                          context,
                          '静息心率',
                          body.restingHr?.toString(),
                          'bpm',
                        ),
                        _measure(
                          context,
                          'HRV',
                          body.hrvMs?.round().toString(),
                          'ms',
                        ),
                        _measure(
                          context,
                          '睡眠',
                          body.sleepHours?.toStringAsFixed(1),
                          'h',
                        ),
                        _measure(
                          context,
                          '体重',
                          body.weightKg?.toStringAsFixed(1),
                          'kg',
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (widget.pending > 0) ...[
            g8,
            Material(
              color: context.well,
              borderRadius: BorderRadius.circular(15),
              child: ListTile(
                leading: const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                title: Text('羽毛球后台任务 · ${widget.pending}'),
                trailing: const Icon(Icons.chevron_right),
                onTap: widget.tasks,
              ),
            ),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Text(
                  selectedDay == null ? '运动记录' : '${shortDate(day)} 记录',
                  style: context.face(
                    context.isLight ? 21 : 18,
                    context.ink,
                    FontWeight.w700,
                  ),
                ),
              ),
              if (selectedDay != null)
                TextButton(
                  onPressed: () => setState(() => selectedDay = null),
                  child: const Text('全周'),
                ),
              PopupMenuButton<String>(
                tooltip: '筛选运动',
                onSelected: (v) => setState(
                  () => filter = v.isEmpty ? null : SportType.values.byName(v),
                ),
                itemBuilder: (c) => [
                  const PopupMenuItem(value: '', child: Text('全部运动')),
                  for (final type in widget.modules.keys)
                    PopupMenuItem(value: type.name, child: Text(type.labelZh)),
                ],
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  child: Row(
                    children: [
                      Text(
                        filter?.labelZh ?? '全部运动',
                        style: context.isLight
                            ? context.face(14, context.tint)
                            : context.face(13, context.grey),
                      ),
                      Icon(
                        Icons.keyboard_arrow_down,
                        color: context.isLight ? context.tint : context.grey,
                        size: 18,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          if (feed.isEmpty) ...[
            if (filter != null || selectedDay != null) ...[
              context.sub('没有符合筛选条件的记录。'),
              g8,
            ],
            if (filter == null && selectedDay == null) ...[
              Row(
                children: [
                  _quick(widget.modules[SportType.running]!),
                  const SizedBox(width: 12),
                  _quick(widget.modules[SportType.badminton]!),
                ],
              ),
              g8,
              if (!connected)
                TextButton.icon(
                  onPressed: widget.sync,
                  icon: const Icon(Icons.cloud_sync_outlined, size: 17),
                  label: const Text('连接 Intervals.icu 同步训练'),
                )
              else
                context.sub('本周暂无记录，可以手动添加或下拉同步。'),
            ] else
              OutlinedButton(onPressed: widget.add, child: const Text('添加记录')),
          ],
          for (final a in feed) ...[
            WorkoutTile(
              a,
              () => widget.modules[a.sport]!.open(context, widget.sports, a),
              sports: widget.sports,
              color: widget.modules[a.sport]!.accent(context),
              remove: TrainingLog.local(a)
                  ? () => widget.sports.log.remove(a)
                  : null,
            ),
            g8,
          ],
        ],
      ),
    );
  }

  Widget _quick(SportModule module) => Expanded(
    child: Material(
      color: module.accent(context).withValues(alpha: .105),
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => module.create(context, widget.sports),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  SportGlyph(
                    module.type,
                    color: module.accent(context),
                    size: 27,
                  ),
                  const Spacer(),
                  Icon(
                    Icons.arrow_outward_rounded,
                    size: 18,
                    color: module.accent(context),
                  ),
                ],
              ),
              g8,
              Text(
                module.type == SportType.running ? '记录跑步' : '分析羽球视频',
                style: context.face(15, context.ink, FontWeight.bold),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

Widget _measure(
  BuildContext context,
  String name,
  String? value,
  String unit, {
  Icon? icon,
}) => Expanded(
  child: Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (context.isLight)
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            children: [
              if (icon != null) ...[icon, const SizedBox(width: 4)],
              Text(name, style: context.face(13, context.grey)),
            ],
          ),
        )
      else
        Text(name, style: context.face(12, context.grey)),
      const SizedBox(height: 3),
      FittedBox(
        fit: BoxFit.scaleDown,
        child: Text.rich(
          TextSpan(
            text: value ?? '—',
            style: context.face(20, context.ink, FontWeight.w700),
            children: [
              TextSpan(text: ' $unit', style: context.face(11, context.grey)),
            ],
          ),
        ),
      ),
    ],
  ),
);

class _LoadCard extends StatelessWidget {
  const _LoadCard(
    this.t,
    this.monday,
    this.selected,
    this.select, {
    this.week,
    this.calendar,
  });
  final Totals t;
  final DateTime monday;
  final int? selected;
  final ValueChanged<int> select;
  final WeekSummary? week;
  final VoidCallback? calendar;
  @override
  Widget build(BuildContext context) {
    final days = [
      for (int i = 0; i < 7; i++) t.day(monday.add(Duration(days: i))),
    ];
    final maxLoad = days.fold<int>(1, (n, d) => math.max(n, d.load ?? 0));
    final today = calendarDay(DateTime.now());
    return Container(
      padding: const EdgeInsets.fromLTRB(17, 16, 17, 15),
      decoration: context.isLight
          ? BoxDecoration(
              color: context.card,
              borderRadius: BorderRadius.circular(21),
            )
          : BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: const Color(0xff304132)),
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color(0xff243724),
                  Color(0xff18251f),
                  Color(0xff14201b),
                ],
              ),
            ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (context.isLight)
            _lightChart(context, days, maxLoad, today)
          else
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  flex: 4,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '训练负荷',
                        style: context.face(13, const Color(0xffd6eacb)),
                      ),
                      FittedBox(
                        child: Text.rich(
                          TextSpan(
                            text: metric(t.load),
                            style: context
                                .face(42, context.tint, FontWeight.w800)
                                .copyWith(height: 1.22, letterSpacing: -1.5),
                            children: [
                              TextSpan(
                                text: '  TSS',
                                style: context
                                    .face(13, context.tint, FontWeight.w700)
                                    .copyWith(letterSpacing: 0),
                              ),
                            ],
                          ),
                        ),
                      ),
                      if ((week?.plannedLoad ?? 0) > 0)
                        Text(
                          '计划 ${week!.plannedLoad} TSS',
                          style: context.face(12, context.grey),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 6,
                  child: Row(
                    children: [
                      for (int i = 0; i < 7; i++)
                        Expanded(
                          child: Builder(
                            builder: (context) {
                              final d = monday.add(Duration(days: i)),
                                  v = days[i].load;
                              final color = selected == i
                                  ? context.sky
                                  : d == today
                                  ? context.tint
                                  : const Color(0xff94c765);
                              return Semantics(
                                button: true,
                                selected: selected == i,
                                label: '${shortDate(d)} ${metric(v)} TSS',
                                child: InkWell(
                                  onTap: d.isAfter(today)
                                      ? null
                                      : () => select(i),
                                  borderRadius: BorderRadius.circular(9),
                                  child: Column(
                                    children: [
                                      SizedBox(
                                        height: 17,
                                        child: FittedBox(
                                          child: Text(
                                            v == null ? '' : '$v',
                                            style: context.face(
                                              10,
                                              color,
                                              FontWeight.bold,
                                            ),
                                          ),
                                        ),
                                      ),
                                      Container(
                                        width: 12,
                                        height: 44,
                                        alignment: Alignment.bottomCenter,
                                        decoration: BoxDecoration(
                                          color: context.ink.withValues(
                                            alpha: .062,
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            6,
                                          ),
                                        ),
                                        child: Container(
                                          height: v == null || v == 0
                                              ? 2
                                              : math.max(4, 44 * v / maxLoad),
                                          decoration: BoxDecoration(
                                            color: v == null
                                                ? context.ink.withValues(
                                                    alpha: .24,
                                                  )
                                                : color,
                                            borderRadius: BorderRadius.circular(
                                              6,
                                            ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 5),
                                      Text(
                                        '一二三四五六日'[i],
                                        style: context.face(
                                          11,
                                          selected == i || d == today
                                              ? color
                                              : context.grey,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          Divider(height: 29, color: context.ink.withValues(alpha: .12)),
          Row(
            children: [
              _measure(
                context,
                '总消耗',
                t.kcal == null ? null : metric(t.kcal),
                'kcal',
                icon: const Icon(
                  CupertinoIcons.flame_fill,
                  size: 15,
                  color: SigmaLight.heart,
                ),
              ),
              _measure(
                context,
                '运动时长',
                t.count == 0 ? null : compactDuration(t.seconds),
                '',
                icon: const Icon(
                  CupertinoIcons.clock_fill,
                  size: 15,
                  color: SigmaLight.orange,
                ),
              ),
              _measure(
                context,
                '训练次数',
                '${t.count}',
                '次',
                icon: const Icon(
                  CupertinoIcons.bolt_fill,
                  size: 15,
                  color: SigmaLight.indigo,
                ),
              ),
            ],
          ),
          if (t.loadCount < t.count || t.calorieCount < t.count) ...[
            g8,
            Text(
              '已记录  ·  负荷 ${t.loadCount}/${t.count} 次    热量 ${t.calorieCount}/${t.count} 次',
              style: context.face(11, context.grey),
            ),
          ],
          if (calendar != null) ...[
            const SizedBox(height: 10),
            InkWell(
              onTap: calendar,
              child: Padding(
                padding: EdgeInsets.symmetric(
                  vertical: context.isLight ? 12 : 5,
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.calendar_month_outlined,
                      size: 17,
                      color: context.tint,
                    ),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Text(
                        '训练日历与周分析',
                        style: context.face(13, context.tint),
                      ),
                    ),
                    Icon(Icons.chevron_right, size: 17, color: context.tint),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
