part of 'badminton.dart';

Widget _page(
  BuildContext context,
  String key,
  String title,
  Widget action,
  Future<void> Function() reload,
  List<Widget> children,
) => SafeArea(
  bottom: false,
  child: RefreshIndicator(
    onRefresh: reload,
    child: ListView(
      key: PageStorageKey(key),
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(18, 6, 18, 28),
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: context.face(24, context.ink, FontWeight.w800),
              ),
            ),
            action,
          ],
        ),
        g16,
        ...children,
      ],
    ),
  ),
);

Widget _reportsPage(BuildContext context, _Library s) {
  final files = [
    ...s.legacy,
    ...tasks.value.where((t) => isDocument(t) && t['state'] == 'done'),
  ]..sort((a, b) => b['updated'].compareTo(a['updated']));
  final done = s.jobs.where((j) => j['status'] == 'done').toList();
  final active = pending.firstOrNull;
  return _page(
    context,
    'library',
    '复盘报告',
    TextButton.icon(
      onPressed: s.picking ? null : s.importClip,
      icon: const Icon(Icons.add_rounded),
      label: const Text('新建任务'),
    ),
    s.reload,
    [
      if (active != null) ...[
        Material(
          color: context.well,
          borderRadius: BorderRadius.circular(16),
          child: ListTile(
            leading: SizedBox.square(
              dimension: 25,
              child: CircularProgressIndicator(
                strokeWidth: 3,
                value: active['progress'] == 0
                    ? null
                    : active['progress'] / 100,
              ),
            ),
            title: Text(
              '${active['stage']}  ·  ${active['progress']}%',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.face(14),
            ),
            subtitle: context.sub('${pending.length} 个后台任务'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => s.changeSection(1),
          ),
        ),
        g16,
      ],
      SegmentedButton<bool>(
        style: const ButtonStyle(visualDensity: VisualDensity.comfortable),
        showSelectedIcon: false,
        segments: [
          ButtonSegment(value: false, label: Text('逐拍复盘  ${done.length}')),
          ButtonSegment(value: true, label: Text('图文点评  ${files.length}')),
        ],
        selected: {s.documents},
        onSelectionChanged: (v) => s.filter(v.first),
      ),
      g16,
      if (s.documents) ...[
        if (files.isEmpty)
          context.panel([
            Icon(Icons.picture_as_pdf_outlined, color: context.tint, size: 36),
            g16,
            context.heading('还没有图文点评'),
            g8,
            context.sub('打开逐拍复盘，选择「图文报告」生成点评。每个版本都可在手机上阅读或导出为 PDF。'),
            g16,
            OutlinedButton(
              onPressed: () => s.filter(false),
              child: const Text('查看逐拍复盘'),
            ),
          ]),
        for (final t in files)
          documentTile(
            context,
            t,
            remove: t['legacy'] == true
                ? null
                : () => _action(context, t, 'remove'),
          ),
      ] else ...[
        if (s.loading) const LinearProgressIndicator(),
        if (done.isEmpty && !s.loading)
          context.panel([
            Icon(
              Icons.video_collection_outlined,
              color: context.tint,
              size: 38,
            ),
            g16,
            context.heading('分析完成的比赛会显示在这里'),
            g8,
            context.sub('选择单打或双打视频，在手机上分析球路和动作。'),
            g16,
            FilledButton.icon(
              onPressed: s.picking ? null : s.importClip,
              icon: const Icon(Icons.add),
              label: const Text('选择视频'),
            ),
          ]),
        if (done.isNotEmpty) ...[
          s.featured(done.first),
          g8,
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => s.open(done.first, 1),
                  icon: const Icon(Icons.groups_outlined),
                  label: const Text('球员档案'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => s.open(done.first, 2),
                  icon: const Icon(Icons.picture_as_pdf_outlined),
                  label: const Text('图文报告'),
                ),
              ),
            ],
          ),
          if (done.length > 1) ...[g16, context.heading('其他复盘'), g8],
          for (final j in done.skip(1))
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Material(
                color: context.card,
                borderRadius: BorderRadius.circular(16),
                child: ListTile(
                  contentPadding: const EdgeInsets.fromLTRB(10, 5, 10, 5),
                  leading: ClipRRect(
                    borderRadius: BorderRadius.circular(9),
                    child: SizedBox(width: 80, height: 56, child: s.cover(j)),
                  ),
                  title: Text(
                    titleOf(j),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: context.sub(
                    '${stamp(j["duration"])}  ·  ${j["hits"]} 拍',
                  ),
                  onTap: () => s.open(j),
                  trailing: const Icon(Icons.chevron_right),
                ),
              ),
            ),
        ],
      ],
    ],
  );
}

