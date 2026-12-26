import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../models/activity.dart';
import '../models/enums.dart';
import '../models/trends.dart';
import '../models/week_summary.dart';
import '../theme/sigma_colors.dart';
import '../theme/sigma_typography.dart';
import '../utils/formatters.dart';

// ============================================================================
// 1. Load vs Recovery Dual-Axis Chart (Week Deep-Dive)
// ============================================================================

class LoadVsRecoveryChart extends StatefulWidget {
  const LoadVsRecoveryChart({
    super.key,
    required this.points,
    required this.showRestingHr,
  });

  final List<DailyLoadRecoveryPoint> points;
  final bool showRestingHr;

  @override
  State<LoadVsRecoveryChart> createState() => _LoadVsRecoveryChartState();
}

class _LoadVsRecoveryChartState extends State<LoadVsRecoveryChart> {
  int? _hoveredIndex;

  @override
  Widget build(BuildContext context) {
    if (widget.points.isEmpty) {
      return const SizedBox(height: 180);
    }
    final hovered = _hoveredIndex != null && _hoveredIndex! < widget.points.length
        ? widget.points[_hoveredIndex!]
        : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        SizedBox(
          height: 22,
          child: hovered == null
              ? Text(
                  '悬停查看每日负荷与${widget.showRestingHr ? '静息心率' : 'HRV'}对应关系',
                  style: context.sigma.caption,
                )
              : Row(
                  children: <Widget>[
                    Text(
                      '${hovered.dayLabel} (${SigmaFormatters.shortMonthDay(hovered.date)})',
                      style: context.sigma.compactMetric,
                    ),
                    const SizedBox(width: 14),
                    Text(
                      'LOAD ${hovered.load}',
                      style: context.sigma.compactMetric.copyWith(
                        color: context.sigma.accentForest,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Text(
                      widget.showRestingHr
                          ? (hovered.restingHr > 0
                              ? 'RHR ${hovered.restingHr} bpm'
                              : 'RHR —')
                          : (hovered.hrvMs > 0
                              ? 'HRV ${hovered.hrvMs.round()} ms'
                              : 'HRV —'),
                      style: context.sigma.compactMetric.copyWith(
                        color: context.sigma.zone2,
                      ),
                    ),
                  ],
                ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 196,
          width: double.infinity,
          child: LayoutBuilder(
            builder: (context, constraints) {
              return MouseRegion(
                onHover: (e) {
                  final usable = (constraints.maxWidth - 48).clamp(1.0, 99999.0);
                  final rel = ((e.localPosition.dx - 24) / usable).clamp(0.0, 0.999);
                  setState(() => _hoveredIndex = (rel * widget.points.length).floor());
                },
                onExit: (_) => setState(() => _hoveredIndex = null),
                child: CustomPaint(
                  painter: _LoadVsRecoveryPainter(
                    palette: context.sigma,
                    points: widget.points,
                    showRestingHr: widget.showRestingHr,
                    hoveredIndex: _hoveredIndex,
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _LoadVsRecoveryPainter extends CustomPainter {
  final SigmaPalette palette;
  _LoadVsRecoveryPainter({
    required this.palette,
    required this.points,
    required this.showRestingHr,
    required this.hoveredIndex,
  });

  final List<DailyLoadRecoveryPoint> points;
  final bool showRestingHr;
  final int? hoveredIndex;

  @override
  void paint(Canvas canvas, Size size) {
    const leftPad = 32.0;
    const rightPad = 32.0;
    const topPad = 14.0;
    const bottomPad = 26.0;
    final chartW = size.width - leftPad - rightPad;
    final chartH = size.height - topPad - bottomPad;
    if (chartW <= 10 || chartH <= 10) return;

    // Subtle horizontal gridlines
    final gridPaint = Paint()
      ..color = palette.hairlineBorder
      ..strokeWidth = 1;
    for (int i = 0; i <= 3; i++) {
      final y = topPad + (chartH * i / 3);
      canvas.drawLine(Offset(leftPad, y), Offset(size.width - rightPad, y), gridPaint);
    }

    final maxLoad = math.max(
      100.0,
      points.map((p) => p.load.toDouble()).reduce(math.max) * 1.15,
    );
    final recValues = points
        .map((p) => showRestingHr ? p.restingHr.toDouble() : p.hrvMs)
        .where((value) => value > 0)
        .toList();
    final minRec = recValues.isEmpty ? 0.0 : recValues.reduce(math.min) - 4;
    final maxRec = recValues.isEmpty ? 0.0 : recValues.reduce(math.max) + 4;
    final recSpan = math.max(1.0, maxRec - minRec);

    final slotW = chartW / points.length;
    final barW = (slotW * 0.44).clamp(12.0, 36.0);

    final linePath = Path();
    final dotOffsets = <int, Offset>{};
    var previousReading = false;

    for (int i = 0; i < points.length; i++) {
      final p = points[i];
      final cx = leftPad + slotW * (i + 0.5);
      final barH = (p.load / maxLoad) * chartH;
      final barRect = RRect.fromRectAndCorners(
        Rect.fromLTWH(cx - barW / 2, topPad + chartH - barH, barW, barH),
        topLeft: const Radius.circular(6),
        topRight: const Radius.circular(6),
      );
      final isHovered = hoveredIndex == i;
      final barPaint = Paint()
        ..color = isHovered
            ? palette.accentAcid.withValues(alpha: 0.78)
            : palette.accentForest.withValues(alpha: 0.34);
      canvas.drawRRect(barRect, barPaint);

      final rec = showRestingHr ? p.restingHr.toDouble() : p.hrvMs;
      if (rec > 0) {
        final recNorm = (rec - minRec) / recSpan;
        final pt = Offset(cx, topPad + chartH - recNorm * chartH);
        dotOffsets[i] = pt;
        if (previousReading) {
          linePath.lineTo(pt.dx, pt.dy);
        } else {
          linePath.moveTo(pt.dx, pt.dy);
        }
      }
      previousReading = rec > 0;

      // Day label
      _drawText(
        canvas,
        p.dayLabel,
        Offset(cx, size.height - 14),
        palette.caption.copyWith(
          color: isHovered ? palette.textPrimary : palette.textSecondary,
        ),
        alignCenter: true,
      );
    }

    // Recovery line
    final linePaint = Paint()
      ..color = palette.zone2
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(linePath, linePaint);

    for (final offset in dotOffsets.entries) {
      final pt = offset.value;
      final isHovered = hoveredIndex == offset.key;
      canvas.drawCircle(
        pt,
        isHovered ? 5.2 : 3.5,
        Paint()..color = isHovered ? palette.accentAcid : palette.zone2,
      );
      canvas.drawCircle(
        pt,
        isHovered ? 2.2 : 1.5,
        Paint()..color = palette.surfacePrimary,
      );
    }

    // Axis ticks
    _drawText(canvas, '${maxLoad.round()}', Offset(4, topPad - 6), palette.caption);
    _drawText(canvas, '0', Offset(12, topPad + chartH - 6), palette.caption);
    if (recValues.isNotEmpty) {
      _drawText(
        canvas,
        '${maxRec.round()}',
        Offset(size.width - rightPad + 6, topPad - 6),
        palette.caption.copyWith(color: palette.zone2),
      );
      _drawText(
        canvas,
        '${minRec.round()}',
        Offset(size.width - rightPad + 6, topPad + chartH - 6),
        palette.caption.copyWith(color: palette.zone2),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _LoadVsRecoveryPainter oldDelegate) =>
      oldDelegate.palette != palette ||
      oldDelegate.points != points ||
      oldDelegate.showRestingHr != showRestingHr ||
      oldDelegate.hoveredIndex != hoveredIndex;
}

// ============================================================================
// 2. Synchronized Activity Stream Chart with Crosshair & Brush Zoom
// ============================================================================

enum StreamMetric {
  power('功率 W', SigmaColors.chartPower),
  heartRate('心率 bpm', SigmaColors.chartHeartRate),
  pace('配速 /km', SigmaColors.chartPace),
  cadence('踏频/步频', SigmaColors.chartCadence),
  altitude('海拔 m', SigmaColors.chartAltitude);

  const StreamMetric(this.label, this.color);
  final String label;
  final Color color;
}

class SynchronizedStreamChart extends StatefulWidget {
  const SynchronizedStreamChart({
    super.key,
    required this.streams,
    required this.enabledMetrics,
  });

  final List<ActivityStreamPoint> streams;
  final Set<StreamMetric> enabledMetrics;

  @override
  State<SynchronizedStreamChart> createState() =>
      _SynchronizedStreamChartState();
}

class _SynchronizedStreamChartState extends State<SynchronizedStreamChart> {
  double _zoomStart = 0.0;
  double _zoomEnd = 1.0;
  double? _hoverFrac;
  double? _dragStartFrac;
  double? _dragCurrentFrac;

  bool get _isZoomed => _zoomStart > 0.01 || _zoomEnd < 0.99;

  List<ActivityStreamPoint> get _visibleStreams {
    if (widget.streams.isEmpty) return const <ActivityStreamPoint>[];
    final startIdx =
        (_zoomStart * (widget.streams.length - 1)).floor().clamp(0, widget.streams.length - 1);
    final endIdx =
        (_zoomEnd * (widget.streams.length - 1)).ceil().clamp(startIdx + 1, widget.streams.length);
    return widget.streams.sublist(startIdx, endIdx);
  }

  void _resetZoom() {
    setState(() {
      _zoomStart = 0.0;
      _zoomEnd = 1.0;
      _dragStartFrac = null;
      _dragCurrentFrac = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final visible = _visibleStreams;
    ActivityStreamPoint? inspected;
    if (_hoverFrac != null && visible.isNotEmpty) {
      final idx = (_hoverFrac! * (visible.length - 1))
          .round()
          .clamp(0, visible.length - 1);
      inspected = visible[idx];
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: inspected == null
                  ? Text(
                      '桌面鼠标悬停十字准星读数 · 按住拖动框选区间缩放',
                      style: context.sigma.caption,
                    )
                  : Wrap(
                      spacing: 14,
                      runSpacing: 4,
                      children: <Widget>[
                        Text(
                          SigmaFormatters.durationMmSs(inspected.elapsedSeconds),
                          style: context.sigma.compactMetric,
                        ),
                        if (widget.enabledMetrics.contains(StreamMetric.power) &&
                            inspected.powerW != null)
                          Text(
                            '${inspected.powerW!.round()} W',
                            style: context.sigma.compactMetric.copyWith(
                              color: context.sigma.chartPower,
                            ),
                          ),
                        if (widget.enabledMetrics.contains(StreamMetric.heartRate) &&
                            inspected.heartRate != null)
                          Text(
                            '${inspected.heartRate!.round()} bpm',
                            style: context.sigma.compactMetric.copyWith(
                              color: context.sigma.chartHeartRate,
                            ),
                          ),
                        if (widget.enabledMetrics.contains(StreamMetric.pace) &&
                            inspected.paceSecPerKm != null)
                          Text(
                            SigmaFormatters.pace(inspected.paceSecPerKm!.round()),
                            style: context.sigma.compactMetric.copyWith(
                              color: context.sigma.chartPace,
                            ),
                          ),
                        if (widget.enabledMetrics.contains(StreamMetric.cadence) &&
                            inspected.cadence != null)
                          Text(
                            '${inspected.cadence!.round()} spm/rpm',
                            style: context.sigma.compactMetric.copyWith(
                              color: context.sigma.chartCadence,
                            ),
                          ),
                        if (widget.enabledMetrics.contains(StreamMetric.altitude) &&
                            inspected.altitudeM != null)
                          Text(
                            '${inspected.altitudeM!.round()} m',
                            style: context.sigma.compactMetric.copyWith(
                              color: context.sigma.chartAltitude,
                            ),
                          ),
                      ],
                    ),
            ),
            if (_isZoomed)
              TextButton.icon(
                onPressed: _resetZoom,
                icon: const Icon(Icons.zoom_out_map_rounded, size: 14),
                label: const Text('重置缩放'),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
          ],
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 220,
          width: double.infinity,
          child: LayoutBuilder(
            builder: (context, constraints) {
              double toFrac(double dx) =>
                  ((dx - 12) / math.max(1, constraints.maxWidth - 24)).clamp(0.0, 1.0);

              return MouseRegion(
                cursor: SystemMouseCursors.precise,
                onHover: (e) => setState(() => _hoverFrac = toFrac(e.localPosition.dx)),
                onExit: (_) => setState(() => _hoverFrac = null),
                child: GestureDetector(
                  onDoubleTap: _resetZoom,
                  onHorizontalDragStart: (d) {
                    final f = toFrac(d.localPosition.dx);
                    setState(() {
                      _dragStartFrac = f;
                      _dragCurrentFrac = f;
                    });
                  },
                  onHorizontalDragUpdate: (d) {
                    setState(() {
                      _dragCurrentFrac = toFrac(d.localPosition.dx);
                      _hoverFrac = _dragCurrentFrac;
                    });
                  },
                  onHorizontalDragEnd: (_) {
                    if (_dragStartFrac != null && _dragCurrentFrac != null) {
                      final a = math.min(_dragStartFrac!, _dragCurrentFrac!);
                      final b = math.max(_dragStartFrac!, _dragCurrentFrac!);
                      if (b - a > 0.05) {
                        final span = _zoomEnd - _zoomStart;
                        setState(() {
                          final nextStart = _zoomStart + a * span;
                          final nextEnd = _zoomStart + b * span;
                          _zoomStart = nextStart.clamp(0.0, 0.94);
                          _zoomEnd = nextEnd.clamp(_zoomStart + 0.06, 1.0);
                        });
                      }
                    }
                    setState(() {
                      _dragStartFrac = null;
                      _dragCurrentFrac = null;
                    });
                  },
                  child: CustomPaint(
                    painter: _StreamChartPainter(
                      palette: context.sigma,
                      streams: visible,
                      enabledMetrics: widget.enabledMetrics,
                      hoverFrac: _hoverFrac,
                      brushStart: _dragStartFrac,
                      brushEnd: _dragCurrentFrac,
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _StreamChartPainter extends CustomPainter {
  final SigmaPalette palette;
  _StreamChartPainter({
    required this.palette,
    required this.streams,
    required this.enabledMetrics,
    required this.hoverFrac,
    required this.brushStart,
    required this.brushEnd,
  });

  final List<ActivityStreamPoint> streams;
  final Set<StreamMetric> enabledMetrics;
  final double? hoverFrac;
  final double? brushStart;
  final double? brushEnd;

  @override
  void paint(Canvas canvas, Size size) {
    if (streams.length < 2) return;
    const padH = 12.0;
    const padTop = 12.0;
    const padBottom = 24.0;
    final chartW = size.width - padH * 2;
    final chartH = size.height - padTop - padBottom;

    // Gridlines
    final gridPaint = Paint()
      ..color = palette.hairlineBorder
      ..strokeWidth = 1;
    for (int i = 0; i <= 3; i++) {
      final y = padTop + chartH * (i / 3);
      canvas.drawLine(Offset(padH, y), Offset(size.width - padH, y), gridPaint);
    }

    // Altitude filled area first
    if (enabledMetrics.contains(StreamMetric.altitude)) {
      _paintSeries(
        canvas,
        chartW,
        chartH,
        padH,
        padTop,
        streams.map((s) => s.altitudeM).toList(),
        palette.chartAltitude,
        fillArea: true,
      );
    }

    if (enabledMetrics.contains(StreamMetric.power)) {
      _paintSeries(
        canvas,
        chartW,
        chartH,
        padH,
        padTop,
        streams.map((s) => s.powerW).toList(),
        palette.chartPower,
      );
    }
    if (enabledMetrics.contains(StreamMetric.heartRate)) {
      _paintSeries(
        canvas,
        chartW,
        chartH,
        padH,
        padTop,
        streams.map((s) => s.heartRate).toList(),
        palette.chartHeartRate,
      );
    }
    if (enabledMetrics.contains(StreamMetric.pace)) {
      _paintSeries(
        canvas,
        chartW,
        chartH,
        padH,
        padTop,
        streams.map((s) => s.paceSecPerKm).toList(),
        palette.chartPace,
        invertY: true,
      );
    }
    if (enabledMetrics.contains(StreamMetric.cadence)) {
      _paintSeries(
        canvas,
        chartW,
        chartH,
        padH,
        padTop,
        streams.map((s) => s.cadence).toList(),
        palette.chartCadence,
      );
    }

    // Brush selection highlight
    if (brushStart != null && brushEnd != null) {
      final left = padH + math.min(brushStart!, brushEnd!) * chartW;
      final right = padH + math.max(brushStart!, brushEnd!) * chartW;
      canvas.drawRect(
        Rect.fromLTRB(left, padTop, right, padTop + chartH),
        Paint()..color = palette.accentAcid.withValues(alpha: 0.14),
      );
      final borderPaint = Paint()
        ..color = palette.accentAcid.withValues(alpha: 0.7)
        ..strokeWidth = 1;
      canvas.drawLine(Offset(left, padTop), Offset(left, padTop + chartH), borderPaint);
      canvas.drawLine(Offset(right, padTop), Offset(right, padTop + chartH), borderPaint);
    }

    // Hover crosshair
    if (hoverFrac != null) {
      final x = padH + hoverFrac! * chartW;
      canvas.drawLine(
        Offset(x, padTop),
        Offset(x, padTop + chartH),
        Paint()
          ..color = palette.textPrimary.withValues(alpha: 0.45)
          ..strokeWidth = 1,
      );
    }

    // Elapsed time labels
    const ticks = 4;
    for (int i = 0; i <= ticks; i++) {
      final frac = i / ticks;
      final idx = (frac * (streams.length - 1)).round();
      final x = padH + frac * chartW;
      _drawText(
        canvas,
        SigmaFormatters.durationMmSs(streams[idx].elapsedSeconds),
        Offset(x, size.height - 14),
        palette.caption,
        alignCenter: i > 0 && i < ticks,
        alignRight: i == ticks,
      );
    }
  }

  void _paintSeries(
    Canvas canvas,
    double chartW,
    double chartH,
    double padH,
    double padTop,
    List<double?> values,
    Color color, {
    bool fillArea = false,
    bool invertY = false,
  }) {
    final valid = values.whereType<double>().toList();
    if (valid.length < 2) return;
    final minV = valid.reduce(math.min);
    final maxV = valid.reduce(math.max);
    final span = math.max(1.0, maxV - minV);

    final path = Path();
    bool started = false;
    double firstX = padH;
    double lastX = padH;

    for (int i = 0; i < values.length; i++) {
      final v = values[i];
      if (v == null) continue;
      final x = padH + (i / (values.length - 1)) * chartW;
      double norm = (v - minV) / span;
      if (invertY) norm = 1.0 - norm;
      final y = padTop + chartH - norm * chartH;
      if (!started) {
        path.moveTo(x, y);
        firstX = x;
        started = true;
      } else {
        path.lineTo(x, y);
      }
      lastX = x;
    }

    if (fillArea && started) {
      final fillPath = Path.from(path)
        ..lineTo(lastX, padTop + chartH)
        ..lineTo(firstX, padTop + chartH)
        ..close();
      canvas.drawPath(
        fillPath,
        Paint()..color = color.withValues(alpha: 0.16),
      );
    }

    canvas.drawPath(
      path,
      Paint()
        ..color = fillArea ? color.withValues(alpha: 0.45) : color
        ..style = PaintingStyle.stroke
        ..strokeWidth = fillArea ? 1.2 : 1.9
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(covariant _StreamChartPainter oldDelegate) => true;
}

// ============================================================================
// 3. Multi-Week Stacked Load Chart (Trends)
// ============================================================================

class MultiWeekStackedLoadChart extends StatefulWidget {
  const MultiWeekStackedLoadChart({super.key, required this.points});

  final List<WeeklyLoadStackPoint> points;

  @override
  State<MultiWeekStackedLoadChart> createState() =>
      _MultiWeekStackedLoadChartState();
}

class _MultiWeekStackedLoadChartState extends State<MultiWeekStackedLoadChart> {
  int? _hoveredIndex;

  @override
  Widget build(BuildContext context) {
    if (widget.points.isEmpty) return const SizedBox(height: 180);
    final hovered = _hoveredIndex != null && _hoveredIndex! < widget.points.length
        ? widget.points[_hoveredIndex!]
        : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        SizedBox(
          height: 22,
          child: hovered == null
              ? Text('悬停柱状图查看单周训练负荷与 Z1~Z7 区间构成', style: context.sigma.caption)
              : Row(
                  children: <Widget>[
                    Text(
                      '${hovered.weekLabel} (${hovered.weekStart})',
                      style: context.sigma.compactMetric,
                    ),
                    const SizedBox(width: 14),
                    Text(
                      'TOTAL LOAD ${hovered.totalLoad}',
                      style: context.sigma.compactMetric.copyWith(
                        color: context.sigma.accentAcid,
                      ),
                    ),
                  ],
                ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 196,
          width: double.infinity,
          child: LayoutBuilder(
            builder: (context, constraints) {
              return MouseRegion(
                onHover: (e) {
                  final usable = (constraints.maxWidth - 40).clamp(1.0, 99999.0);
                  final frac = ((e.localPosition.dx - 28) / usable).clamp(0.0, 0.999);
                  setState(() => _hoveredIndex = (frac * widget.points.length).floor());
                },
                onExit: (_) => setState(() => _hoveredIndex = null),
                child: CustomPaint(
                  painter: _StackedLoadPainter(
                    palette: context.sigma,
                    points: widget.points,
                    hoveredIndex: _hoveredIndex,
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _StackedLoadPainter extends CustomPainter {
  final SigmaPalette palette;
  _StackedLoadPainter({
    required this.palette,
    required this.points,
    required this.hoveredIndex,
  });

  final List<WeeklyLoadStackPoint> points;
  final int? hoveredIndex;

  @override
  void paint(Canvas canvas, Size size) {
    const leftPad = 32.0;
    const rightPad = 12.0;
    const topPad = 12.0;
    const bottomPad = 24.0;
    final chartW = size.width - leftPad - rightPad;
    final chartH = size.height - topPad - bottomPad;
    if (chartW <= 10 || chartH <= 10) return;

    final maxLoad = math.max(
      120.0,
      points.map((p) => p.totalLoad.toDouble()).reduce(math.max) * 1.12,
    );

    final gridPaint = Paint()
      ..color = palette.hairlineBorder
      ..strokeWidth = 1;
    for (int i = 0; i <= 3; i++) {
      final y = topPad + chartH * i / 3;
      canvas.drawLine(Offset(leftPad, y), Offset(size.width - rightPad, y), gridPaint);
    }

    final slotW = chartW / points.length;
    final barW = (slotW * 0.64).clamp(4.0, 26.0);
    final labelStep = points.length > 20 ? 6 : (points.length > 10 ? 2 : 1);

    for (int i = 0; i < points.length; i++) {
      final p = points[i];
      final cx = leftPad + slotW * (i + 0.5);
      double bottomY = topPad + chartH;
      final isHovered = hoveredIndex == i;

      for (final zone in IntensityZone.values) {
        final load = p.zoneLoads[zone] ?? 0;
        if (load <= 0) continue;
        final segH = (load / maxLoad) * chartH;
        canvas.drawRect(
          Rect.fromLTWH(cx - barW / 2, bottomY - segH, barW, segH),
          Paint()
            ..color = palette.tone(zone.color).withValues(alpha: isHovered ? 1.0 : 0.78),
        );
        bottomY -= segH;
      }

      if (i % labelStep == 0 || i == points.length - 1) {
        _drawText(
          canvas,
          p.weekLabel,
          Offset(cx, size.height - 14),
          palette.caption.copyWith(
            color: isHovered ? palette.textPrimary : palette.textSecondary,
          ),
          alignCenter: true,
        );
      }
    }

    _drawText(canvas, '${maxLoad.round()}', Offset(2, topPad - 6), palette.caption);
    _drawText(canvas, '0', Offset(12, topPad + chartH - 6), palette.caption);
  }

  @override
  bool shouldRepaint(covariant _StackedLoadPainter oldDelegate) =>
      oldDelegate.palette != palette ||
      oldDelegate.points != points || oldDelegate.hoveredIndex != hoveredIndex;
}

// ============================================================================
// 4. PMC Fitness Management Chart (CTL / ATL / TSB)
// ============================================================================

class PmcFitnessChart extends StatefulWidget {
  const PmcFitnessChart({super.key, required this.series});

  final List<PmcPoint> series;

  @override
  State<PmcFitnessChart> createState() => _PmcFitnessChartState();
}

class _PmcFitnessChartState extends State<PmcFitnessChart> {
  int? _hoveredIndex;

  @override
  Widget build(BuildContext context) {
    if (widget.series.isEmpty) return const SizedBox(height: 180);
    final point = _hoveredIndex != null && _hoveredIndex! < widget.series.length
        ? widget.series[_hoveredIndex!]
        : widget.series.last;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Wrap(
          spacing: 16,
          runSpacing: 4,
          children: <Widget>[
            Text(point.date, style: context.sigma.compactMetric),
            Text(
              'CTL ${point.ctl.toStringAsFixed(1)}',
              style: context.sigma.compactMetric.copyWith(color: context.sigma.zone2),
            ),
            Text(
              'ATL ${point.atl.toStringAsFixed(1)}',
              style: context.sigma.compactMetric.copyWith(color: context.sigma.zone5),
            ),
            Text(
              'TSB ${SigmaFormatters.signedNumber(point.tsb)}',
              style: context.sigma.compactMetric.copyWith(
                color: context.sigma.tsbColor(point.tsb),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 200,
          width: double.infinity,
          child: LayoutBuilder(
            builder: (context, constraints) {
              return MouseRegion(
                onHover: (e) {
                  final usable = (constraints.maxWidth - 44).clamp(1.0, 99999.0);
                  final frac = ((e.localPosition.dx - 32) / usable).clamp(0.0, 1.0);
                  setState(() {
                    _hoveredIndex = (frac * (widget.series.length - 1)).round();
                  });
                },
                onExit: (_) => setState(() => _hoveredIndex = null),
                child: CustomPaint(
                  painter: _PmcPainter(
                    palette: context.sigma,
                    series: widget.series,
                    hoveredIndex: _hoveredIndex,
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _PmcPainter extends CustomPainter {
  final SigmaPalette palette;
  _PmcPainter({
    required this.palette,
    required this.series,
    required this.hoveredIndex,
  });

  final List<PmcPoint> series;
  final int? hoveredIndex;

  @override
  void paint(Canvas canvas, Size size) {
    if (series.length < 2) return;
    const leftPad = 32.0;
    const rightPad = 12.0;
    const topPad = 12.0;
    const bottomPad = 24.0;
    final chartW = size.width - leftPad - rightPad;
    final chartH = size.height - topPad - bottomPad;

    final allVals = <double>[
      ...series.map((p) => p.ctl),
      ...series.map((p) => p.atl),
      ...series.map((p) => p.tsb),
      0,
    ];
    final minV = allVals.reduce(math.min) - 5;
    final maxV = allVals.reduce(math.max) + 5;
    final span = math.max(1.0, maxV - minV);

    double yFor(double v) => topPad + chartH - ((v - minV) / span) * chartH;

    // Zero baseline for Form (TSB)
    final zeroY = yFor(0);
    canvas.drawLine(
      Offset(leftPad, zeroY),
      Offset(size.width - rightPad, zeroY),
      Paint()
        ..color = palette.hairlineBorderStrong
        ..strokeWidth = 1,
    );

    void drawLineSeries(double Function(PmcPoint p) pick, Color color, double width) {
      final path = Path();
      for (int i = 0; i < series.length; i++) {
        final x = leftPad + (i / (series.length - 1)) * chartW;
        final y = yFor(pick(series[i]));
        if (i == 0) {
          path.moveTo(x, y);
        } else {
          path.lineTo(x, y);
        }
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = width
          ..strokeJoin = StrokeJoin.round,
      );
    }

    drawLineSeries((p) => p.tsb, palette.accentForest.withValues(alpha: 0.7), 1.6);
    drawLineSeries((p) => p.atl, palette.zone5, 1.8);
    drawLineSeries((p) => p.ctl, palette.zone2, 2.2);

    if (hoveredIndex != null && hoveredIndex! < series.length) {
      final x = leftPad + (hoveredIndex! / (series.length - 1)) * chartW;
      canvas.drawLine(
        Offset(x, topPad),
        Offset(x, topPad + chartH),
        Paint()
          ..color = palette.textPrimary.withValues(alpha: 0.4)
          ..strokeWidth = 1,
      );
    }

    _drawText(canvas, '${maxV.round()}', Offset(4, topPad - 6), palette.caption);
    _drawText(canvas, '0', Offset(12, zeroY - 6), palette.caption);
    _drawText(
      canvas,
      SigmaFormatters.shortMonthDay(series.first.date),
      Offset(leftPad, size.height - 14),
      palette.caption,
    );
    _drawText(
      canvas,
      SigmaFormatters.shortMonthDay(series.last.date),
      Offset(size.width - rightPad, size.height - 14),
      palette.caption,
      alignRight: true,
    );
  }

  @override
  bool shouldRepaint(covariant _PmcPainter oldDelegate) =>
      oldDelegate.palette != palette ||
      oldDelegate.series != series || oldDelegate.hoveredIndex != hoveredIndex;
}

// ============================================================================
// 5. Capability Curves Chart (Power / HR / Pace · 42d / 90d / 1y)
// ============================================================================

class CapabilityCurveChart extends StatelessWidget {
  const CapabilityCurveChart({
    super.key,
    required this.primaryCurve,
    required this.baselineCurve,
    required this.unit,
    required this.accentColor,
    this.invertY = false,
  });

  final List<CurvePoint> primaryCurve;
  final List<CurvePoint> baselineCurve;
  final String unit;
  final Color accentColor;
  final bool invertY;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 185,
      width: double.infinity,
      child: CustomPaint(
        painter: _CapabilityCurvePainter(
          palette: context.sigma,
          primary: primaryCurve,
          baseline: baselineCurve,
          accentColor: accentColor,
          invertY: invertY,
        ),
      ),
    );
  }
}

class _CapabilityCurvePainter extends CustomPainter {
  final SigmaPalette palette;
  _CapabilityCurvePainter({
    required this.palette,
    required this.primary,
    required this.baseline,
    required this.accentColor,
    required this.invertY,
  });

  final List<CurvePoint> primary;
  final List<CurvePoint> baseline;
  final Color accentColor;
  final bool invertY;

  @override
  void paint(Canvas canvas, Size size) {
    if (primary.length < 2) return;
    const leftPad = 36.0;
    const rightPad = 16.0;
    const topPad = 14.0;
    const bottomPad = 24.0;
    final chartW = size.width - leftPad - rightPad;
    final chartH = size.height - topPad - bottomPad;

    final all = <double>[
      ...primary.map((p) => p.value),
      ...baseline.map((p) => p.value),
    ];
    final minV = all.reduce(math.min) * 0.94;
    final maxV = all.reduce(math.max) * 1.04;
    final span = math.max(1.0, maxV - minV);

    double yFor(double v) {
      double norm = (v - minV) / span;
      if (invertY) norm = 1.0 - norm;
      return topPad + chartH - norm * chartH;
    }

    for (int i = 0; i <= 3; i++) {
      final y = topPad + chartH * i / 3;
      canvas.drawLine(
        Offset(leftPad, y),
        Offset(size.width - rightPad, y),
        Paint()..color = palette.hairlineBorder,
      );
    }

    void drawCurve(List<CurvePoint> pts, Color color, double width, bool dots) {
      final path = Path();
      for (int i = 0; i < pts.length; i++) {
        final x = leftPad + (i / (pts.length - 1)) * chartW;
        final y = yFor(pts[i].value);
        if (i == 0) {
          path.moveTo(x, y);
        } else {
          path.lineTo(x, y);
        }
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = width
          ..strokeJoin = StrokeJoin.round,
      );
      if (dots) {
        for (int i = 0; i < pts.length; i++) {
          final x = leftPad + (i / (pts.length - 1)) * chartW;
          final y = yFor(pts[i].value);
          canvas.drawCircle(Offset(x, y), 3.6, Paint()..color = color);
          _drawText(
            canvas,
            pts[i].label,
            Offset(x, size.height - 14),
            palette.caption,
            alignCenter: true,
          );
        }
      }
    }

    if (baseline.length >= 2) {
      drawCurve(baseline, palette.textMuted, 1.5, false);
    }
    drawCurve(primary, accentColor, 2.3, true);

    _drawText(
      canvas,
      '${(invertY ? minV : maxV).round()}',
      Offset(2, topPad - 6),
      palette.caption,
    );
    _drawText(
      canvas,
      '${(invertY ? maxV : minV).round()}',
      Offset(2, topPad + chartH - 6),
      palette.caption,
    );
  }

  @override
  bool shouldRepaint(covariant _CapabilityCurvePainter oldDelegate) =>
      oldDelegate.palette != palette ||
      oldDelegate.primary != primary ||
      oldDelegate.baseline != baseline ||
      oldDelegate.accentColor != accentColor;
}

void _drawText(
  Canvas canvas,
  String text,
  Offset offset,
  TextStyle style, {
  bool alignCenter = false,
  bool alignRight = false,
}) {
  final painter = TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: TextDirection.ltr,
  )..layout();
  double dx = offset.dx;
  if (alignCenter) dx -= painter.width / 2;
  if (alignRight) dx -= painter.width;
  painter.paint(canvas, Offset(dx, offset.dy));
}
