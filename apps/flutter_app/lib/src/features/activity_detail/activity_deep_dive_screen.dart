import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../models/enums.dart';
import '../../state/app_controller.dart';
import '../../theme/sigma_colors.dart';
import '../../theme/sigma_theme.dart';
import '../../theme/sigma_typography.dart';
import '../../utils/formatters.dart';
import '../../widgets/rw_editors.dart';
import '../../widgets/sigma_card.dart';
import '../../widgets/sigma_charts.dart';

/// Section 2.3 B: Activity Deep-Dive & Edit (`GET /api/v1/activities/{id}` + `/streams`).
class ActivityDeepDiveScreen extends StatefulWidget {
  const ActivityDeepDiveScreen({super.key, required this.controller});

  final AppController controller;

  @override
  State<ActivityDeepDiveScreen> createState() => _ActivityDeepDiveScreenState();
}

class _ActivityDeepDiveScreenState extends State<ActivityDeepDiveScreen> {
  final Set<StreamMetric> _enabledMetrics = <StreamMetric>{
    StreamMetric.power,
    StreamMetric.heartRate,
    StreamMetric.pace,
    StreamMetric.altitude,
  };

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.controller;
    final detail = ctrl.activeActivityDetail;

    if (ctrl.isLoadingActivityDetail || detail == null) {
      return const Center(child: CircularProgressIndicator());
    }

