import 'package:material_ui/material_ui.dart';
import 'package:sports_sigma_app/training.dart';

import '../core/core.dart';
import '../media/gallery.dart';
import '../core/entry.dart';
import '../core/records.dart';

/// A sport contributes a viewer and a creation flow. No sport imports another.
abstract class SportModule {
  const SportModule();
  SportType get type;
  Color accent(BuildContext context);
  String get description;
  String get viewLabel;
  String get createLabel;
  Future<void> view(BuildContext context, SportContext sports);
  Future<void> create(BuildContext context, SportContext sports);
  Future<void> open(
    BuildContext context,
    SportContext sports,
    ActivitySummary a,
  ) => sports.showWorkout(context, a);
}

class SportContext {
  const SportContext(this.log, this.sigma, this.openSigma, {this.reviews});
  final ReviewSource? reviews;
  WorkoutAlbum album(ActivitySummary a) =>
      log.album(a, sigma.connectedAthleteId);
  Widget media(ActivitySummary a) => WorkoutMediaStrip(
    activity: a,
    album: album(a),
    reviews: a.sport == SportType.badminton ? reviews : null,
  );
  final TrainingLog log;
  final AppController sigma;
  final void Function(ActivitySummary a) openSigma;
  Totals get totals => Totals(log.activities(sigma.weeks));

  Future<void> showWorkout(BuildContext context, ActivitySummary a) async {
    if (!TrainingLog.local(a)) {
      openSigma(a);
      return;
    }
    await editWorkout(context, log, a.sport, existing: a);
  }
}

class SportGlyph extends StatelessWidget {
  const SportGlyph(this.sport, {super.key, this.size = 24, this.color});
  final SportType sport;
  final double size;
  final Color? color;
  @override
  Widget build(BuildContext context) => sport == SportType.badminton
      ? CustomPaint(
          size: Size.square(size),
          painter: _Shuttle(color ?? context.tint),
        )
      : Icon(sport.icon, size: size, color: color ?? context.tint);
}

class _Shuttle extends CustomPainter {
  const _Shuttle(this.color);
  final Color color;
  @override
  void paint(Canvas c, Size size) {
    c.scale(size.width / 32);
    c.translate(16, 16);
    c.rotate(0.73);
    c.translate(-16, -16);
    final p = Paint()
      ..color = color
      ..strokeWidth = 2
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    c.drawPath(
      Path()
        ..moveTo(11, 20)
        ..lineTo(5, 4)
        ..quadraticBezierTo(8, 1, 12, 4)
        ..quadraticBezierTo(16, 1, 20, 4)
        ..quadraticBezierTo(24, 1, 27, 4)
        ..lineTo(21, 20)
        ..close()
        ..moveTo(12, 4)
        ..lineTo(14, 20)
        ..moveTo(20, 4)
        ..lineTo(18, 20)
        ..moveTo(9, 14)
        ..lineTo(23, 14),
      p,
    );
    c.drawPath(
      Path()
        ..moveTo(10, 22)
        ..lineTo(22, 22)
        ..lineTo(22, 24)
        ..arcToPoint(const Offset(10, 24), radius: const Radius.circular(6))
        ..close(),
      p..style = PaintingStyle.fill,
    );
  }

  @override
  bool shouldRepaint(_Shuttle old) => old.color != color;
}

