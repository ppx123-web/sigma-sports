import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'package:video_player/video_player.dart';

import '../core/core.dart';
import '../core/jobs.dart';
import '../core/records.dart';
import '../media/gallery.dart';
import '../sports/module.dart';
import 'storyboard.dart';

part 'attachments.dart';

class WeeklyStudio extends StatefulWidget {
  const WeeklyStudio(
    this.sports,
    this.monday, {
    super.key,
    this.history = false,
  });
  final SportContext sports;
  final DateTime monday;
  final bool history;
  @override
  State<WeeklyStudio> createState() => _Studio();
}

class _Studio extends State<WeeklyStudio> {
  late bool history = widget.history;
  late final DateTime monday = widget.monday;
  late final Totals totals = widget.sports.totals.week(monday);
  String id = 'w${DateTime.now().microsecondsSinceEpoch}';
  Directory get weekly =>
      Directory('${widget.sports.log.directory.parent.path}/weekly');
  Directory get dir => Directory('${weekly.path}/jobs/$id');
  int offset = 0;
  String? busy;
  List<Json> clips = [];
  final title = TextEditingController(text: '我的运动周记');
  final tag = TextEditingController(text: '这一周，动起来');
  final end = TextEditingController(text: '下一周，继续出发');
  bool get locked => busy != null;
  @override
  void dispose() {
    title.dispose();
    tag.dispose();
    end.dispose();
    final temp = dir;
    if (!locked &&
        !File('${temp.path}/plan.json').existsSync() &&
        temp.existsSync()) {
      temp.delete(recursive: true);
    }
    super.dispose();
  }

  Future<void> perform(String stage, Future<void> Function() run) async {
    if (locked) return;
    FocusScope.of(context).unfocus();
    setState(() => busy = stage);
    try {
      await run();
    } catch (e) {
      if (mounted) {
        toast(
          context,
          e is FileSystemException ? '手机存储空间不足或素材无法访问' : explain(e),
        );
      }
    } finally {
      if (mounted) setState(() => busy = null);
    }
  }

  Future<void> pick() => perform('正在读取素材…', () async {
    final data = await device.invokeMethod<String>('weekPick', {
      'id': id,
      'offset': offset,
      'room': 8 - clips.length,
    });
    if (data == null || !mounted) return;
    final list = (jsonDecode(data) as List).cast<Json>();
    clips.addAll(list.map(defaultScene));
    offset += list.length;
  });

  late final attachments = [
    for (final a in totals.activities)
      for (final m in widget.sports.album(a).items)
        (title: a.title, date: a.date, item: m),
  ];

  Future<void> fromLog() async {
    final selected = await push<List<WorkoutMedia>>(
      context,
      _WeekPicker(attachments, 8 - clips.length),
    );
    if (!mounted || selected == null || selected.isEmpty) return;
    await perform('正在读取训练附件…', () async {
      final scenes = await stageAttachments(dir, selected, offset);
      clips.addAll(scenes);
      offset += scenes.length;
    });
  }

