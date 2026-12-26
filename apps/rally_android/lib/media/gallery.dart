import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:sports_sigma_app/training.dart';
import 'package:video_player/video_player.dart';

import '../core/core.dart';
import '../core/records.dart';
part 'viewer.dart';

/// The shell provides the available completed reviews, without coupling
/// the training log to a sport's private storage or analysis queue.
class ReviewSource {
  const ReviewSource(this.available, this.open);
  final List<Json> Function() available;
  final Future<void> Function(BuildContext, Json) open;
}

class WorkoutMediaStrip extends StatelessWidget {
  const WorkoutMediaStrip({
    super.key,
    required this.activity,
    required this.album,
    this.reviews,
  });
  final ActivitySummary activity;
  final WorkoutAlbum album;
  final ReviewSource? reviews;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: album,
    builder: (context, _) {
      final items = album.items;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Divider(height: 1, indent: 14, endIndent: 14),
          InkWell(
            onTap: () => push(context, _AlbumPage(this)),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 15),
              child: SizedBox(
                height: 44,
                child: Row(
                  children: [
                    Icon(
                      Icons.add_photo_alternate_outlined,
                      size: 19,
                      color: context.grey,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        album.unreadable
                            ? '附件暂不可用'
                            : items.isEmpty
                            ? '添加照片或视频'
                            : '照片与视频 · ${items.length}',
                        style: context.face(13, context.grey),
                      ),
                    ),
                    if (album.busy)
                      const SizedBox.square(
                        dimension: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    else
                      Icon(
                        items.isEmpty ? Icons.add_rounded : Icons.chevron_right,
                        color: context.grey,
                        size: 19,
                      ),
                  ],
                ),
              ),
            ),
          ),
          if (items.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(13, 0, 13, 13),
              child: SizedBox(
                height: 92,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: items.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 6),
                  itemBuilder: (context, i) => SizedBox(
                    width: items.length == 1 ? 165 : 105,
                    child: MediaThumbnail(
                      items[i],
                      onTap: () => view(context, items[i]),
                    ),
                  ),
                ),
              ),
            ),
        ],
      );
    },
  );

  Future<void> view(BuildContext context, WorkoutMedia item) =>
      push<void>(context, _MediaViewer(item, reviews));
}

class MediaThumbnail extends StatelessWidget {
  const MediaThumbnail(this.item, {super.key, required this.onTap});
  final WorkoutMedia item;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: '查看${item.kind}',
    child: ClipRRect(
      borderRadius: BorderRadius.circular(11),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Image.file(
            item.thumbnail,
            fit: BoxFit.cover,
            cacheWidth: 320,
            errorBuilder: (_, _, _) => ColoredBox(
              color: context.well,
              child: Icon(Icons.broken_image_outlined, color: context.grey),
            ),
          ),
          if (item.video)
            Positioned(
              bottom: 6,
              left: 6,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: .72),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(5, 2, 8, 2),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.play_arrow_rounded,
                        size: 16,
                        color: Colors.white,
                      ),
                      Text(
                        item.reviewId == null
                            ? stamp(item.scene['duration'] / 1000)
                            : '复盘',
                        style: context.face(11, Colors.white),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          Material(
            type: MaterialType.transparency,
            child: InkWell(onTap: onTap),
          ),
        ],
      ),
    ),
  );
}

class _AlbumPage extends StatelessWidget {
  const _AlbumPage(this.strip);
  final WorkoutMediaStrip strip;
  WorkoutAlbum get album => strip.album;

  Future<void> addMedia(
    BuildContext context,
    Future<void> Function() action,
  ) async {
    try {
      await action();
    } catch (e) {
      if (context.mounted) {
        toast(context, e is FileSystemException ? '导入失败，请检查存储空间' : explain(e));
      }
    }
  }

  Future<void> chooseReview(BuildContext context) async {
    final choices = strip.reviews!
        .available()
        .where((j) => !album.containsReview(j['id']))
        .toList();
    if (choices.isEmpty) {
      toast(context, '暂无可关联的视频，请先在「运动 → 羽毛球」完成复盘');
      return;
    }
    final job = await showModalBottomSheet<Json>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      builder: (c) => SafeArea(
        child: ListView.builder(
          shrinkWrap: true,
          itemCount: choices.length,
          itemBuilder: (context, i) {
            final row = choices[i];
            final date = DateTime.tryParse(row['created'] ?? '')?.toLocal();
            return ListTile(
              leading: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.file(
                  File('${album.files.path}/${row["id"]}/cover.jpg'),
                  width: 64,
                  height: 50,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => const Icon(Icons.sports_tennis),
                ),
              ),
              title: Text(
                titleOf(row),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text(
                '${date == null ? '' : isoDay(date)}  ·  ${row["hits"] ?? 0} 拍',
              ),
              trailing: const Icon(Icons.add_link),
              onTap: () => Navigator.pop(c, row),
            );
          },
        ),
      ),
    );
    if (job != null && context.mounted) {
      await addMedia(context, () => album.link(job));
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: album,
    builder: (context, _) => PopScope(
      canPop: !album.busy,
      child: Scaffold(
        appBar: AppBar(title: const Text('照片与视频')),
        body: SafeArea(
          child: CustomScrollView(
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 16),
                sliver: SliverToBoxAdapter(
                  child: context.panel([
                    context.heading(strip.activity.title),
                    g8,
                    context.sub(
                      '${strip.activity.date}  ·  ${strip.activity.sport.labelZh}  ·  ${compactDuration(strip.activity.durationSeconds)}',
                    ),
                    g16,
                    if (album.unreadable)
                      context.sub('附件索引无法读取，已保留原文件。')
                    else if (album.busy) ...[
                      const LinearProgressIndicator(),
                      g8,
                      context.sub('正在保存到本机…'),
                    ] else ...[
                      FilledButton.icon(
                        icon: const Icon(Icons.add_photo_alternate_outlined),
                        label: const Text('从相册选择'),
                        onPressed: () => addMedia(context, album.pick),
                      ),
                      if (strip.reviews != null) ...[
                        g8,
                        OutlinedButton.icon(
                          onPressed: () => chooseReview(context),
                          icon: const Icon(Icons.link),
                          label: const Text('关联已有羽球复盘'),
                        ),
                      ],
                    ],
                    g16,
                    context.sub('附件只保存在手机上。每次最多导入 8 项，合计不超过 1 GiB。'),
                  ]),
                ),
              ),
              if (album.items.isEmpty && !album.busy && !album.unreadable)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(32, 36, 32, 12),
                    child: Column(
                      children: [
                        Icon(
                          Icons.collections_outlined,
                          size: 48,
                          color: context.grey,
                        ),
                        g16,
                        context.heading('还没有照片或视频'),
                        g8,
                        context.sub('添加后可在训练下方查看，也能用于制作周报。'),
                      ],
                    ),
                  ),
                )
              else ...[
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
                    child: context.sub(
                      '${album.items.length} 项  ·  点开附件可查看或移除',
                    ),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  sliver: SliverGrid.builder(
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 3,
                          crossAxisSpacing: 6,
                          mainAxisSpacing: 6,
                        ),
                    itemCount: album.items.length,
                    itemBuilder: (context, i) {
                      final media = album.items[i];
                      return MediaThumbnail(
                        media,
                        onTap: () => strip.view(context, media),
                      );
                    },
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    ),
  );
}