Future<void> _action(BuildContext context, Json t, String action) async {
  final paid = t['kind'] == 'coach';
  final (title, body) = switch (action) {
    'remove' => (
      '移除这份${isDocument(t) && t['state'] == 'done' ? "图文报告" : "任务记录"}？',
      '不会删除原始视频、已完成的逐拍复盘或导出到其他目录的 PDF。',
    ),
    'cancel' => ('取消此任务？', paid ? '已经发送的请求可能仍会计费。' : '仅停止本次任务，其他排队任务将继续。'),
    _ => (
      '重新执行此任务？',
      paid ? '会重新请求 ${t["model"]}，可能再次使用模型额度。' : '任务将从头开始，排到队列末尾。',
    ),
  };
  if (await confirm(context, title, body) != true || !context.mounted) return;
  try {
    await taskAction(action, t['key']);
  } catch (e) {
    if (context.mounted) toast(context, explain(e));
  }
}

Widget _taskCard(BuildContext context, _Library s, Json t, int number) {
  final state = t['state'];
  final running = state == 'running',
      failed = state == 'failed',
      queued = state == 'queued',
      complete = state == 'done';
  final color = failed
      ? context.warn
      : running || complete
      ? context.tint
      : context.grey;
  final job = s.jobs
      .where((j) => j['id'] == t['id'] && j['status'] == 'done')
      .firstOrNull;
  final canView = complete && (isDocument(t) || job != null);
  final label = running
      ? '执行中'
      : queued
      ? '排队 ${math.max(number, 1)}'
      : failed
      ? '失败'
      : complete
      ? '已完成'
      : '已取消';
  return Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: context.panel([
      Row(
        children: [
          context.badge(label, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Text(taskTitle(t), style: context.face(14, context.sky)),
          ),
          if (running)
            Text(
              '${t['progress']}%',
              style: context.face(15, context.tint, FontWeight.bold),
            ),
        ],
      ),
      g8,
      Text(
        titleOf(t),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: context.face(16, context.ink, FontWeight.bold),
      ),
      g8,
      if (running) ...[
        LinearProgressIndicator(
          value: t['progress'] == 0 ? null : t['progress'] / 100,
          borderRadius: BorderRadius.circular(8),
          minHeight: 6,
        ),
        g8,
      ],
      Text(
        t['stage'],
        style: context.face(13, failed ? context.warn : context.grey),
      ),
      Row(
        children: [
          Expanded(child: context.sub(localTime(t['created']))),
          if (activeTask(t))
            TextButton(
              onPressed: t['stage'] == '正在取消'
                  ? null
                  : () => _action(context, t, 'cancel'),
              child: const Text('取消'),
            )
          else ...[
            if (canView)
              TextButton(
                onPressed: () =>
                    isDocument(t) ? viewDocument(context, t) : s.open(job!),
                child: const Text('查看报告'),
              ),
            if (failed)
              TextButton(
                onPressed: () => _action(context, t, 'retry'),
                child: const Text('重试'),
              ),
            if (!isDocument(t) || !complete)
              IconButton(
                tooltip: '移除记录',
                onPressed: () => _action(context, t, 'remove'),
                icon: Icon(Icons.close, size: 19, color: context.grey),
              ),
          ],
        ],
      ),
    ]),
  );
}

Widget _tasksPage(BuildContext context, _Library s) {
  final active = pending;
  final history = tasks.value.reversed.where((t) => !activeTask(t)).toList();
  return _page(
    context,
    'queue',
    '复盘任务',
    context.badge(
      '${active.length} 项待完成',
      color: active.isEmpty ? context.grey : context.tint,
    ),
    s.reload,
    [
      FilledButton.icon(
        onPressed: s.picking ? null : s.importClip,
        icon: const Icon(Icons.video_call_outlined),
        label: Text(s.picking ? '正在读取视频…' : '添加视频到队列'),
      ),
      g8,
      context.sub('按加入顺序逐个处理，切换页面或离开应用后仍可继续。完成的复盘和图文点评会自动放入「报告」。'),
      g24,
      if (s.picking) ...[const LinearProgressIndicator(), g16],
      if (active.isEmpty && !s.picking)
        context.panel([
          Icon(Icons.task_alt_rounded, size: 32, color: context.tint),
          g8,
          Center(child: context.sub('当前没有排队任务')),
        ]),
      for (int i = 0; i < active.length; i++)
        _taskCard(
          context,
          s,
          active[i],
          i + (active.first['state'] == 'running' ? 0 : 1),
        ),
      if (history.isNotEmpty) ...[
        g16,
        context.heading('任务记录'),
        g16,
        for (final t in history) _taskCard(context, s, t, 0),
      ],
    ],
  );
}