    final act = detail.summary;
    final totalZoneSecs = detail.hrZones.values.fold<int>(
      0,
      (sum, v) => sum + v,
    );

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
      children: <Widget>[
        // Header with Actions
        Wrap(
          spacing: 10,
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
                  tooltip: '返回',
                ),
                const SizedBox(width: 4),
                Icon(act.sport.icon, color: context.sigma.tone(act.primaryZone.color), size: 22),
                const SizedBox(width: 10),
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(act.title, style: context.sigma.pageTitle),
                      Text(
                        '${act.date} · ${act.sport.labelZh}${act.zoneSeconds.isEmpty ? '' : ' · 主区间 ${act.primaryZone.code}'}',
                        style: context.sigma.caption,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: <Widget>[
                if (!ctrl.isDevMode)
                  OutlinedButton.icon(
                    onPressed: () async {
                      final uri = Uri.parse(act.externalUrl);
                      if (await launchUrl(
                            uri,
                            mode: LaunchMode.externalApplication,
                          ) ||
                          !context.mounted) {
                        return;
                      }
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('无法打开 Intervals.icu 链接。')),
                      );
                    },
                    icon: const Icon(Icons.open_in_new_rounded, size: 15),
                    label: const Text('在 Intervals.icu 打开 ↗'),
                  ),
                OutlinedButton.icon(
                  onPressed: () async {
                    final patch = await showActivityEditModal(
                      context,
                      activity: act,
                      isDevMode: ctrl.isDevMode,
                    );
                    if (patch != null) {
                      await ctrl.updateActivity(act.id, patch);
                    }
                  },
                  icon: const Icon(Icons.edit_outlined, size: 15),
                  label: const Text('编辑复盘 / RPE'),
                ),
                if (ctrl.supportsAiCoach)
                  Tooltip(
                    message:
                        'AI 单次复盘：${act.title} · ${act.date} · ${act.sport.labelZh}',
                    child: FilledButton.icon(
                      onPressed: () => ctrl.requestAiActivityReview(act),
                      icon: const Icon(Icons.auto_awesome_rounded, size: 15),
                      label: const Text('复盘此活动'),
                    ),
                  ),
              ],
            ),
          ],
        ),
        const SizedBox(height: SigmaSpacing.sectionGap),

        // 1. Hero Metrics Strip
        SigmaCard(
          child: Wrap(
            spacing: 28,
            runSpacing: 16,
            children: <Widget>[
              SigmaMetricTile(
                label: 'DURATION',
                value: SigmaFormatters.duration(act.durationSeconds),
                hero: true,
              ),
              SigmaMetricTile(
                label: 'DISTANCE',
                value: SigmaFormatters.distance(act.distanceKm),
                hero: true,
              ),
              if (act.avgPowerW != null)
                SigmaMetricTile(
                  label: 'AVG POWER',
                  value: '${act.avgPowerW} W',
                  valueColor: context.sigma.chartPower,
                  hero: true,
                )
              else if (act.avgPaceSecPerKm != null)
                SigmaMetricTile(
                  label: 'AVG PACE',
                  value: SigmaFormatters.pace(act.avgPaceSecPerKm),
                  valueColor: context.sigma.chartPace,
                  hero: true,
                ),
              SigmaMetricTile(
                label: 'AVG HR',
                value: act.avgHr != null ? '${act.avgHr} bpm' : '--',
                valueColor: context.sigma.chartHeartRate,
                hero: true,
              ),
              SigmaMetricTile(
                label: 'TSS',
                value: '${act.trainingLoad}',
                valueColor: context.sigma.accentAcid,
                hero: true,
              ),
              if (act.caloriesKcal != null)
                SigmaMetricTile(
                  label: '总热量',
                  value: SigmaFormatters.wholeMetric(act.caloriesKcal, 'kcal'),
                ),
              if (act.elevationGainM != null)
                SigmaMetricTile(
                  label: '累计爬升',
                  value: SigmaFormatters.wholeMetric(act.elevationGainM, 'm'),
                ),
              SigmaMetricTile(
                label: 'DECOUPLING',
                value: act.decouplingPct != null
                    ? '${act.decouplingPct!.toStringAsFixed(1)}%'
                    : '--',
                valueColor: (act.decouplingPct ?? 0) > 5.0
                    ? context.sigma.statusFatigue
                    : context.sigma.accentForest,
                hero: true,
              ),
            ],
          ),
        ),
        const SizedBox(height: SigmaSpacing.sectionGap),

        // 2. Synchronized Stream Chart
        SigmaCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: <Widget>[
                  Text('联动曲线分析', style: context.sigma.sectionTitle),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: StreamMetric.values.map((m) {
                      final active = _enabledMetrics.contains(m);
                      return FilterChip(
                        label: Text(m.label),
                        selected: active,
                        selectedColor: context.sigma.tone(m.color).withValues(alpha: 0.22),
                        checkmarkColor: context.sigma.tone(m.color),
                        labelStyle: context.sigma.caption.copyWith(
                          color: active ? context.sigma.tone(m.color) : context.sigma.textSecondary,
                          fontWeight: FontWeight.w600,
                        ),
                        onSelected: (selected) {
                          setState(() {
                            if (selected) {
                              _enabledMetrics.add(m);
                            } else if (_enabledMetrics.length > 1) {
                              _enabledMetrics.remove(m);
                            }
                          });
                        },
                      );
                    }).toList(),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              SynchronizedStreamChart(
                streams: detail.streams,
                enabledMetrics: _enabledMetrics,
              ),
            ],
          ),
        ),
        const SizedBox(height: SigmaSpacing.sectionGap),

        // 3. Zone Distribution + Intervals Split Table
        LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth >= 860;
            final zonesWidget = SigmaCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text('区间分布 (Z1–Z7)', style: context.sigma.sectionTitle),
                  const SizedBox(height: 12),
                  SigmaZoneDistributionBar(
                    zones: detail.hrZones,
                    height: 10,
                    showLegend: true,
                  ),
                  const SizedBox(height: 14),
                  ...IntensityZone.values.map((z) {
                    final secs = detail.hrZones[z] ?? 0;
                    if (secs <= 0) return const SizedBox.shrink();
                    final ratio = totalZoneSecs > 0
                        ? secs / totalZoneSecs
                        : 0.0;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        children: <Widget>[
                          SizedBox(
                            width: 78,
                            child: Text(
                              '${z.code} ${z.labelZh}',
                              style: context.sigma.caption,
                            ),
                          ),
                          Expanded(
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(4),
                              child: LinearProgressIndicator(
                                value: ratio,
                                minHeight: 8,
                                backgroundColor: context.sigma.surfaceSecondary,
                                valueColor: AlwaysStoppedAnimation<Color>(
                                  context.sigma.tone(z.color),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Text(
                            SigmaFormatters.duration(secs, compact: true),
                            style: context.sigma.tableNumber,
                          ),
                        ],
                      ),
                    );
                  }),
                ],
              ),
            );

            final prefersPace =
                act.sport == SportType.running ||
                act.sport == SportType.swimming;
            final fitSplits = detail.fitSplits;
            final intervalsWidget = SigmaCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text('分段 / 间歇明细表', style: context.sigma.sectionTitle),
                  if (fitSplits != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      '原始 FIT · ${fitSplits.laps.length} 圈'
                      '${fitSplits.elapsedSeconds == null ? '' : ' · 经过 ${SigmaFormatters.durationMmSs(fitSplits.elapsedSeconds!.round())}'}'
                      '${fitSplits.timerSeconds == null ? '' : ' · 计时 ${SigmaFormatters.durationMmSs(fitSplits.timerSeconds!.round())}'}',
                      style: context.sigma.caption,
                    ),
                  ] else if (!ctrl.isDevMode &&
                      detail.intervals.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text('Intervals.icu 分段', style: context.sigma.caption),
                  ],
                  const SizedBox(height: 12),
                  if (detail.intervals.isEmpty)
                    Text('目前没有可用的分段数据。', style: context.sigma.caption)
                  else
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: DataTable(
                        headingRowHeight: 34,
                        dataRowMinHeight: 38,
                        dataRowMaxHeight: 42,
                        horizontalMargin: 8,
                        columnSpacing: 18,
                        columns: <DataColumn>[
                          DataColumn(
                            label: Text('#', style: context.sigma.microLabel),
                          ),
                          DataColumn(
                            label: Text(
                              '分段',
                              style: context.sigma.microLabel,
                            ),
                          ),
                          DataColumn(
                            label: Text(
                              fitSplits == null ? '用时' : '计时用时',
                              style: context.sigma.microLabel,
                            ),
                          ),
                          DataColumn(
                            label: Text(
                              '距离',
                              style: context.sigma.microLabel,
                            ),
                          ),
                          DataColumn(
                            label: Text(
                              prefersPace ? '配速' : '功率 / 配速',
                              style: context.sigma.microLabel,
                            ),
                          ),
                          DataColumn(
                            label: Text(
                              '心率',
                              style: context.sigma.microLabel,
                            ),
                          ),
                          DataColumn(
                            label: Text(
                              fitSplits == null ? '区间' : '组前停表',
                              style: context.sigma.microLabel,
                            ),
                          ),
                        ],
                        rows: detail.intervals.map((iv) {
                          final effort = !prefersPace && iv.avgPowerW != null
                              ? '${iv.avgPowerW} W'
                              : SigmaFormatters.pace(iv.avgPaceSecPerKm);
                          return DataRow(
                            cells: <DataCell>[
                              DataCell(
                                Text(
                                  '${iv.index}',
                                  style: context.sigma.tableNumber,
                                ),
                              ),
                              DataCell(
                                Text(
                                  iv.label,
                                  style: context.sigma.compactMetric,
                                ),
                              ),
                              DataCell(
                                Text(
                                  fitSplits == null
                                      ? SigmaFormatters.durationMmSs(
                                          iv.durationSeconds,
                                        )
                                      : SigmaFormatters.timerDuration(
                                          iv.timerSeconds,
                                        ),
                                  style: context.sigma.tableNumber,
                                ),
                              ),
                              DataCell(
                                Text(
                                  SigmaFormatters.wholeMetric(
                                    iv.distanceMeters,
                                    'm',
                                  ),
                                  style: context.sigma.tableNumber,
                                ),
                              ),
                              DataCell(
                                Text(
                                  effort,
                                  style: context.sigma.tableNumber,
                                ),
                              ),
                              DataCell(
                                Text(
                                  iv.avgHr != null ? '${iv.avgHr} bpm' : '--',
                                  style: context.sigma.tableNumber,
                                ),
                              ),
                              DataCell(
                                fitSplits != null
                                    ? Text(
                                        iv.pauseBeforeSeconds == null
                                            ? '—'
                                            : SigmaFormatters.durationMmSs(
                                                iv.pauseBeforeSeconds!,
                                              ),
                                        style: context.sigma.tableNumber,
                                      )
                                    : switch (iv.zone) {
                                        final zone? => SigmaPill(
                                          label: zone.code,
                                          color: context.sigma.tone(zone.color),
                                        ),
                                        null => const Text('—'),
                                      },
                              ),
                            ],
                          );
                        }).toList(),
                      ),
                    ),
                ],
              ),
            );

            if (wide) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Expanded(flex: 4, child: zonesWidget),
                  const SizedBox(width: 16),
                  Expanded(flex: 6, child: intervalsWidget),
                ],
              );
            }
            return Column(
              children: <Widget>[
                zonesWidget,
                const SizedBox(height: 16),
                intervalsWidget,
              ],
            );
          },
        ),
        const SizedBox(height: SigmaSpacing.sectionGap),

        // 4. Subjective Feedback & Notes Card
        SigmaCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: <Widget>[
                  Text('训练复盘笔记 & 主观反馈', style: context.sigma.sectionTitle),
                  if (act.rpe != null)
                    SigmaPill(
                      label: 'RPE ${act.rpe}/10',
                      color: context.sigma.accentAcid,
                    ),
                  if (act.feel != null)
                    SigmaPill(
                      label: 'FEEL ${act.feel}/5',
                      color: context.sigma.accentForest,
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                act.notes.isEmpty ? '暂无复盘笔记，点击上方「编辑复盘」或让 AI 写回摘要。' : act.notes,
                style: context.sigma.body,
              ),
              if (act.tags.isNotEmpty) ...<Widget>[
                const SizedBox(height: 12),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: act.tags
                      .map((t) => SigmaPill(label: '#$t'))
                      .toList(),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
