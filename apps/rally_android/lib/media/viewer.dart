part of 'gallery.dart';

class _MediaViewer extends StatefulWidget {
  const _MediaViewer(this.item, this.reviews);
  final WorkoutMedia item;
  final ReviewSource? reviews;
  @override
  State<_MediaViewer> createState() => _MediaViewerState();
}

class _MediaViewerState extends State<_MediaViewer> {
  WorkoutMedia get item => widget.item;
  VideoPlayerController? player;
  bool failed = false;
  @override
  void initState() {
    super.initState();
    if (item.video) load();
  }

  Future<void> load() async {
    final c = player = VideoPlayerController.file(item.file);
    try {
      await c.initialize();
      if (!mounted) return;
      await c.setVolume(0);
      if (!mounted) return;
      await c.play();
      if (mounted) setState(() {});
    } catch (_) {
      if (mounted) setState(() => failed = true);
    }
  }

  @override
  void dispose() {
    player?.dispose();
    super.dispose();
  }

  Future<void> remove() async {
    await player?.pause();
    if (!mounted) return;
    final unlink = item.reviewId != null;
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(
          unlink ? '解除这份复盘的关联？' : '移除这${item.video ? '段视频' : '张照片'}？',
        ),
        content: Text(unlink ? '复盘库中的视频和报告会保留。' : '仅删除这次训练中的附件副本，相册原件不受影响。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: Text(unlink ? '解除关联' : '移除'),
          ),
        ],
      ),
    );
    if (!mounted || yes != true) return;
    try {
      await item.album.remove(item);
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (mounted) toast(context, '移除失败，请检查本机存储');
    }
  }

  Future<void> review() async {
    await player?.pause();
    if (!mounted) return;
    final review = widget.reviews
        ?.available()
        .where((j) => j['id'] == item.reviewId)
        .firstOrNull;
    if (review == null) {
      toast(context, '未找到原复盘，请检查羽球复盘库');
      return;
    }
    await widget.reviews!.open(context, review);
  }

  Widget preview() {
    if (!item.video) {
      return InteractiveViewer(
        minScale: 1,
        maxScale: 5,
        child: Center(
          child: Image(
            image: ResizeImage(
              FileImage(item.file),
              width: 2560,
              height: 2560,
              policy: ResizeImagePolicy.fit,
            ),
            fit: BoxFit.contain,
            errorBuilder: (_, _, _) => const Text('照片无法读取'),
          ),
        ),
      );
    }
    final c = player!;
    if (failed) return const Center(child: Text('视频无法播放或已被移除'));
    if (!c.value.isInitialized) {
      return const Center(child: CircularProgressIndicator());
    }
    return ValueListenableBuilder(
      valueListenable: c,
      child: AspectRatio(
        aspectRatio: c.value.aspectRatio,
        child: VideoPlayer(c),
      ),
      builder: (context, v, child) {
        if (v.hasError) return const Center(child: Text('暂不支持此视频格式'));
        final toggle = v.isPlaying ? c.pause : c.play;
        return Column(
          children: [
            Expanded(
              child: GestureDetector(
                onTap: toggle,
                behavior: HitTestBehavior.opaque,
                child: Center(child: child),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: [
                  IconButton(
                    icon: Icon(v.isPlaying ? Icons.pause : Icons.play_arrow),
                    onPressed: toggle,
                  ),
                  Text(
                    stamp(v.position.inMilliseconds / 1000),
                    style: context.face(12),
                  ),
                  Expanded(
                    child: Slider(
                      min: 0,
                      max: v.duration.inMilliseconds.toDouble().clamp(
                        1,
                        double.infinity,
                      ),
                      value: v.position.inMilliseconds
                          .clamp(0, v.duration.inMilliseconds)
                          .toDouble(),
                      onChanged: (n) =>
                          c.seekTo(Duration(milliseconds: n.round())),
                    ),
                  ),
                  Text(
                    stamp(v.duration.inMilliseconds / 1000),
                    style: context.face(12),
                  ),
                  IconButton(
                    icon: Icon(
                      v.volume == 0 ? Icons.volume_off : Icons.volume_up,
                    ),
                    onPressed: () => c.setVolume(v.volume == 0 ? 1 : 0),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(item.kind),
      actions: [
        IconButton(
          tooltip: '移除附件',
          icon: const Icon(Icons.delete_outline),
          onPressed: remove,
        ),
      ],
    ),
    body: SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: preview()),
          if (item.reviewId != null)
            Padding(
              padding: const EdgeInsets.all(16),
              child: FilledButton.icon(
                onPressed: review,
                icon: const Icon(Icons.sports_tennis),
                label: const Text('打开逐拍复盘'),
              ),
            ),
        ],
      ),
    ),
  );
}