  Future<void> plan() async {
    if (!config.keys[config.provider]) {
      await push(context, const Preferences());
      if (mounted) setState(() {});
      return;
    }
    final p = config.provider, model = config.models[p];
    final go = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('让 AI 编排周报？'),
        content: Text(
          '将向 ${providers[p]} 的 $model 发送这一周的运动汇总、素材类型、时长、候选帧亮度与对比度以及你填写的镜头字幕。不会发送照片、视频、定位、身体数据和训练笔记。使用你的 API 额度。生成后可修改。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('生成方案'),
          ),
        ],
      ),
    );
    if (!mounted || go != true) return;
    await perform('AI 正在安排镜头和字幕…', () async {
      final result = applyPlan(
        await requestAnalysis(p, model, direction, brief(totals, clips)),
        clips,
      );
      if (!mounted) return;
      clips = result['scenes'];
      title.text = result['title'];
      tag.text = result['tagline'];
      end.text = result['closing'];
      toast(context, '已编排镜头，请检查顺序和字幕后再导出');
    });
  }

  Future<void> render() => perform('正在加入后台队列…', () async {
    final payload = renderPlan(
      monday,
      totals,
      clips,
      title.text,
      tag.text,
      end.text,
    );
    final file = File('${dir.path}/plan.json');
    await TrainingLog.write(file, payload);
    try {
      await submit({
        'kind': 'weekly',
        'id': id,
        'name': payload['title'],
        'period': payload['period'],
        'duration': totalMillis(clips),
      });
    } catch (_) {
      if (!weeklyTasks.value.any((t) => t['id'] == id) && await file.exists()) {
        await file.delete();
      }
      rethrow;
    }
    if (!mounted) return;
    id = 'w${DateTime.now().microsecondsSinceEpoch}';
    clips = [];
    offset = 0;
    history = true;
    title.text = '我的运动周记';
    tag.text = '这一周，动起来';
    end.text = '下一周，继续出发';
    toast(context, '已加入后台队列，可以继续查看其他训练');
  });

  Future<void> remove(Json c) => perform('移除素材…', () async {
    clips.remove(c);
    for (final suffix in ['', '.jpg']) {
      final f = File('${dir.path}/m${c['n']}$suffix');
      if (await f.exists()) await f.delete();
    }
  });

  Future<void> edit(Json c) async {
    final updated = await showModalBottomSheet<Json>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (context) => _Cut(c, dir),
    );
    if (updated != null && mounted) {
      setState(() => clips[clips.indexOf(c)] = updated);
    }
  }

  Widget scene(int i) {
    final c = clips[i];
    final video = c['video'] == true;
    final start = (c['start'] / 1000).toStringAsFixed(1);
    final seconds = (c['length'] / 1000).toStringAsFixed(1);
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: Material(
        color: context.card,
        borderRadius: BorderRadius.circular(16),
        child: ListTile(
          contentPadding: const EdgeInsets.only(left: 10, right: 2),
          leading: ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Image.file(
              File('${dir.path}/m${c['n']}.jpg'),
              width: 54,
              height: 54,
              fit: BoxFit.cover,
            ),
          ),
          title: Text(
            '${i + 1}  ${c["caption"]}',
            style: context.face(14),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          subtitle: context.sub(
            video ? '视频 · $start s 起 · $seconds s' : '照片 · $seconds s',
          ),
          onTap: locked ? null : () => edit(c),
          trailing: PopupMenuButton<String>(
            enabled: !locked,
            onSelected: (s) {
              if (s == 'delete') {
                remove(c);
                return;
              }
              if (s == 'edit') {
                edit(c);
                return;
              }
              setState(() {
                clips.removeAt(i);
                clips.insert(i + (s == 'up' ? -1 : 1), c);
              });
            },
            itemBuilder: (context) => [
              const PopupMenuItem(value: 'edit', child: Text('编辑镜头')),
              if (i != 0) const PopupMenuItem(value: 'up', child: Text('上移')),
              if (i != clips.length - 1)
                const PopupMenuItem(value: 'down', child: Text('下移')),
              const PopupMenuItem(value: 'delete', child: Text('移除')),
            ],
          ),
        ),
      ),
    );
  }

  Widget editor() => ListView(
    padding: const EdgeInsets.fromLTRB(18, 8, 18, 32),
    children: [
      context.panel([
        Text(
          '${dateRange(monday)}    /    运动周报',
          style: context.face(20, context.ink, FontWeight.bold),
        ),
        g8,
        context.sub(
          '${totals.count} 次 · ${compactDuration(totals.seconds)} · ${metric(totals.load)} TSS · ${metric(totals.kcal)} kcal',
        ),
        if (totals.loadCount < totals.count ||
            totals.calorieCount < totals.count)
          context.sub('仅统计已记录的负荷和消耗。'),
        g16,
        context.sub(
          '9:16 竖屏 · 静音 · 片头与片尾共 5 秒。最多 8 项、合计 1 GiB。先选照片或视频，再点镜头调整字幕、起点和时长。',
        ),
      ]),
      g16,
      context.rowTitle(
        '镜头 ${clips.length}/8',
        Text(
          '成片 ${(totalMillis(clips) / 1000).toStringAsFixed(1)} / 30 s',
          style: context.face(
            13,
            totalMillis(clips) > 30000 ? context.warn : context.grey,
          ),
        ),
      ),
      g8,
      for (int i = 0; i < clips.length; i++) scene(i),
      if (clips.length < 8 && attachments.isNotEmpty) ...[
        FilledButton.tonalIcon(
          onPressed: locked ? null : fromLog,
          icon: const Icon(Icons.collections_outlined),
          label: const Text('从本周训练中选择'),
        ),
        g8,
      ],
      if (clips.length < 8)
        OutlinedButton.icon(
          icon: const Icon(Icons.add_photo_alternate_outlined),
          label: const Text('添加照片或视频'),
          onPressed: locked ? null : pick,
        ),
      if (clips.isNotEmpty) ...[
        g8,
        FilledButton.tonalIcon(
          icon: const Icon(Icons.auto_awesome),
          onPressed: locked ? null : plan,
          label: Text(
            config.keys[config.provider] ? 'AI 自动剪辑与配文' : '配置模型，启用 AI 剪辑',
          ),
        ),
        g16,
        context.panel([
          context.heading('片头与片尾'),
          g16,
          for (final item in [
            (title, '标题', 8),
            (tag, '开场字幕', 12),
            (end, '结束字幕', 12),
          ])
            TextField(
              controller: item.$1,
              enabled: !locked,
              maxLength: item.$3,
              decoration: InputDecoration(labelText: item.$2),
            ),
        ]),
        g16,
        if (totalMillis(clips) > 30000) context.sub('时长超过 30 秒，请缩短或移除部分镜头。'),
        FilledButton.icon(
          onPressed: locked || totalMillis(clips) > 30000 ? null : render,
          icon: const Icon(Icons.movie_creation_outlined),
          label: const Text('后台生成 MP4'),
        ),
        g8,
        context.sub('无需密钥也可按当前顺序直接合成。成片保存在本机，分享前请核对出镜人物与数据。'),
      ],
    ],
  );

  Future<void> action(String op, Json t) async {
    if (op != 'retry') {
      final yes = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(op == 'cancel' ? '取消本次合成？' : '移除这期周报？'),
          content: const Text('会移除本次任务及本机成片，不影响原素材或另存的视频。'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: const Text('返回'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('确认'),
            ),
          ],
        ),
      );
      if (!mounted || yes != true) return;
    }
    await perform('更新任务…', () => taskAction(op, t['key']));
  }

  Widget exports() => ValueListenableBuilder(
    valueListenable: weeklyTasks,
    builder: (context, list, _) => ListView(
      padding: const EdgeInsets.all(18),
      children: [
        if (list.isEmpty) context.sub('还没有成片。选择素材即可制作运动周报。'),
        for (final t in list.reversed) ...[
          context.panel([
            context.heading(t['name']),
            g8,
            context.sub(
              '${t["period"]}  ·  ${(t["duration"] / 1000).toStringAsFixed(1)} 秒',
            ),
            g16,
            if (activeTask(t)) ...[
              LinearProgressIndicator(
                value: t['progress'] == 0 ? null : t['progress'] / 100,
              ),
              g8,
              context.sub('${t["stage"]}  ·  ${t["progress"]}%'),
              TextButton(
                onPressed: () => action('cancel', t),
                child: const Text('取消合成'),
              ),
            ] else ...[
              if (t['state'] == 'done')
                FilledButton.icon(
                  icon: const Icon(Icons.play_circle_outline),
                  label: const Text('预览与分享'),
                  onPressed: () => push(
                    context,
                    _Preview(
                      t['id'],
                      File('${weekly.path}/exports/${t["id"]}.mp4'),
                    ),
                  ),
                )
              else
                context.sub(t['stage']),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  if (t['state'] == 'failed')
                    TextButton(
                      onPressed: () => action('retry', t),
                      child: const Text('重试'),
                    ),
                  TextButton(
                    onPressed: () => action('remove', t),
                    child: Text('移除', style: TextStyle(color: context.grey)),
                  ),
                ],
              ),
            ],
          ]),
          g16,
        ],
      ],
    ),
  );
  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !locked,
    child: Scaffold(
      appBar: AppBar(
        title: const Text('周报视频'),
        actions: [
          IconButton(
            icon: const Icon(Icons.tune),
            tooltip: '模型设置',
            onPressed: locked
                ? null
                : () async {
                    await push(context, const Preferences());
                    if (mounted) setState(() {});
                  },
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 6, 18, 9),
              child: SegmentedButton<bool>(
                showSelectedIcon: false,
                selected: {history},
                onSelectionChanged: locked
                    ? null
                    : (s) => setState(() => history = s.first),
                segments: const [
                  ButtonSegment(value: false, label: Text('制作周报')),
                  ButtonSegment(value: true, label: Text('导出记录')),
                ],
              ),
            ),
            if (locked) ...[
              const LinearProgressIndicator(),
              Center(child: context.sub(busy!)),
            ],
            Expanded(child: history ? exports() : editor()),
          ],
        ),
      ),
    ),
  );
}

