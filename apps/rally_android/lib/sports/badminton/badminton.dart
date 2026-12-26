import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:material_ui/material_ui.dart';

import '../../core/light_tabs.dart';

import 'package:video_player/video_player.dart';

import '../../core/core.dart';
import '../../core/jobs.dart';

part 'session.dart';
part 'review.dart';
part 'playback.dart';
part 'advice.dart';
part 'local.dart';
part 'queue.dart';
part 'dashboard.dart';
part 'mobile_report.dart';

class Library extends StatefulWidget {
  const Library({
    super.key,
    this.section = 0,
    this.documents = false,
    this.create = false,
    this.job,
  });
  final int section;
  final bool documents, create;
  final Json? job;
  @override
  State<Library> createState() => _Library();
}

class _Library extends State<Library> {
  List<Json> jobs = [], legacy = [];
  late int section = widget.section;
  int ticket = 0;
  bool loading = true, picking = false;
  late bool documents = widget.documents;
  String lastFinished = '';
  void changeSection(int i) => setState(() => section = i);
  void filter(bool showDocs) => setState(() => documents = showDocs);

  @override
  void initState() {
    super.initState();
    tasks.addListener(changed);
    unawaited(reload());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (widget.create) importClip();
      if (widget.job != null) open(widget.job!);
    });
  }

  @override
  void dispose() {
    tasks.removeListener(changed);
    super.dispose();
  }

  void changed() {
    final summary = tasks.value
        .where((t) => !activeTask(t))
        .map((t) => '${t["key"]}:${t["state"]}')
        .join(',');
    if (lastFinished != summary) {
      lastFinished = summary;
      unawaited(reload());
    }
    if (mounted) setState(() {});
  }

  Future<void> reload() async {
    final seq = ++ticket;
    final saved = await phoneLibrary();
    if (!mounted || seq != ticket) return;
    final old = <Json>[];
    for (final j in saved) {
      final path = localFile(j['id'], 'review.pdf');
      if (await path.exists()) {
        final n = await device.invokeMethod<int>('legacyPages', path.path) ?? 0;
        if (n > 0) {
          old.add({
            ...j,
            'legacy': true,
            'ids': List.generate(n, (i) => i + 1),
            'updated': (await path.lastModified()).millisecondsSinceEpoch,
          });
        }
      }
    }
    if (!mounted || seq != ticket) return;
    setState(() {
      jobs = saved;
      legacy = old;
      loading = false;
    });
  }

  Future<void> open(Json job, [int page = 0]) async {
    final result = await push<String>(context, Review(job, page));
    if (!mounted) return;
    if (result == 'queue') setState(() => section = 1);
    await reload();
  }

  Future<void> importClip() async {
    final mode = await showModalBottomSheet<int>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 0, 22, 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              context.heading('导入比赛视频'),
              g8,
              context.sub(
                '本机分析 · 选取 90 秒以内的固定机位视频，最大 1 GiB。视频和骨架保存在本机，加入队列后可切换页面或锁屏。',
              ),
              g16,
              for (final count in [2, 4])
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    count == 2 ? Icons.person_outline : Icons.group_outlined,
                    color: context.tint,
                  ),
                  title: Text(count == 2 ? '单打' : '双打'),
                  subtitle: Text('$count 名球员'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.pop(c, count),
                ),
            ],
          ),
        ),
      ),
    );
    if (!mounted || mode == null) return;

    setState(() {
      picking = true;
      section = 1;
    });
    File? file;
    try {
      final clip = await device.invokeMapMethod<String, String>('pick');
      if (clip == null) return;
      file = File(clip['path']!);
      await submitClip(file, clip['name']!, mode);
      if (mounted) toast(context, '已加入后台队列，可以继续查看报告');
    } catch (e) {
      if (mounted) toast(context, explain(e));
    } finally {
      if (mounted) setState(() => picking = false);
      if (file != null && await file.exists()) await file.delete();
    }
  }

  Widget cover(Json j) => Image.file(
    localFile(j['id'], 'cover.jpg'),
    fit: BoxFit.cover,
    errorBuilder: (_, e, s) => ColoredBox(
      color: context.well,
      child: Center(
        child: Icon(Icons.sports_tennis, size: 40, color: context.tint),
      ),
    ),
  );
  Widget featured(Json j) {
    final date = DateTime.tryParse(j['created'] ?? '')?.toLocal();
    return Material(
      color: context.card,
      borderRadius: BorderRadius.circular(22),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => open(j),
        child: Column(
          children: [
            AspectRatio(
              aspectRatio: 16 / 9,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  cover(j),
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.black26,
                          Colors.transparent,
                          Colors.black54,
                        ],
                      ),
                    ),
                  ),
                  Positioned(
                    top: 14,
                    left: 14,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: context.tint,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '本机 · ${j["reference"] == true ? "已复核" : "已分析"}',
                        style: context.face(
                          12,
                          context.onAccent,
                          FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                  Center(
                    child: CircleAvatar(
                      radius: 27,
                      backgroundColor: Colors.black.withValues(alpha: .62),
                      child: const Icon(
                        Icons.play_arrow_rounded,
                        size: 38,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  Positioned(
                    bottom: 12,
                    right: 14,
                    child: Text(
                      stamp(j['duration'] ?? 0),
                      style: context.face(14, Colors.white),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    titleOf(j),
                    style: context.face(19, context.ink, FontWeight.bold),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  g8,
                  context.sub(
                    '${date?.toString().split(" ").first ?? ""}    ·    ${j["options"]["players"] == 4 ? "双打" : "单打"}    ·    ${j["hits"]} 拍',
                  ),
                  g16,
                  FilledButton.icon(
                    onPressed: () => open(j),
                    icon: const Icon(Icons.play_circle_outline),
                    label: const Text('查看逐拍复盘'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final count = pending.length;
    return Scaffold(
      appBar: AppBar(
        title: const Text('羽毛球'),
        actions: [
          IconButton(
            onPressed: () => push(context, const Preferences()),
            icon: const Icon(Icons.tune),
            tooltip: '模型设置',
          ),
        ],
      ),
      body: section == 1
          ? _tasksPage(context, this)
          : _reportsPage(context, this),
      bottomNavigationBar: context.isLight
          ? LightTabs(
              selected: section,
              pending: count,
              onSelect: (i) {
                FocusScope.of(context).unfocus();
                changeSection(i);
              },
              tabs: const [
                ('报告', CupertinoIcons.doc_text_fill),
                ('任务', CupertinoIcons.list_bullet),
              ],
            )
          : NavigationBar(
              height: 72,
              selectedIndex: section,
              onDestinationSelected: (i) {
                FocusScope.of(context).unfocus();
                setState(() => section = i);
              },
              destinations: [
                const NavigationDestination(
                  icon: Icon(Icons.library_books_outlined),
                  selectedIcon: Icon(Icons.library_books),
                  label: '报告',
                ),
                NavigationDestination(
                  icon: Badge(
                    isLabelVisible: count > 0,
                    label: Text('$count'),
                    backgroundColor: context.tint,
                    textColor: context.onAccent,
                    child: const Icon(Icons.format_list_bulleted_rounded),
                  ),
                  label: '任务',
                ),
              ],
            ),
    );
  }
}
