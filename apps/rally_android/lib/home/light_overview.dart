part of 'overview.dart';

extension _LightHeader on _OverviewState {
  Widget _lightHeader(BuildContext context, Overview page) {
    final last = monday.add(const Duration(days: 6));
    String monthDay(DateTime d) => '${d.month}月${d.day}日';
    final date = '${monthDay(monday)} – ${monthDay(last)}';
    return Column(
      children: [
        Row(
          children: [
            Expanded(child: context.pageHeading(current ? '本周总览' : '训练总览')),
            _roundControl(
              context,
              connected ? '同步训练' : '连接 Intervals.icu',
              page.sync,
              ctrl.syncStatus == SyncStatus.syncing
                  ? const SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Icon(
                      connected
                          ? CupertinoIcons.arrow_2_circlepath
                          : CupertinoIcons.cloud,
                      size: 23,
                    ),
            ),
            const SizedBox(width: 10),
            _roundControl(
              context,
              '添加记录',
              page.add,
              const Icon(CupertinoIcons.plus, size: 24),
              emphasized: true,
            ),
          ],
        ),
        const SizedBox(height: 3),
        Row(
          children: [
            Expanded(
              child: Semantics(
                button: true,
                label: '回到本周',
                child: InkWell(
                  onTap: () => change(null),
                  borderRadius: BorderRadius.circular(12),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 44),
                    child: Row(
                      children: [
                        Icon(
                          CupertinoIcons.calendar,
                          size: 19,
                          color: context.tint,
                        ),
                        const SizedBox(width: 7),
                        Flexible(
                          child: Text(
                            date,
                            style: context.face(
                              15,
                              current ? context.grey : context.tint,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            for (final next in [false, true])
              IconButton(
                tooltip: next ? '下一周' : '上一周',
                icon: Icon(
                  next
                      ? CupertinoIcons.chevron_right
                      : CupertinoIcons.chevron_left,
                  size: 19,
                ),
                style: IconButton.styleFrom(
                  foregroundColor: context.tint,
                  minimumSize: const Size.square(44),
                ),
                onPressed: next && current
                    ? null
                    : () => change(monday.add(Duration(days: next ? 7 : -7))),
              ),
          ],
        ),
      ],
    );
  }

  Widget _roundControl(
    BuildContext context,
    String label,
    VoidCallback onTap,
    Widget icon, {
    bool emphasized = false,
  }) => Material(
    color: emphasized ? context.tint : context.card,
    shape: const CircleBorder(),
    child: IconButton(
      tooltip: label,
      icon: icon,
      style: IconButton.styleFrom(
        foregroundColor: emphasized ? Colors.white : context.tint,
        minimumSize: const Size.square(44),
      ),
      onPressed: onTap,
    ),
  );
}

extension _LightWeek on _LoadCard {
  Widget _lightChart(
    BuildContext context,
    List<Totals> days,
    int maxLoad,
    DateTime today,
  ) {
    return Column(
      children: [
        Row(
          children: [
            const Icon(
              CupertinoIcons.chart_bar_alt_fill,
              color: SigmaLight.blue,
              size: 21,
            ),
            const SizedBox(width: 7),
            Expanded(
              child: Text(
                '训练负荷',
                style: context.face(17, context.tint, FontWeight.w600),
              ),
            ),
            Expanded(
              child: Align(
                alignment: Alignment.centerRight,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text.rich(
                    TextSpan(
                      text: metric(t.load),
                      style: context
                          .face(34, context.ink, FontWeight.w700)
                          .copyWith(height: 1.14, letterSpacing: -1),
                      children: [
                        TextSpan(
                          text: '  TSS',
                          style: context.face(
                            14,
                            context.grey,
                            FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        if ((week?.plannedLoad ?? 0) > 0)
          Align(
            alignment: Alignment.centerRight,
            child: context.sub('计划 ${week!.plannedLoad} TSS'),
          ),
        const SizedBox(height: 12),
        Stack(
          children: [
            Positioned(
              left: 0,
              right: 0,
              bottom: 28,
              height: 64,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  for (int i = 0; i < 3; i++)
                    Divider(
                      height: 1,
                      color: context.line.withValues(alpha: .7),
                    ),
                ],
              ),
            ),
            Row(
              children: [
                for (int i = 0; i < 7; i++)
                  Expanded(
                    child: _dayBar(context, i, days[i].load, maxLoad, today),
                  ),
              ],
            ),
          ],
        ),
      ],
    );
  }

  Widget _dayBar(
    BuildContext context,
    int i,
    int? value,
    int maxLoad,
    DateTime today,
  ) {
    final day = monday.add(Duration(days: i));
    final future = day.isAfter(today);
    final chosen = i == selected;
    final now = day == today;
    final height = value == null || value == 0
        ? 2.0
        : math.max(5.0, 64.0 * value / maxLoad);
    final color = chosen
        ? SigmaLight.violet
        : now
        ? context.tint
        : SigmaLight.blue;
    final label = '一二三四五六日'[i];
    return Semantics(
      button: true,
      selected: chosen,
      enabled: !future,
      onTap: future ? null : () => select(i),
      label:
          '${shortDate(day)} 周$label  ${value == null ? '没有负荷数据' : '$value TSS'}',
      excludeSemantics: true,
      child: InkWell(
        onTap: future ? null : () => select(i),
        borderRadius: BorderRadius.circular(11),
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(11),
            color: chosen ? SigmaLight.indigo.withValues(alpha: .09) : null,
          ),
          child: Column(
            children: [
              SizedBox(
                height: 20,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    value == null ? '' : '$value',
                    style: context.face(
                      12,
                      chosen ? color : context.grey,
                      FontWeight.w600,
                    ),
                  ),
                ),
              ),
              SizedBox(
                height: 64,
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: AnimatedContainer(
                    duration: MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 230),
                    curve: Curves.easeOutCubic,
                    width: 19,
                    height: height,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(5),
                      color: value == null ? context.line : color,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Container(
                width: 24,
                height: 24,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: chosen ? color : null,
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    style: context.face(
                      12,
                      chosen
                          ? Colors.white
                          : now
                          ? context.tint
                          : context.grey,
                      now || chosen ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