class _Cut extends StatefulWidget {
  const _Cut(this.item, this.dir);
  final Json item;
  final Directory dir;
  @override
  State<_Cut> createState() => _CutState();
}

class _CutState extends State<_Cut> {
  late Json c = {...widget.item};
  late final caption = TextEditingController(text: c['caption']);
  VideoPlayerController? player;
  @override
  void initState() {
    super.initState();
    if (c['video']) {
      player = VideoPlayerController.file(
        File('${widget.dir.path}/m${c["n"]}'),
      );
      load();
    }
  }

  Future<void> load() async {
    try {
      await player!.initialize();
      if (!mounted) return;
      await player!.setVolume(0);
      await seek();
      if (mounted) setState(() {});
    } catch (_) {
      if (mounted) toast(context, '暂时无法预览此格式');
    }
  }

  Future<void> seek() async {
    if (player?.value.isInitialized == true) {
      await player!.seekTo(Duration(milliseconds: c['start']));
    }
  }

  @override
  void dispose() {
    player?.dispose();
    caption.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final video = c['video'] == true;
    final available = video ? c['duration'] as int : 5000;
    final maxLength = math.min(5000, available);
    final maxStart = available - (c['length'] as int);
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          20,
          20,
          20,
          MediaQuery.viewInsetsOf(context).bottom + 18,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: 178,
              child: Center(
                child: player?.value.isInitialized == true
                    ? AspectRatio(
                        aspectRatio: player!.value.aspectRatio,
                        child: VideoPlayer(player!),
                      )
                    : Image.file(File('${widget.dir.path}/m${c["n"]}.jpg')),
              ),
            ),
            g16,
            TextField(
              controller: caption,
              maxLength: 12,
              decoration: const InputDecoration(labelText: '镜头字幕 / AI 提示'),
            ),
            if (video && maxStart > 0) ...[
              context.sub('视频起点  ${(c["start"] / 1000).toStringAsFixed(1)} 秒'),
              Slider(
                min: 0,
                max: maxStart.toDouble(),
                value: (c['start'] as int).toDouble(),
                onChanged: (v) => setState(() => c['start'] = v.round()),
                onChangeEnd: (_) => seek(),
              ),
            ],
            context.sub('镜头时长  ${(c["length"] / 1000).toStringAsFixed(1)} 秒'),
            Slider(
              min: math.min(500, maxLength).toDouble(),
              max: maxLength.toDouble(),
              value: (c['length'] as int).toDouble(),
              onChanged: (v) => setState(() {
                c['length'] = v.round();
                c['start'] = math.min(c['start'] as int, available - v.round());
              }),
              onChangeEnd: (_) => seek(),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, {
                ...c,
                'caption': caption.text.trim(),
              }),
              child: const Text('完成'),
            ),
          ],
        ),
      ),
    );
  }
}

