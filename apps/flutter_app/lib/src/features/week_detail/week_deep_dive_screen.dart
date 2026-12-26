import 'package:material_ui/material_ui.dart';

import '../../models/enums.dart';
import '../../models/week_summary.dart';
import '../../state/app_controller.dart';
import '../../theme/sigma_colors.dart';
import '../../theme/sigma_theme.dart';
import '../../theme/sigma_typography.dart';
import '../../utils/formatters.dart';
import '../../widgets/sigma_card.dart';
import '../../widgets/sigma_charts.dart';

/// Section 2.3 A: Single-Week Deep-Dive (`GET /api/v1/weeks/{week_start}?compare_baseline_weeks=4`).
class WeekDeepDiveScreen extends StatefulWidget {
  const WeekDeepDiveScreen({super.key, required this.controller});

  final AppController controller;

  @override
  State<WeekDeepDiveScreen> createState() => _WeekDeepDiveScreenState();
}

class _WeekDeepDiveScreenState extends State<WeekDeepDiveScreen> {
  ZoneMetricView _zoneView = ZoneMetricView.heartRate;
  bool _showRestingHr = false;

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.controller;
    final deepDive = ctrl.activeWeekDeepDive;

    if (ctrl.isLoadingWeekDeepDive || deepDive == null) {
      return const Center(child: CircularProgressIndicator());
    }

