part of 'badminton.dart';

class Review extends StatefulWidget {
  final Json job;
  final int page;
  const Review(this.job, this.page, {super.key});
  @override
  State<Review> createState() => _Review();
}

class _Review extends State<Review> {
  late Json job = {...widget.job};
  late int tab = widget.page;
  Json? data;
  Json advice = {};
  int current = 0;
  String scope = 'all';
  void refresh(VoidCallback change) {
    if (mounted) setState(change);
  }

  String? error, busy;
  VideoPlayerController? video;
  String get id => job['id'];
  bool get editable => data?['mode'] == 'phone';
  Json get r => data!;
  List<Json> get shots => (r['events'] as List).cast<Json>();
  Json? get choice => shots.isEmpty ? null : shots[current];
  File get notes => localFile(id, 'coach-${r['revision'] ?? 0}.json');
  final scroll = ScrollController();
  @override
  void initState() {
    super.initState();
    tasks.addListener(syncTask);
    load();
  }

  @override
  void dispose() {
    tasks.removeListener(syncTask);
    scroll.dispose();
    video?.dispose();
    super.dispose();
  }

  Future<void> load() async {
    setState(() {
      error = null;
      data = null;
    });
    try {
      final report = await readData(localFile(id, 'report.json'));
      if (!mounted) return;
      data = report;
      if (await notes.exists()) advice = await readData(notes);
      if (!mounted) return;
      setState(() {});
      await player();
    } catch (e) {
      if (mounted) setState(() => error = explain(e));
    }
  }

  Future<void> player() async {
    final c = VideoPlayerController.file(localFile(id, 'video.mp4'));
    try {
      await c.initialize().timeout(const Duration(seconds: 25));
      if (!mounted) {
        await c.dispose();
        return;
      }
      if (choice != null) await c.seekTo(atFrame(choice!['frame']));
      if (!mounted) {
        await c.dispose();
        return;
      }
      final previous = video;
      setState(() => video = c);
      await previous?.dispose();
    } catch (_) {
      await c.dispose();
      if (mounted) toast(context, '无法读取本机视频，仍可查看动作数据。');
    }
  }

  Duration atFrame(int f) =>
      Duration(microseconds: (1000000 * f / r['meta']['fps']).round());
  String previousTasks = '';
  Future<void> syncTask() async {
    if (data == null || !mounted) return;
    final relevant = tasks.value.where((t) => t['id'] == id);
    final signature = relevant
        .map((t) => '${t['key']}/${t['state']}')
        .join(',');
    if (previousTasks == signature) return;
    previousTasks = signature;
    setState(() {});
    if (!relevant.any((t) => t['state'] == 'done')) return;
    try {
      if (await notes.exists()) {
        final fresh = await readData(notes);
        if (mounted) setState(() => advice = fresh);
      }
    } catch (_) {}
  }

  Future<void> confirmDelete() async {
    if (await confirm(
              context,
              '移除本机复盘？',
              '将删除本机的视频副本、分析数据、内部报告和 AI 建议。相册原件和已导出的 PDF 会保留。',
            ) !=
            true ||
        !mounted) {
      return;
    }
    if (occupied(id)) {
      toast(context, '请等这份复盘的任务完成或先取消任务');
      return;
    }
    setState(() => busy = '正在移除副本…');
    try {
      await video?.pause();
      await taskAction('forget', id);
      await folder(id).delete(recursive: true);
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (mounted) {
        setState(() => busy = null);
        toast(context, '移除失败，请重试');
      }
    }
  }

  Future<void> seek(int f) async {
    await video?.pause();
    if (mounted) await video?.seekTo(atFrame(f));
  }

  void select(int i) {
    setState(() {
      tab = 0;
      current = i;
    });
    seek(shots[i]['frame']);
    if (scroll.hasClients) scroll.jumpTo(0);
  }

  void change(int i) {
    if (tab == i) return;
    video?.pause();
    setState(() => tab = i);
    if (scroll.hasClients) scroll.jumpTo(0);
  }

  Future<void> commit(List<Json> changed) async {
    if (occupied(id)) {
      toast(context, '这场比赛正在生成报告，请完成后再修改拍次');
      return;
    }
    final updated = {
      ...r,
      'revision': (r['revision'] ?? 0) + 1,
      'events': changed,
    };
    profiles(updated);
    try {
      await saveData(localFile(id, 'report.json'), updated);
      job['hits'] = changed.length;
      await saveData(localFile(id, 'job.json'), job);
      if (mounted) {
        setState(() {
          data = updated;
          advice = {};
          current = 0;
        });
      }
    } catch (_) {
      if (mounted) toast(context, '无法保存，请检查手机空间');
    }
  }