class _Preview extends StatefulWidget {
  const _Preview(this.id, this.file);
  final String id;
  final File file;
  @override
  State<_Preview> createState() => _PreviewState();
}

class _PreviewState extends State<_Preview> {
  late final player = VideoPlayerController.file(widget.file);
  String? error;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      await player.initialize();
      if (!mounted) return;
      await player.setLooping(true);
      await player.play();
      if (mounted) setState(() {});
    } catch (_) {
      if (mounted) setState(() => error = '预览失败，请另存后用系统播放器打开。');
    }
  }

  @override
  void dispose() {
    player.dispose();
    super.dispose();
  }

  Future<void> send(bool share) async {
    try {
      if (player.value.isInitialized) await player.pause();
      final result = await device.invokeMethod<bool>(
        share ? 'weekShare' : 'weekSave',
        {'id': widget.id},
      );
      if (mounted && result == true && !share) toast(context, '已保存 MP4');
    } catch (e) {
      if (mounted) toast(context, explain(e));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('运动周报')),
    body: SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
        child: Column(
          children: [
            Expanded(
              child: Center(
                child: error != null
                    ? context.sub(error!)
                    : !player.value.isInitialized
                    ? const CircularProgressIndicator()
                    : AspectRatio(
                        aspectRatio: player.value.aspectRatio,
                        child: GestureDetector(
                          onTap: () => player.value.isPlaying
                              ? player.pause()
                              : player.play(),
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              VideoPlayer(player),
                              ValueListenableBuilder(
                                valueListenable: player,
                                builder: (context, v, _) => v.isPlaying
                                    ? const SizedBox()
                                    : const Icon(Icons.play_circle, size: 58),
                              ),
                            ],
                          ),
                        ),
                      ),
              ),
            ),
            g8,
            context.sub('可用系统分享菜单选择微信，也可先保存，再从朋友圈选择视频。'),
            g8,
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => send(false),
                    child: const Text('另存 MP4'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton.icon(
                    icon: const Icon(Icons.share),
                    onPressed: () => send(true),
                    label: const Text('分享视频'),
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