    final week = deepDive.week;
    final activeZones = deepDive.zonesFor(_zoneView);
    final totalZoneSecs = activeZones.values.fold<int>(0, (s, v) => s + v);
    final lowSecs =
        (activeZones[IntensityZone.z1] ?? 0) +
        (activeZones[IntensityZone.z2] ?? 0);
    final highSecs =
        (activeZones[IntensityZone.z4] ?? 0) +
        (activeZones[IntensityZone.z5] ?? 0) +
        (activeZones[IntensityZone.z6] ?? 0) +
        (activeZones[IntensityZone.z7] ?? 0);
    final lowPct = totalZoneSecs > 0 ? (lowSecs / totalZoneSecs) * 100 : 0.0;
    final highPct = totalZoneSecs > 0 ? (highSecs / totalZoneSecs) * 100 : 0.0;

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
      children: <Widget>[
        // Header Bar
        Wrap(
          spacing: 12,
          runSpacing: 8,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: <Widget>[
            Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                IconButton(
                  onPressed: ctrl.closeDeepDive,
                  icon: const Icon(Icons.arrow_back_rounded),
                  tooltip: '返回周看板',
                ),
                const SizedBox(width: 4),
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        '${week.weekCode} 单周深度分析',
                        style: context.sigma.pageTitle,
                      ),
                      Text(
                        '${week.weekStart} ~ ${week.weekEnd} · 对比上周 & 近 4 周基线',
                        style: context.sigma.caption,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (ctrl.supportsAiCoach)
              FilledButton.icon(
                onPressed: () => ctrl.requestAiWeekReview(week),
                icon: const Icon(Icons.auto_awesome_rounded, size: 16),
                label: const Text('生成本周 AI 深度复盘'),
              ),
          ],
        ),
        const SizedBox(height: SigmaSpacing.sectionGap),

        // 1. Period-over-Period Comparison Card
        SigmaCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                '环比与基线对比 (本周 vs 上周 vs 近 4 周均值)',
                style: context.sigma.sectionTitle,
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 16,
                runSpacing: 16,
                children: <Widget>[
                  _DeltaMetricBox(
                    label: '总时长 DURATION',
                    value: SigmaFormatters.duration(week.totalDurationSeconds),
                    delta: deepDive.durationDelta,
                    baselineLabel:
                        '4周均 ${deepDive.durationDelta.baseline4wValue.toStringAsFixed(1)}h',
                  ),
                  _DeltaMetricBox(
                    label: '实际 TSS',
                    value: '${week.actualLoad} TSS',
                    delta: deepDive.loadDelta,
                    baselineLabel:
                        '4周均 ${deepDive.loadDelta.baseline4wValue.round()}',
                  ),
                  _DeltaMetricBox(
                    label: '高强度占比 Z4+',
                    value: '${week.highIntensityPct.toStringAsFixed(1)}%',
                    delta: deepDive.highIntensityDelta,
                    baselineLabel:
                        '4周均 ${deepDive.highIntensityDelta.baseline4wValue.toStringAsFixed(1)}%',
                  ),
                  if (week.hasHrvData)
                    _DeltaMetricBox(
                      label: '平均 HRV',
                      value: '${week.avgHrvMs.round()} ms',
                      delta: deepDive.hrvDelta,
                      baselineLabel:
                          '4周均 ${deepDive.hrvDelta.baseline4wValue.round()} ms',
                    ),
                  if (week.hasSleepData)
                    _DeltaMetricBox(
                      label: '平均睡眠 SLEEP',
                      value: '${week.avgSleepHours.toStringAsFixed(1)} h',
                      delta: deepDive.sleepDelta,
                      baselineLabel:
                          '4周均 ${deepDive.sleepDelta.baseline4wValue.toStringAsFixed(1)} h',
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: SigmaSpacing.sectionGap),

        // 2. Load vs Recovery Dual-Axis Chart
        SigmaCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          '负荷 vs 恢复叠加图',
                          style: context.sigma.sectionTitle,
                        ),
                        Text(
                          '柱状 = 每日 Training Load · 折线 = 每日 HRV / 静息心率',
                          style: context.sigma.caption,
                        ),
                      ],
                    ),
                  ),
                  SegmentedButton<bool>(
                    segments: const <ButtonSegment<bool>>[
                      ButtonSegment<bool>(value: false, label: Text('HRV')),
                      ButtonSegment<bool>(value: true, label: Text('静息心率')),
                    ],
                    selected: <bool>{_showRestingHr},
                    onSelectionChanged: (s) =>
                        setState(() => _showRestingHr = s.first),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              LoadVsRecoveryChart(
                points: deepDive.dailySeries,
                showRestingHr: _showRestingHr,
              ),
            ],
          ),
        ),
        const SizedBox(height: SigmaSpacing.sectionGap),

        // 3. Intensity Zone Breakdown + Sport Breakdown
        LayoutBuilder(
          builder: (context, constraints) {
            final sideBySide = constraints.maxWidth >= 820;
            final zoneCard = _buildZoneCard(
              activeZones,
              totalZoneSecs,
              lowPct,
              highPct,
            );
            final sportCard = _buildSportCard(deepDive.sportBreakdown);

            if (sideBySide) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Expanded(flex: 6, child: zoneCard),
                  const SizedBox(width: 16),
                  Expanded(flex: 4, child: sportCard),
                ],
              );
            }
            return Column(
              children: <Widget>[
                zoneCard,
                const SizedBox(height: 16),
                sportCard,
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _buildZoneCard(
    Map<IntensityZone, int> zones,
    int totalSecs,
    double lowPct,
    double highPct,
  ) {
    return SigmaCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Wrap(
            spacing: 10,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              Text('强度区间拆解 (Z1–Z7)', style: context.sigma.sectionTitle),
              SegmentedButton<ZoneMetricView>(
                segments: ZoneMetricView.values
                    .map(
                      (v) => ButtonSegment<ZoneMetricView>(
                        value: v,
                        label: Text(v.labelZh),
                      ),
                    )
                    .toList(),
                selected: <ZoneMetricView>{_zoneView},
                onSelectionChanged: (s) => setState(() => _zoneView = s.first),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // 80/20 Polarized Reference Bar
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: context.sigma.surfaceSecondary,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: context.sigma.hairlineBorder),
            ),
            child: Wrap(
              spacing: 12,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: <Widget>[
                Text('极化比例', style: context.sigma.microLabel),
                Text(
                  '低强度 ${lowPct.toStringAsFixed(0)}% / 高强度 ${highPct.toStringAsFixed(0)}%',
                  style: context.sigma.compactMetric.copyWith(
                    color: context.sigma.accentForest,
                  ),
                ),
                Text(
                  '80/20 参考线',
                  style: context.sigma.caption.copyWith(
                    color: context.sigma.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          ...IntensityZone.values.map((z) {
            final secs = zones[z] ?? 0;
            final ratio = totalSecs > 0 ? secs / totalSecs : 0.0;
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                children: <Widget>[
                  SizedBox(
                    width: 82,
                    child: Text(
                      '${z.code} ${z.labelZh}',
                      style: context.sigma.caption.copyWith(
                        color: context.sigma.textSecondary,
                      ),
                    ),
                  ),
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(5),
                      child: LinearProgressIndicator(
                        value: ratio,
                        minHeight: 10,
                        backgroundColor: context.sigma.surfaceSecondary,
                        valueColor: AlwaysStoppedAnimation<Color>(context.sigma.tone(z.color)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  SizedBox(
                    width: 52,
                    child: Text(
                      SigmaFormatters.duration(secs, compact: true),
                      textAlign: TextAlign.right,
                      style: context.sigma.tableNumber,
                    ),
                  ),
                  SizedBox(
                    width: 40,
                    child: Text(
                      '${(ratio * 100).round()}%',
                      textAlign: TextAlign.right,
                      style: context.sigma.caption,
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildSportCard(List<SportBreakdownEntry> breakdown) {
    final totalLoad = breakdown.fold<int>(0, (s, e) => s + e.load);
    return SigmaCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text('分运动项目拆解', style: context.sigma.sectionTitle),
          const SizedBox(height: 14),
          ...breakdown.map((item) {
            final share = totalLoad > 0 ? (item.load / totalLoad) : 0.0;
            return Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Icon(
                        item.sport.icon,
                        size: 16,
                        color: context.sigma.accentAcid,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        item.sport.labelZh,
                        style: context.sigma.compactMetric,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '${item.sessionCount}次',
                        style: context.sigma.caption,
                      ),
                      const Spacer(),
                      Text(
                        '${SigmaFormatters.duration(item.durationSeconds)} · L:${item.load}',
                        style: context.sigma.tableNumber,
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: share,
                      minHeight: 6,
                      backgroundColor: context.sigma.surfaceSecondary,
                      valueColor: AlwaysStoppedAnimation<Color>(
                        context.sigma.accentForest,
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: <Widget>[
                      Text(
                        item.distanceKm > 0
                            ? SigmaFormatters.distance(item.distanceKm)
                            : '非里程项目',
                        style: context.sigma.caption,
                      ),
                      const Spacer(),
                      Text(
                        '负荷占比 ${(share * 100).round()}%',
                        style: context.sigma.caption,
                      ),
                    ],
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }
}

class _DeltaMetricBox extends StatelessWidget {
  const _DeltaMetricBox({
    required this.label,
    required this.value,
    required this.delta,
    required this.baselineLabel,
  });

  final String label;
  final String value;
  final MetricBaselineDelta delta;
  final String baselineLabel;

  @override
  Widget build(BuildContext context) {
    final vsPrev = delta.vsPrevPct;
    final positive = vsPrev >= 0;
    final arrowColor = positive
        ? context.sigma.accentForest
        : context.sigma.statusFatigue;

    return Container(
      width: 170,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: context.sigma.surfaceSecondary,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: context.sigma.hairlineBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(label, style: context.sigma.microLabel),
          const SizedBox(height: 6),
          Text(value, style: context.sigma.cardMetric.copyWith(fontSize: 22)),
          const SizedBox(height: 6),
          Row(
            children: <Widget>[
              Icon(
                positive
                    ? Icons.arrow_upward_rounded
                    : Icons.arrow_downward_rounded,
                size: 13,
                color: arrowColor,
              ),
              const SizedBox(width: 2),
              Text(
                '较上周 ${SigmaFormatters.signedPercent(vsPrev)}',
                style: context.sigma.caption.copyWith(color: arrowColor),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(baselineLabel, style: context.sigma.caption),
        ],
      ),
    );
  }
}