class WorkoutTile extends StatelessWidget {
  const WorkoutTile(
    this.a,
    this.open, {
    super.key,
    required this.sports,
    this.color,
    this.remove,
  });
  final SportContext sports;
  final ActivitySummary a;
  final VoidCallback open;
  final Color? color;
  final Future<void> Function()? remove;
  @override
  Widget build(BuildContext context) {
    final color = this.color ?? context.tint;
    final details = [
      SigmaFormatters.shortMonthDay(a.date),
      if (a.distanceKm > 0) '${a.distanceKm.toStringAsFixed(2)} km',
      compactDuration(a.durationSeconds),
      if (a.sport == SportType.running && a.avgPaceSecPerKm != null)
        SigmaFormatters.pace(a.avgPaceSecPerKm),
    ];
    return Material(
      color: context.card,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: open,
            onLongPress: remove == null
                ? null
                : () async {
                    final yes = await showDialog<bool>(
                      context: context,
                      builder: (c) => AlertDialog(
                        title: const Text('删除本机训练？'),
                        content: Text(
                          '将删除「${a.title}」及其附件副本。相册原件、羽球复盘和已生成的报告会保留。',
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(c),
                            child: const Text('取消'),
                          ),
                          TextButton(
                            onPressed: () => Navigator.pop(c, true),
                            child: Text(
                              '删除',
                              style: TextStyle(color: context.warn),
                            ),
                          ),
                        ],
                      ),
                    );
                    if (yes == true && context.mounted) {
                      try {
                        await remove!();
                      } catch (_) {
                        if (context.mounted) toast(context, '删除失败，请稍后再试');
                      }
                    }
                  },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 15),
              child: Row(
                children: [
                  CircleAvatar(
                    backgroundColor: color.withValues(alpha: .11),
                    radius: 20,
                    child: SportGlyph(a.sport, color: color),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          a.title,
                          style: context.face(
                            context.isLight ? 17 : 15,
                            context.ink,
                            FontWeight.w700,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 4),
                        Wrap(
                          spacing: 8,
                          runSpacing: 1,
                          children: [
                            for (final detail in details)
                              Text(
                                detail,
                                style: context.face(
                                  context.isLight ? 13 : 12,
                                  context.grey,
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      if (a.hasTrainingLoad)
                        Text(
                          '${a.trainingLoad} TSS',
                          style: context.face(13, color, FontWeight.bold),
                        ),
                      Text(
                        TrainingLog.local(a) ? '手动' : 'Intervals',
                        style: context.face(11, context.grey),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          sports.media(a),
        ],
      ),
    );
  }
}

class WorkoutList extends StatelessWidget {
  const WorkoutList(this.sport, this.sports, {super.key, this.module});
  final SportType sport;
  final SportContext sports;
  final SportModule? module;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([sports.sigma, sports.log]),
    builder: (context, _) {
      final t = sports.totals.sport(sport);
      final ctrl = sports.sigma;
      return ListView(
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 40),
        children: [
          if (t.count > 0) ...[
            Text(
              '已加载 ${t.count} 次  ·  ${compactDuration(t.seconds)}  ·  ${t.distance.toStringAsFixed(1)} km',
              style: context.face(13, context.grey),
            ),
            g16,
          ] else
            context.panel([
              SportGlyph(sport, size: 46),
              g16,
              context.heading('还没有${sport.labelZh}记录'),
              g8,
              context.sub(
                ctrl.connectedAthleteId == null
                    ? '可手动记录训练，也可以在设置里连接 Intervals.icu。'
                    : '可以手动记录训练，或加载更早的同步记录。',
              ),
              g16,
              FilledButton.icon(
                icon: const Icon(Icons.add),
                label: Text('记录${sport.labelZh}'),
                onPressed: () => editWorkout(context, sports.log, sport),
              ),
            ]),
          for (final a in t.activities) ...[
            WorkoutTile(
              a,
              () =>
                  module?.open(context, sports, a) ??
                  sports.showWorkout(context, a),
              sports: sports,
              color: module?.accent(context) ?? context.sky,
              remove: TrainingLog.local(a) ? () => sports.log.remove(a) : null,
            ),
            g8,
          ],
          if (ctrl.connectedAthleteId != null &&
              ctrl.hasMoreHistoricalWeeks &&
              ctrl.weeks.isNotEmpty)
            TextButton(
              onPressed: ctrl.isLoadingMoreWeeks
                  ? null
                  : () => ctrl.loadMoreHistoricalWeeks(),
              child: Text(ctrl.isLoadingMoreWeeks ? '加载中…' : '加载更早的训练'),
            ),
          if (t.activities.any(TrainingLog.local)) context.sub('长按手动记录可删除。'),
        ],
      );
    },
  );
}

class BasicSport extends SportModule {
  const BasicSport(this.type);
  @override
  final SportType type;
  @override
  Color accent(BuildContext context) => context.sky;
  @override
  String get description => '训练记录与数据详情';
  @override
  String get viewLabel => '查看记录';
  @override
  String get createLabel => '记录训练';
  @override
  Future<void> view(BuildContext context, SportContext sports) => push<void>(
    context,
    Scaffold(
      appBar: AppBar(
        title: Text(type.labelZh),
        actions: [
          IconButton(
            onPressed: () => create(context, sports),
            icon: const Icon(Icons.add),
          ),
        ],
      ),
      body: WorkoutList(type, sports),
    ),
  );
  @override
  Future<void> create(BuildContext context, SportContext sports) async {
    await editWorkout(context, sports.log, type);
  }
}
