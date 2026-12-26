part of 'badminton.dart';

const bones = [
  (5, 6),
  (5, 7),
  (7, 9),
  (6, 8),
  (8, 10),
  (5, 11),
  (6, 12),
  (11, 12),
  (11, 13),
  (13, 15),
  (12, 14),
  (14, 16),
];

class Skeleton extends CustomPainter {
  final Json report;
  final int frame;
  final dynamic player;
  final bool drawBody, drawFlight;
  final int hot;
  Skeleton(
    this.report,
    this.frame,
    this.player,
    this.drawBody,
    this.drawFlight,
    this.hot,
  );
  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / report['meta']['width'],
        sy = size.height / report['meta']['height'];
    Offset point(List xy) =>
        Offset((xy[0] * sx).toDouble(), (xy[1] * sy).toDouble());
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    final dot = Paint();
    canvas.clipRect(Offset.zero & size);
    if (drawBody) {
      for (final p in bodies(report, frame)) {
        final selected = player == p['id'];
        final color = selected
            ? const Color(0xffb8f25a)
            : const Color(0xff8bd8ff);
        final k = p['kp'];
        for (final (a, b) in bones) {
          if (k[a][2] < .4 || k[b][2] < .4) continue;
          canvas.drawLine(
            point(k[a]),
            point(k[b]),
            line
              ..color = Colors.black54
              ..strokeWidth = 3,
          );
          canvas.drawLine(
            point(k[a]),
            point(k[b]),
            line
              ..color = color
              ..strokeWidth = selected ? 1.8 : 1.15,
          );
        }
        for (int j = 5; j <= 16; j++) {
          if (k[j][2] < .4) continue;
          canvas.drawCircle(point(k[j]), 1.4, dot..color = Colors.white);
          if (selected && hot == j) {
            canvas.drawCircle(
              point(k[j]),
              6,
              line
                ..color = const Color(0xffffb97b)
                ..strokeWidth = 2,
            );
          }
        }
        final b = p['box'];
        final x = ((b[0] + b[2]) / 2 * sx as double).clamp(
          11.0,
          size.width - 11,
        );
        final y = ((b[1] * sy - 10) as double).clamp(10.0, size.height - 10);
        canvas.drawCircle(Offset(x, y), 8, dot..color = color);
        final label = TextPainter(
          text: TextSpan(
            text: '${p['id']}',
            style: const TextStyle(
              fontSize: 10,
              color: Colors.black,
              fontWeight: FontWeight.bold,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        label.paint(canvas, Offset(x - label.width / 2, y - label.height / 2));
      }
    }
    if (drawFlight) {
      Offset? last;
      final frames = (report['meta']['fps'] * .55).ceil() as int;
      for (int f = math.max(0, frame - frames); f <= frame; f++) {
        final pt = bird(report, f);
        if (pt == null) {
          last = null;
          continue;
        }
        final here = point(pt);
        if (last != null && (here - last).distance < size.width * .4) {
          canvas.drawLine(
            last,
            here,
            line
              ..color = const Color(0xff12eeff)
                  .withValues(alpha: 1 - (frame - f) / frames)
              ..strokeWidth = 2.6,
          );
        }
        if (f == frame) {
          canvas.drawCircle(
            here,
            5.5,
            line
              ..color = Colors.black87
              ..strokeWidth = 3,
          );
          canvas.drawCircle(
            here,
            5.5,
            line
              ..color = const Color(0xff12eeff)
              ..strokeWidth = 1.8,
          );
        }
        last = here;
      }
    }
  }

  @override
  bool shouldRepaint(Skeleton old) =>
      frame != old.frame ||
      drawFlight != old.drawFlight ||
      drawBody != old.drawBody ||
      player != old.player ||
      hot != old.hot ||
      report != old.report;
}

class Playback extends StatefulWidget {
  final VideoPlayerController controller;
  final Json data;
  final Json? selected;
  final int hot;
  final ValueChanged<int>? mark;
  const Playback(
    this.controller,
    this.data,
    this.selected,
    this.hot,
    this.mark, {
    super.key,
  });
  @override
  State<Playback> createState() => _Playback();
}

class _Playback extends State<Playback> {
  bool body = true, flight = true;
  VideoPlayerController get video => widget.controller;
  Widget filter(String name, bool on, VoidCallback action) => TextButton(
    style: TextButton.styleFrom(
      minimumSize: const Size(45, 36),
      padding: const EdgeInsets.symmetric(horizontal: 7),
      foregroundColor: on ? context.tint : context.grey,
    ),
    onPressed: action,
    child: Text('${on ? "✓ " : ""}$name'),
  );
  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: video,
    builder: (context, v, child) {
      final r = widget.data, fps = r['meta']['fps'];
      final sec = v.position.inMilliseconds / 1000,
          duration = math.max(.01, v.duration.inMilliseconds / 1000);
      final f = clampFrame(r, (sec * fps).round());
      Future<void> step(int change) async {
        await video.pause();
        await video.seekTo(
          Duration(
            milliseconds: (1000 * clampFrame(r, f + change) / fps).round(),
          ),
        );
      }

      return Column(
        children: [
          Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(context).height * .4,
              ),
              child: AspectRatio(
                aspectRatio: v.aspectRatio,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      child!,
                      CustomPaint(
                        painter: Skeleton(
                          r,
                          f,
                          widget.selected?['player'],
                          body,
                          flight,
                          widget.selected?['frame'] == f ? widget.hot : -1,
                        ),
                      ),
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => v.isPlaying ? video.pause() : video.play(),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Row(
            children: [
              IconButton(
                tooltip: v.isPlaying ? '暂停' : '播放',
                onPressed: () => v.isPlaying ? video.pause() : video.play(),
                icon: Icon(
                  v.isPlaying ? Icons.pause : Icons.play_arrow,
                  color: context.tint,
                ),
              ),
              Expanded(
                child: Slider(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  value: sec.clamp(0, duration),
                  max: duration,
                  onChangeStart: (_) => video.pause(),
                  onChanged: (s) =>
                      video.seekTo(Duration(milliseconds: (s * 1000).round())),
                ),
              ),
              Text(stamp(sec, exact: true), style: context.face(12)),
              TextButton(
                onPressed: () =>
                    video.setPlaybackSpeed(switch (v.playbackSpeed) {
                      1 => .5,
                      .5 => .25,
                      _ => 1,
                    }),
                child: Text('${v.playbackSpeed}×'),
              ),
            ],
          ),
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              IconButton(
                tooltip: '上一帧',
                onPressed: () => step(-1),
                icon: const Icon(Icons.skip_previous_rounded),
              ),
              IconButton(
                tooltip: '下一帧',
                onPressed: () => step(1),
                icon: const Icon(Icons.skip_next_rounded),
              ),
              filter('骨架', body, () => setState(() => body = !body)),
              filter('球路', flight, () => setState(() => flight = !flight)),
              if (widget.mark != null)
                TextButton(
                  onPressed: () {
                    video.pause();
                    widget.mark!(f);
                  },
                  child: const Text('+ 记一拍'),
                ),
            ],
          ),
        ],
      );
    },
    child: VideoPlayer(video),
  );
}
