part of 'shell.dart';

class _Tools extends StatelessWidget {
  const _Tools(this.sports, this.modules, this.rally);
  final SportContext sports;
  final Map<SportType, SportModule> modules;
  final BadmintonModule rally;

  @override
  Widget build(BuildContext context) {
    final all = sports.totals;
    return ListView(
      padding: context.tabInsets(bottom: 30),
      children: [
        context.pageHeading('运动工具'),
        g16,
        for (final module in modules.values.where((m) => m is! BasicSport)) ...[
          _tool(context, module, all.sport(module.type)),
          g16,
        ],
        context.heading('其他运动'),
        g8,
        context.panel([
          for (final module in modules.values.whereType<BasicSport>())
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: SportGlyph(module.type, color: context.grey),
              title: Text(module.type.labelZh),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => module.view(context, sports),
            ),
        ], padding: 12),
      ],
    );
  }

  Widget _tool(BuildContext context, SportModule m, Totals totals) {
    final badminton = m is BadmintonModule;
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        color: context.isLight ? context.card : null,
        gradient: context.isLight
            ? null
            : LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color.alphaBlend(
                    m.accent(context).withValues(alpha: .13),
                    context.card,
                  ),
                  context.card,
                ],
              ),
      ),
      padding: const EdgeInsets.fromLTRB(17, 18, 17, 15),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (context.isLight)
                CircleAvatar(
                  radius: 21,
                  backgroundColor: m.accent(context).withValues(alpha: .10),
                  child: SportGlyph(m.type, color: m.accent(context), size: 25),
                )
              else
                SportGlyph(m.type, color: m.accent(context), size: 34),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  m.type.labelZh,
                  style: context.isLight
                      ? context.face(21, context.ink, FontWeight.w700)
                      : context.face(23, context.ink, FontWeight.w800),
                ),
              ),
              if (badminton)
                context.badge(
                  '${rally.session.completed} 段视频',
                  color: m.accent(context),
                )
              else
                context.badge('${totals.count} 次训练', color: m.accent(context)),
            ],
          ),
          const SizedBox(height: 10),
          context.sub(m.description),
          g16,
          Row(
            children: [
              Expanded(
                child: FilledButton(
                  style: context.isLight
                      ? null
                      : FilledButton.styleFrom(
                          backgroundColor: m.accent(context),
                        ),
                  onPressed: () => m.view(context, sports),
                  child: Text(m.viewLabel),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton(
                  style: context.isLight
                      ? OutlinedButton.styleFrom(minimumSize: const Size(0, 50))
                      : OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 50),
                          foregroundColor: m.accent(context),
                          side: BorderSide(
                            color: m.accent(context).withValues(alpha: .45),
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(15),
                          ),
                        ),
                  onPressed: () => m.create(context, sports),
                  child: Text(m.createLabel),
                ),
              ),
            ],
          ),
          if (badminton) ...[
            g8,
            Row(
              children: [
                Expanded(
                  child: TextButton(
                    onPressed: () =>
                        const BasicSport(SportType.badminton)
                            .view(context, sports),
                    child: Text(
                      '训练记录 · ${totals.count}',
                      style: context.face(13, context.sky),
                    ),
                  ),
                ),
                Expanded(
                  child: TextButton(
                    onPressed: () => rally.library(context, tasks: true),
                    child: Text(
                      '后台任务 · ${rally.session.inProgress}',
                      style: context.face(13, context.sky),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _Trends extends StatelessWidget {
  const _Trends(this.sports, this.modules, this.details);
  final Map<SportType, SportModule> modules;
  final SportContext sports;
  final VoidCallback details;
  @override
  Widget build(BuildContext context) {
    final now = weekMonday(calendarDay(DateTime.now()));
    final t = sports.totals;
    final weeks = [
      for (int i = 3; i >= 0; i--) now.subtract(Duration(days: i * 7)),
    ];
    final totals = weeks.map(t.week).toList();
    final recent = t.between(weeks.first, now.add(const Duration(days: 7)));
    final maxLoad = totals.fold<int>(1, (v, d) => math.max(v, d.load ?? 0));
    return ListView(
      padding: context.tabInsets(),
      children: [
        context.pageHeading('训练趋势'),
        g16,
        context.panel([
          context.heading('近四周负荷'),
          g8,
          context.sub('本机与已同步训练  ·  TSS'),
          g16,
          for (int i = 0; i < 4; i++) ...[
            Row(
              children: [
                SizedBox(
                  width: 52,
                  child: Text(
                    i == 3 ? '本周' : shortDate(weeks[i]),
                    style: context.face(13, context.grey),
                  ),
                ),
                Expanded(
                  child: LinearProgressIndicator(
                    value: (totals[i].load ?? 0) / maxLoad,
                    minHeight: 12,
                    borderRadius: BorderRadius.circular(5),
                    color: context.isLight
                        ? (i == 3 ? SigmaLight.action : SigmaLight.blue)
                        : i == 3
                        ? context.tint
                        : context.sky,
                    backgroundColor: context.well,
                  ),
                ),
                SizedBox(
                  width: 62,
                  child: Text(
                    metric(totals[i].load),
                    textAlign: TextAlign.end,
                    style: context.face(15),
                  ),
                ),
              ],
            ),
            g16,
          ],
          context.sub(
            '${recent.count} 次训练 · ${compactDuration(recent.seconds)} · ${metric(recent.kcal)} kcal',
          ),
          if (recent.count > recent.loadCount ||
              recent.count > recent.calorieCount)
            context.sub(
              '负荷覆盖 ${recent.loadCount}/${recent.count} 次，热量覆盖 ${recent.calorieCount}/${recent.count} 次。',
            ),
        ]),
        g16,
        if (recent.count > 0)
          context.panel([
            context.heading('按运动统计'),
            g8,
            for (final type in SportType.values)
              if (recent.sport(type) case final s when s.count > 0)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  visualDensity: context.isLight
                      ? const VisualDensity(vertical: -2)
                      : null,
                  leading: SportGlyph(
                    type,
                    color: context.isLight
                        ? modules[type]?.accent(context)
                        : null,
                  ),
                  title: Text(type.labelZh),
                  subtitle: context.sub(
                    '${s.count} 次 · ${compactDuration(s.seconds)}',
                  ),
                  trailing: Text(
                    '${metric(s.load)} TSS',
                    style: context.isLight
                        ? context.face(14, context.ink, FontWeight.w600)
                        : null,
                  ),
                ),
          ])
        else
          context.sub('添加训练后，可在这里查看各项运动的时间与负荷。'),
        g16,
        OutlinedButton.icon(
          icon: const Icon(Icons.insights),
          label: Text(
            sports.sigma.connectedAthleteId == null
                ? '连接 Intervals.icu 查看体能趋势'
                : 'Intervals.icu 体能与能力曲线',
          ),
          onPressed: details,
        ),
      ],
    );
  }
}
