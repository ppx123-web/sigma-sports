import 'package:material_ui/material_ui.dart';

import '../../models/enums.dart';
import '../../state/app_controller.dart';
import '../../theme/sigma_colors.dart';
import '../../theme/sigma_theme.dart';
import '../../theme/sigma_typography.dart';
import '../../utils/formatters.dart';
import '../../widgets/sigma_card.dart';
import '../../widgets/sigma_charts.dart';

/// Section 2.3 C: Multi-Week Trends, PMC Fitness Management, and Capability Curves.
class TrendsScreen extends StatefulWidget {
  const TrendsScreen({super.key, required this.controller});

  final AppController controller;

  @override
  State<TrendsScreen> createState() => _TrendsScreenState();
}

class _TrendsScreenState extends State<TrendsScreen> {
  ZoneMetricView _curveMetric = ZoneMetricView.power;

  @override
  void initState() {
    super.initState();
    if (widget.controller.trendsData == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !widget.controller.isLoadingTrends) {
          widget.controller.loadTrends();
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.controller;
    final data = ctrl.trendsData;

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 32),
      children: <Widget>[
        Wrap(
          spacing: 12,
          runSpacing: 8,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: <Widget>[
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  '趋势与体能 (Trends & Fitness)',
                  style: context.sigma.pageTitle,
                ),
                Text(
                  '多周负荷堆叠 · PMC 体能管理曲线 · 42d/90d/1y 能力曲线',
                  style: context.sigma.caption,
                ),
              ],
            ),
            SegmentedButton<int>(
              segments: const <ButtonSegment<int>>[
                ButtonSegment<int>(value: 8, label: Text('8 周')),
                ButtonSegment<int>(value: 16, label: Text('16 周')),
                ButtonSegment<int>(value: 52, label: Text('52 周')),
              ],
              selected: <int>{ctrl.trendsWindowWeeks},
              onSelectionChanged: (s) => ctrl.loadTrends(windowWeeks: s.first),
            ),
          ],
        ),
        const SizedBox(height: SigmaSpacing.sectionGap),
        if (ctrl.trendsError case final message?)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Column(
              children: [
                Text(message),
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: ctrl.loadTrends,
                  child: const Text('重试'),
                ),
              ],
            ),
          ),
        if (ctrl.isLoadingTrends || data == null)
          if (ctrl.trendsError == null)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 64),
              child: Center(child: CircularProgressIndicator()),
            )
          else
            const SizedBox.shrink()
        else ...<Widget>[
          // 1. Multi-week stacked load
          SigmaCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: <Widget>[
                    Text(
                      '多周训练负荷堆叠 (${data.windowWeeks} 周)',
                      style: context.sigma.sectionTitle,
                    ),
                    Text('按 Z1–Z7 区间着色', style: context.sigma.caption),
                  ],
                ),
                const SizedBox(height: 12),
                MultiWeekStackedLoadChart(points: data.weeklyLoads),
              ],
            ),
          ),
          const SizedBox(height: SigmaSpacing.sectionGap),

          // 2. PMC Fitness Management Chart
          SigmaCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: <Widget>[
                    Text(
                      'PMC 体能管理图 (CTL / ATL / TSB)',
                      style: context.sigma.sectionTitle,
                    ),
                    Wrap(
                      spacing: 10,
                      children: <Widget>[
                        _LegendDot(label: 'CTL 体能', color: context.sigma.zone2),
                        _LegendDot(label: 'ATL 疲劳', color: context.sigma.zone5),
                        _LegendDot(
                          label: 'TSB 状态',
                          color: context.sigma.accentForest,
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                PmcFitnessChart(series: data.pmcSeries),
              ],
            ),
          ),
          const SizedBox(height: SigmaSpacing.sectionGap),

          // 3. Capability Curves (Power / HR / Pace · 42d / 90d / 1y)
          _buildCapabilityCurvesCard(ctrl, data.curvesByWindow),
        ],
      ],
    );
  }

  Widget _buildCapabilityCurvesCard(
    AppController ctrl,
    Map<int, dynamic> curvesByWindow,
  ) {
    final activeCurves =
        curvesByWindow[ctrl.curveWindowDays] ?? curvesByWindow[90];
    final yearCurves = curvesByWindow[365];
    if (activeCurves == null || yearCurves == null) {
      return const SizedBox.shrink();
    }

    final primary = switch (_curveMetric) {
      ZoneMetricView.power => activeCurves.powerCurve,
      ZoneMetricView.heartRate => activeCurves.hrCurve,
      ZoneMetricView.pace => activeCurves.paceCurve,
    };
    final baseline = switch (_curveMetric) {
      ZoneMetricView.power => yearCurves.powerCurve,
      ZoneMetricView.heartRate => yearCurves.hrCurve,
      ZoneMetricView.pace => yearCurves.paceCurve,
    };
    final accent = switch (_curveMetric) {
      ZoneMetricView.power => context.sigma.chartPower,
      ZoneMetricView.heartRate => context.sigma.chartHeartRate,
      ZoneMetricView.pace => context.sigma.chartPace,
    };
    final unit = switch (_curveMetric) {
      ZoneMetricView.power => 'W',
      ZoneMetricView.heartRate => 'bpm',
      ZoneMetricView.pace => '/km',
    };

    return SigmaCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Wrap(
            spacing: 12,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    '能力曲线 (Power / HR / Pace Curves)',
                    style: context.sigma.sectionTitle,
                  ),
                  Text(
                    '彩色实线 = 所选窗口最佳 · 灰线 = 1 年历史基准',
                    style: context.sigma.caption,
                  ),
                ],
              ),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: <Widget>[
                  SegmentedButton<ZoneMetricView>(
                    segments: const <ButtonSegment<ZoneMetricView>>[
                      ButtonSegment(
                        value: ZoneMetricView.power,
                        label: Text('功率'),
                      ),
                      ButtonSegment(
                        value: ZoneMetricView.heartRate,
                        label: Text('心率'),
                      ),
                      ButtonSegment(
                        value: ZoneMetricView.pace,
                        label: Text('配速'),
                      ),
                    ],
                    selected: <ZoneMetricView>{_curveMetric},
                    onSelectionChanged: (s) =>
                        setState(() => _curveMetric = s.first),
                  ),
                  SegmentedButton<int>(
                    segments: const <ButtonSegment<int>>[
                      ButtonSegment(value: 42, label: Text('42d')),
                      ButtonSegment(value: 90, label: Text('90d')),
                      ButtonSegment(value: 365, label: Text('1y')),
                    ],
                    selected: <int>{ctrl.curveWindowDays},
                    onSelectionChanged: (s) => ctrl.setCurveWindowDays(s.first),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),
          CapabilityCurveChart(
            primaryCurve: primary,
            baselineCurve: baseline,
            unit: unit,
            accentColor: accent,
            invertY: _curveMetric == ZoneMetricView.pace,
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 12,
            runSpacing: 8,
            children: List<Widget>.generate(primary.length, (i) {
              final pt = primary[i];
              final formatted = _curveMetric == ZoneMetricView.pace
                  ? SigmaFormatters.pace(pt.value.round())
                  : '${pt.value.round()} $unit';
              return Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: context.sigma.surfaceSecondary,
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(color: context.sigma.hairlineBorder),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(pt.label, style: context.sigma.caption),
                    Text(
                      formatted,
                      style: context.sigma.compactMetric.copyWith(
                        color: accent,
                      ),
                    ),
                  ],
                ),
              );
            }),
          ),
        ],
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(label, style: context.sigma.caption),
      ],
    );
  }
}