  Future<void> mark(int f, {int? replace}) async {
    final players = bodies(r, f);
    if (players.isEmpty) {
      toast(context, '这帧没有可用骨架，请前后移动一帧再试');
      return;
    }
    int who = players.first['id'];
    if (replace != null &&
        players.any((p) => p['id'] == shots[replace]['player'])) {
      who = shots[replace]['player'];
    }
    String type = '击球待确认';
    final save = await showModalBottomSheet<bool>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) => SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 30),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              context.heading(
                '${replace == null ? "新增" : "校正"}击球 · ${stamp(f / r['meta']['fps'], exact: true)}',
              ),
              g8,
              context.sub('按画面上的骨架编号选择球员。更改拍序后需重新生成 AI 建议。'),
              g8,
              Wrap(
                spacing: 8,
                children: [
                  for (final p in players)
                    ChoiceChip(
                      label: Text('球员 ${p['id']}'),
                      selected: p['id'] == who,
                      onSelected: (_) => update(() => who = p['id']),
                    ),
                ],
              ),
              g8,
              Wrap(
                spacing: 6,
                children: [
                  for (final name in [
                    '击球待确认',
                    '发球',
                    '高远球',
                    '吊球',
                    '杀球',
                    '挑球',
                    '平抽',
                    '挡网',
                    '搓球',
                  ])
                    ChoiceChip(
                      label: Text(name),
                      selected: type == name,
                      onSelected: (_) => update(() => type = name),
                    ),
                ],
              ),
              g16,
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('保存这一拍'),
              ),
            ],
          ),
        ),
      ),
    );
    if (!mounted || save != true) return;
    final changed = [...shots];
    if (replace != null) changed.removeAt(replace);
    changed.removeWhere((e) => e['frame'] == f);
    final event = localHit(r, f, who, label: type);
    changed.add(event);
    changed.sort((a, b) => a['frame'].compareTo(b['frame']));
    await commit(changed);
    if (mounted && shots.contains(event)) select(shots.indexOf(event));
  }

  Widget single() {
    final e = choice;
    final c = e?['coaching'] as Json? ?? {};
    final ai = advice['${current + 1}'] as Json?;
    final hot = e == null ? -1 : highlight(r, e, ai);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (video != null)
          Playback(video!, r, e, hot, editable ? (f) => mark(f) : null)
        else
          OutlinedButton.icon(
            onPressed: player,
            icon: const Icon(Icons.play_circle_outline),
            label: const Text('加载比赛视频'),
          ),
        if (shots.isEmpty)
          context.panel([
            context.heading('还没找到明确的击球'),
            g8,
            context.sub(
              editable ? '慢放到击球时刻，打开骨架，点击「记一拍」选择击球人。' : '仍可在球员页查看动作。',
            ),
          ])
        else ...[
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (int i = 0; i < shots.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      showCheckmark: false,
                      label: Text('第 ${i + 1} 拍'),
                      selected: i == current,
                      onSelected: (_) => select(i),
                    ),
                  ),
              ],
            ),
          ),
          g16,
          if (e != null) ...[
            context.panel([
              Wrap(
                spacing: 7,
                runSpacing: 6,
                children: [
                  context.badge(e['athlete'] ?? '球员待确认'),
                  context.badge(
                    stamp(e['time'], exact: true),
                    color: context.sky,
                  ),
                  if (e['confidence'] != null)
                    context.badge('${e['confidence']}', color: context.warn),
                ],
              ),
              g16,
              context.heading(e['label'] ?? '未分类'),
              g8,
              context.sub(
                [
                  e['height'],
                  e['direction'],
                  e['hand'],
                ].whereType<String>().join('  ·  '),
              ),
              if ((c['caution'] ?? '').isNotEmpty) ...[
                g8,
                Text(c['caution'], style: context.face(13, context.warn)),
              ],
              g8,
              Wrap(
                spacing: 5,
                children: [
                  for (final p in c['phases'] ?? [])
                    ActionChip(
                      label: Text('▶ ${p['title']}'),
                      onPressed: () => seek(p['frame']),
                    ),
                ],
              ),
              if (visibleEvidence(e)) ...[
                g8,
                context.sub(metrics(poseAt(r, e['frame'], e['player']))),
                context.sub('角度为触拍帧的二维估计'),
              ],
              if (editable)
                Wrap(
                  children: [
                    TextButton(
                      onPressed: () => mark(e['frame'], replace: current),
                      child: const Text('校正击球人和技术'),
                    ),
                    TextButton(
                      onPressed: () async {
                        if (await confirm(
                                  context,
                                  '删除第 ${current + 1} 拍？',
                                  '拍号将重新排列，需要重新生成 AI 建议。',
                                ) ==
                                true &&
                            mounted) {
                          await commit([...shots]..removeAt(current));
                          if (mounted && shots.isNotEmpty) select(0);
                        }
                      },
                      child: const Text('移除此拍'),
                    ),
                  ],
                ),
            ]),
            g16,
            context.panel([
              context.badge(c['basis'] ?? '本机动作提示'),
              g16,
              context.heading(c['focus'] ?? '检查击球过程'),
              ...fields(context, {
                '画面依据': c['observation'] ?? e['evidence'],
                '技术分析': c['analysis'],
                '纠正动作': (c['steps'] as List? ?? [])
                    .asMap()
                    .entries
                    .map((s) => '${s.key + 1}. ${s.value}')
                    .join('\n'),
                '专项练习': c['drill'],
                '下次检查': c['check'],
                '战术选择': c['tactic'],
                '下一拍': c['next_shot']?['description'],
              }),
            ]),
            if (ai != null) ...[
              g16,
              context.panel([
                context.badge(ai['model'], color: context.sky),
                ...fields(context, {
                  'AI 观察': ai['issue'],
                  '纠正动作': ai['fix'],
                  '练习': ai['practice'],
                  '复查': ai['check'],
                }),
              ]),
            ],
            g16,
            FilledButton.tonalIcon(
              onPressed: () => change(2),
              icon: const Icon(Icons.picture_as_pdf_outlined),
              label: const Text('生成骨架图文报告'),
            ),
          ],
        ],
      ],
    );
  }

  Widget athletes() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      context.heading('球员动作档案'),
      g8,
      context.sub(
        editable ? '编号由画面位置跟踪。交叉或出画可能换号，请在逐拍页校正。' : '按已复核的球员归属汇总，点击拍号查看技术细节。',
      ),
      if ((r['athletes'] ?? []).isEmpty) ...[g16, context.sub('未识别到持续可见的球员。')],
      for (final a in r['athletes'] ?? []) ...[
        g16,
        context.panel([
          context.rowTitle(a['name'], context.badge('${a["shots"].length} 拍')),
          g8,
          context.sub(a['motion_summary'] ?? ''),
          ...fields(context, {
            '优先改进': a['priority'],
            '动作分析': a['summary'],
            '建议练习': a['practice'],
            '复查': a['check'],
          }),
          g8,
          Wrap(
            spacing: 8,
            children: [
              for (final n in a['shots'])
                ActionChip(
                  label: Text('第 $n 拍  ›'),
                  onPressed: () => select(n - 1),
                ),
            ],
          ),
          for (final n in a['shots'])
            if (advice['$n'] != null) ...[
              g8,
              Text(
                '第 $n 拍 · ${advice['$n']['fix']}',
                style: context.face(14, context.sky),
              ),
            ],
        ]),
      ],
    ],
  );
  @override
  Widget build(BuildContext context) => PopScope(
    canPop: busy == null,
    child: Scaffold(
      appBar: AppBar(
        title: Text(
          titleOf(job),
          style: context.face(16),
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          if (occupied(id))
            IconButton(
              tooltip: '查看任务',
              icon: Icon(Icons.pending_actions, color: context.tint),
              onPressed: () => Navigator.pop(context, 'queue'),
            ),
          IconButton(
            tooltip: '移除本机复盘',
            onPressed: busy != null ? null : confirmDelete,
            icon: const Icon(Icons.delete_outline),
          ),
        ],
      ),
      body: SafeArea(
        child: error != null
            ? Center(child: context.message('无法打开复盘', error!, load))
            : data == null
            ? const Center(child: CircularProgressIndicator())
            : busy != null
            ? Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const CircularProgressIndicator(),
                    g16,
                    context.sub(busy!),
                  ],
                ),
              )
            : ListView(
                controller: scroll,
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 32),
                children: [
                  if (tab == 0)
                    single()
                  else if (tab == 1)
                    athletes()
                  else
                    _reportPanel(context, this),
                ],
              ),
      ),
      bottomNavigationBar: context.isLight
          ? LightTabs(
              selected: tab,
              onSelect: busy != null ? null : change,
              tabs: const [
                ('逐拍', CupertinoIcons.play_rectangle_fill),
                ('球员', CupertinoIcons.person_2_fill),
                ('图文报告', CupertinoIcons.doc_text_fill),
              ],
            )
          : NavigationBar(
              selectedIndex: tab,
              onDestinationSelected: busy != null ? null : change,
              destinations: const [
                NavigationDestination(
                  icon: Icon(Icons.slow_motion_video),
                  label: '逐拍',
                ),
                NavigationDestination(
                  icon: Icon(Icons.people_outline),
                  label: '球员',
                ),
                NavigationDestination(
                  icon: Icon(Icons.auto_awesome_outlined),
                  label: '图文报告',
                ),
              ],
            ),
    ),
  );
}

List<Widget> fields(BuildContext context, Map<String, dynamic> values) => [
  for (final entry in values.entries)
    if (entry.value is String && entry.value.isNotEmpty) ...[
      g16,
      Text(entry.key, style: context.face(13, context.sky, FontWeight.bold)),
      g8,
      Text(entry.value, style: context.face(15).copyWith(height: 1.55)),
    ],
];
Future<bool?> confirm(BuildContext context, String title, String detail) =>
    showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: Text(detail),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('确定'),
          ),
        ],
      ),
    );
