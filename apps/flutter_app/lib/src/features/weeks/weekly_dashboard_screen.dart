import 'package:material_ui/material_ui.dart';

import '../../models/activity.dart';
import '../../models/calendar_event.dart';
import '../../models/enums.dart';
import '../../models/week_summary.dart';
import '../../state/app_controller.dart';
import '../../theme/sigma_colors.dart';
import '../../theme/sigma_theme.dart';
import '../../theme/sigma_typography.dart';
import '../../utils/formatters.dart';
import '../../widgets/rw_editors.dart';
import '../../widgets/sigma_card.dart';

/// Core default home view: Intervals.icu Weekly Dashboard reimagined in Sigma dark minimalism.
///
/// - Desktop: Left Summary Card + Right 7-day grid with vertical lazy pagination.
/// - Mobile (Android): Swipeable week switcher + Hero Summary Card + 7-day vertical stream.
class WeeklyDashboardScreen extends StatefulWidget {
  const WeeklyDashboardScreen({
    super.key,
    required this.controller,
    required this.isDesktopLayout,
  });

  final AppController controller;
  final bool isDesktopLayout;

  @override
  State<WeeklyDashboardScreen> createState() => _WeeklyDashboardScreenState();
}

class _WeeklyDashboardScreenState extends State<WeeklyDashboardScreen> {
  final ScrollController _desktopScrollCtrl = ScrollController();
  late final PageController _mobilePageCtrl;

  @override
  void initState() {
    super.initState();
    _mobilePageCtrl = PageController(
      initialPage: widget.controller.focusedWeekIndex,
    );
    _desktopScrollCtrl.addListener(_onDesktopScroll);
  }

  void _onDesktopScroll() {
    if (!_desktopScrollCtrl.hasClients) return;
    final pos = _desktopScrollCtrl.position;
    if (pos.pixels >= pos.maxScrollExtent - 240) {
      widget.controller.loadMoreHistoricalWeeks();
    }
  }

  @override
  void dispose() {
    _desktopScrollCtrl.removeListener(_onDesktopScroll);
    _desktopScrollCtrl.dispose();
    _mobilePageCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.controller;
    final weeks = ctrl.weeks;
    final focused = ctrl.focusedWeek;

    return Column(
      children: <Widget>[
        _TopWeekToolbar(
          controller: ctrl,
          focusedWeek: focused,
          isDesktopLayout: widget.isDesktopLayout,
          onMobilePageStep: (targetIdx) {
            if (_mobilePageCtrl.hasClients) {
              _mobilePageCtrl.animateToPage(
                targetIdx,
                duration: const Duration(milliseconds: 240),
                curve: Curves.easeOutCubic,
              );
            }
          },
        ),
        Divider(height: 1, color: context.sigma.hairlineBorder),
        Expanded(
          child: weeks.isEmpty
              ? _emptyWeeks(ctrl)
              : widget.isDesktopLayout
              ? _buildDesktopFeed(ctrl, weeks)
              : _buildMobilePager(ctrl, weeks),
        ),
      ],
    );
  }

  Widget _emptyWeeks(AppController controller) {
    if (!controller.productionMode ||
        controller.syncStatus == SyncStatus.syncing ||
        controller.syncStatus == SyncStatus.idle) {
      return const Center(child: CircularProgressIndicator());
    }
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(controller.syncBannerText, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: controller.triggerSync,
              child: const Text('重新同步'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDesktopFeed(AppController ctrl, List<WeekSummary> weeks) {
    return ListView.separated(
      controller: _desktopScrollCtrl,
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 32),
      itemCount: weeks.length + 1,
      separatorBuilder: (_, _) =>
          const SizedBox(height: SigmaSpacing.sectionGap),
      itemBuilder: (context, index) {
        if (index == weeks.length) {
          if (ctrl.isLoadingMoreWeeks) {
            return const SigmaWeekSkeleton();
          }
          if (!ctrl.hasMoreHistoricalWeeks) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text('已加载全部历史周数据', style: context.sigma.caption),
              ),
            );
          }
          return Center(
            child: OutlinedButton.icon(
              onPressed: ctrl.loadMoreHistoricalWeeks,
              icon: const Icon(Icons.history_rounded, size: 16),
              label: const Text('继续向下加载更早历史周 (Lazy Fetch)'),
            ),
          );
        }

        final week = weeks[index];
        final isFocused = index == ctrl.focusedWeekIndex;
        return _DesktopWeekRow(
          week: week,
          isFocused: isFocused,
          supportsAiCoach: ctrl.supportsAiCoach,
          onFocus: () => ctrl.setFocusedWeekIndex(index),
          onOpenDeepDive: () => ctrl.openWeekDeepDive(week.weekStart),
          onAiReview: () => ctrl.requestAiWeekReview(week),
          onOpenActivity: (act) => ctrl.openActivityDeepDive(act.id),
          onEditWellness: (day) => _openWellnessModal(context, ctrl, day),
          onAddEvent: (day) => _openEventModal(context, ctrl, day.date),
          onEditEvent: (ev) =>
              _openEventModal(context, ctrl, ev.date, existing: ev),
        );
      },
    );
  }

  Widget _buildMobilePager(AppController ctrl, List<WeekSummary> weeks) {
    return PageView.builder(
      controller: _mobilePageCtrl,
      reverse:
          true, // Swiping right goes to older week, left returns to newer week
      itemCount: weeks.length,
      onPageChanged: (idx) {
        ctrl.setFocusedWeekIndex(idx);
        if (idx >= weeks.length - 1) {
          ctrl.loadMoreHistoricalWeeks();
        }
      },
      itemBuilder: (context, index) {
        final week = weeks[index];
        if (ctrl.productionMode && week.isPlaceholder) {
          return Center(
            child: OutlinedButton(
              onPressed: () => ctrl.openWeekDeepDive(week.weekStart),
              child: const Text('加载该周数据'),
            ),
          );
        }
        return ListView(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
          children: <Widget>[
            _MobileWeekSummaryCard(
              week: week,
              onOpenDeepDive: () => ctrl.openWeekDeepDive(week.weekStart),
              onAiReview: ctrl.supportsAiCoach
                  ? () => ctrl.requestAiWeekReview(week)
                  : null,
            ),
            const SizedBox(height: 16),
            Row(
              children: <Widget>[
                Text('本周日程与记录', style: context.sigma.microLabel),
                const Spacer(),
                Text('左右滑动切换周 · 点击日期快捷录入', style: context.sigma.caption),
              ],
            ),
            const SizedBox(height: 10),
            ...List<Widget>.generate(week.days.length, (i) {
              final day = week.days[i];
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _MobileDayCard(
                  dayIndex: i,
                  day: day,
                  onOpenActivity: (act) => ctrl.openActivityDeepDive(act.id),
                  onEditWellness: () => _openWellnessModal(context, ctrl, day),
                  onAddEvent: () => _openEventModal(context, ctrl, day.date),
                  onEditEvent: (ev) =>
                      _openEventModal(context, ctrl, ev.date, existing: ev),
                ),
              );
            }),
          ],
        );
      },
    );
  }

  Future<void> _openWellnessModal(
    BuildContext context,
    AppController ctrl,
    DayCellData day,
  ) async {
    final result = await showWellnessEditorModal(
      context,
      date: day.date,
      existing: day.wellness,
      isDevMode: ctrl.isDevMode,
    );
    if (result != null) {
      await ctrl.saveWellness(day.date, result);
    }
  }

  Future<void> _openEventModal(
    BuildContext context,
    AppController ctrl,
    String date, {
    CalendarEvent? existing,
  }) async {
    final res = await showCalendarEventEditorModal(
      context,
      defaultDate: date,
      existing: existing,
      isDevMode: ctrl.isDevMode,
    );
    if (res == null) return;
    if (res.action == EventDialogAction.delete && existing != null) {
      await ctrl.deleteEvent(existing.id);
    } else if (res.action == EventDialogAction.save && res.event != null) {
      if (existing != null) {
        await ctrl.updateEvent(existing.id, res.event!);
      } else {
        await ctrl.createEvent(res.event!);
      }
    }
  }
}

class _TopWeekToolbar extends StatelessWidget {
  const _TopWeekToolbar({
    required this.controller,
    required this.focusedWeek,
    required this.isDesktopLayout,
    required this.onMobilePageStep,
  });

  final AppController controller;
  final WeekSummary? focusedWeek;
  final bool isDesktopLayout;
  final ValueChanged<int> onMobilePageStep;

  @override
  Widget build(BuildContext context) {
    final rangeText = focusedWeek == null
        ? '加载中…'
        : '${focusedWeek!.isoYear} W${focusedWeek!.isoWeek.toString().padLeft(2, '0')} '
              '(${SigmaFormatters.paddedMonthDay(focusedWeek!.weekStart)} - '
              '${SigmaFormatters.paddedMonthDay(focusedWeek!.weekEnd)})';

    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: isDesktopLayout ? 20 : 14,
        vertical: 12,
      ),
      child: Wrap(
        spacing: 12,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        alignment: WrapAlignment.spaceBetween,
        children: <Widget>[
          Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: context.sigma.accentAcidMuted,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '周看板',
                  style: context.sigma.compactMetric.copyWith(
                    color: context.sigma.accentAcid,
                    fontSize: 12,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Flexible(
                child: Text(
                  rangeText,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.sigma.pageTitle.copyWith(
                    fontSize: isDesktopLayout ? 17 : 14.5,
                    fontFeatures: SigmaTypography.tabular,
                  ),
                ),
              ),
            ],
          ),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              _NavChipButton(
                label: '< 上周',
                onTap: () async {
                  await controller.stepToPreviousWeek();
                  if (!isDesktopLayout) {
                    onMobilePageStep(controller.focusedWeekIndex);
                  }
                },
              ),
              _NavChipButton(
                label: '本周',
                active: controller.isFocusedOnCurrentWeek,
                onTap: () {
                  controller.jumpToCurrentWeek();
                  if (!isDesktopLayout) {
                    onMobilePageStep(controller.focusedWeekIndex);
                  }
                },
              ),
              _NavChipButton(
                label: '下周 >',
                enabled: controller.canStepToNextWeek,
                onTap: () async {
                  await controller.stepToNextWeek();
                  if (!isDesktopLayout) {
                    onMobilePageStep(controller.focusedWeekIndex);
                  }
                },
              ),
              SigmaSyncIndicator(
                status: controller.syncStatus,
                label: controller.syncBannerText,
                onRefresh: () => controller.triggerSync(mode: 'manual'),
              ),
              if (controller.supportsAiCoach)
                FilledButton.icon(
                  onPressed: controller.toggleAiSidebar,
                  icon: const Icon(Icons.auto_awesome_rounded, size: 15),
                  label: const Text('AI'),
                  style: FilledButton.styleFrom(
                    backgroundColor: controller.aiSidebarOpen
                        ? context.sigma.accentAcid
                        : context.sigma.surfaceSecondary,
                    foregroundColor: controller.aiSidebarOpen
                        ? context.sigma.onAccent
                        : context.sigma.accentAcid,
                    side: BorderSide(
                      color: controller.aiSidebarOpen
                          ? context.sigma.accentAcid
                          : context.sigma.accentAcid.withValues(alpha: 0.35),
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _NavChipButton extends StatelessWidget {
  const _NavChipButton({
    required this.label,
    required this.onTap,
    this.active = false,
    this.enabled = true,
  });

  final String label;
  final VoidCallback onTap;
  final bool active;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: enabled ? onTap : null,
      borderRadius: BorderRadius.circular(9),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: active
              ? context.sigma.surfaceElevated
              : context.sigma.surfacePrimary,
          borderRadius: BorderRadius.circular(9),
          border: Border.all(
            color: active
                ? context.sigma.hairlineBorderStrong
                : context.sigma.hairlineBorder,
          ),
        ),
        child: Text(
          label,
          style: context.sigma.compactMetric.copyWith(
            fontSize: 12,
            color: !enabled
                ? context.sigma.textMuted
                : (active ? context.sigma.accentAcid : context.sigma.textSecondary),
          ),
        ),
      ),
    );
  }
}

/// Desktop Row: Left Week Summary Card + Right 7-Day Grid (Mon..Sun).
class _DesktopWeekRow extends StatelessWidget {
  const _DesktopWeekRow({
    required this.week,
    required this.isFocused,
    required this.supportsAiCoach,
    required this.onFocus,
    required this.onOpenDeepDive,
    required this.onAiReview,
    required this.onOpenActivity,
    required this.onEditWellness,
    required this.onAddEvent,
    required this.onEditEvent,
  });

  final WeekSummary week;
  final bool isFocused;
  final bool supportsAiCoach;
  final VoidCallback onFocus;
  final VoidCallback onOpenDeepDive;
  final VoidCallback onAiReview;
  final ValueChanged<ActivitySummary> onOpenActivity;
  final ValueChanged<DayCellData> onEditWellness;
  final ValueChanged<DayCellData> onAddEvent;
  final ValueChanged<CalendarEvent> onEditEvent;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onFocus,
      behavior: HitTestBehavior.translucent,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final summaryWidth = (constraints.maxWidth * 0.255).clamp(
            250.0,
            295.0,
          );

          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              SizedBox(
                width: summaryWidth,
                child: _WeekSummaryCard(
                  week: week,
                  highlighted: isFocused,
                  supportsAiCoach: supportsAiCoach,
                  onOpenDeepDive: onOpenDeepDive,
                  onAiReview: onAiReview,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: SigmaCard(
                  padding: const EdgeInsets.all(10),
                  borderColor: isFocused
                      ? context.sigma.hairlineBorderStrong
                      : context.sigma.hairlineBorder,
                  child: Column(
                    children: <Widget>[
                      Row(
                        children: List<Widget>.generate(7, (i) {
                          return Expanded(
                            child: Padding(
                              padding: const EdgeInsets.only(bottom: 6),
                              child: Center(
                                child: Text(
                                  SigmaFormatters.weekdayShort(i),
                                  style: context.sigma.microLabel.copyWith(
                                    fontSize: 10.5,
                                  ),
                                ),
                              ),
                            ),
                          );
                        }),
                      ),
                      IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: List<Widget>.generate(week.days.length, (
                            i,
                          ) {
                            final day = week.days[i];
                            return Expanded(
                              child: Container(
                                margin: const EdgeInsets.symmetric(
                                  horizontal: 3,
                                ),
                                padding: const EdgeInsets.all(7),
                                decoration: BoxDecoration(
                                  color: context.sigma.surfaceSecondary
                                      .withValues(alpha: 0.55),
                                  borderRadius: BorderRadius.circular(11),
                                  border: Border.all(
                                    color: context.sigma.hairlineBorder,
                                  ),
                                ),
                                child: _DesktopDayColumn(
                                  day: day,
                                  onOpenActivity: onOpenActivity,
                                  onEditWellness: () => onEditWellness(day),
                                  onAddEvent: () => onAddEvent(day),
                                  onEditEvent: onEditEvent,
                                ),
                              ),
                            );
                          }),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _WeekSummaryCard extends StatelessWidget {
  const _WeekSummaryCard({
    required this.week,
    required this.highlighted,
    required this.supportsAiCoach,
    required this.onOpenDeepDive,
    required this.onAiReview,
  });

  final WeekSummary week;
  final bool highlighted;
  final bool supportsAiCoach;
  final VoidCallback onOpenDeepDive;
  final VoidCallback onAiReview;

  @override
  Widget build(BuildContext context) {
    final tsbColor = context.sigma.tsbColor(week.tsb);

    return SigmaCard(
      padding: const EdgeInsets.all(16),
      borderColor: highlighted
          ? context.sigma.accentAcid.withValues(alpha: 0.28)
          : context.sigma.hairlineBorder,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Text(
                week.weekCode,
                style: context.sigma.compactMetric.copyWith(
                  color: highlighted
                      ? context.sigma.accentAcid
                      : context.sigma.textSecondary,
                ),
              ),
              const Spacer(),
              Text(
                '${SigmaFormatters.shortMonthDay(week.weekStart)} - ${SigmaFormatters.shortMonthDay(week.weekEnd)}',
                style: context.sigma.caption,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: <Widget>[
              Expanded(
                child: SigmaMetricTile(
                  label: 'DURATION',
                  value: SigmaFormatters.duration(week.totalDurationSeconds),
                  hero: true,
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: <Widget>[
                  Text('DISTANCE', style: context.sigma.microLabel),
                  const SizedBox(height: 4),
                  Text(
                    SigmaFormatters.distance(week.totalDistanceKm),
                    style: context.sigma.cardMetric.copyWith(fontSize: 17),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: <Widget>[
              Text(
                week.plannedLoad > 0
                    ? 'TSS ${week.actualLoad} / ${week.plannedLoad}'
                    : 'TSS ${week.actualLoad}',
                style: context.sigma.compactMetric,
              ),
              const Spacer(),
              if (week.plannedLoad > 0)
                Text(
                  '${week.completionPct}%',
                  style: context.sigma.compactMetric.copyWith(
                    color: context.sigma.accentAcid,
                  ),
                ),
            ],
          ),
          if (week.plannedLoad > 0) const SizedBox(height: 6),
          if (week.plannedLoad > 0)
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: week.completionRatio.clamp(0.0, 1.0),
                minHeight: 6,
                backgroundColor: context.sigma.surfaceSecondary,
                valueColor: AlwaysStoppedAnimation<Color>(
                  context.sigma.accentAcid,
                ),
              ),
            ),
          const SizedBox(height: 14),
          _WeekVolumeMetrics(week: week, showDistance: false),
          const SizedBox(height: 14),
          Wrap(
            spacing: 12,
            runSpacing: 6,
            children: <Widget>[
              _MiniStat(label: 'CTL', value: week.ctl.toStringAsFixed(0)),
              _MiniStat(label: 'ATL', value: week.atl.toStringAsFixed(0)),
              _MiniStat(
                label: 'TSB',
                value: SigmaFormatters.signedNumber(week.tsb, decimals: 0),
                color: tsbColor,
              ),
              _MiniStat(
                label: 'Ramp',
                value: SigmaFormatters.signedNumber(week.rampRate),
              ),
              _MiniStat(
                label: 'HRV',
                value: '${week.avgHrvMs.round()}ms',
                color: context.sigma.zone2,
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text('区间分布 (Z1–Z7)', style: context.sigma.microLabel),
          const SizedBox(height: 6),
          SigmaZoneDistributionBar(zones: week.zoneDistribution, height: 8),
          const SizedBox(height: 14),
          Row(
            children: <Widget>[
              Expanded(
                child: OutlinedButton(
                  onPressed: onOpenDeepDive,
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 9,
                    ),
                  ),
                  child: const Text('深入分析本周 →'),
                ),
              ),
            ],
          ),
          if (supportsAiCoach) ...<Widget>[
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: TextButton.icon(
                onPressed: onAiReview,
                icon: Icon(
                  Icons.auto_awesome_rounded,
                  size: 14,
                  color: context.sigma.accentAcid,
                ),
                label: Text(
                  '让 AI 复盘本周',
                  style: context.sigma.compactMetric.copyWith(
                    color: context.sigma.accentAcid,
                    fontSize: 12,
                  ),
                ),
                style: TextButton.styleFrom(
                  backgroundColor: context.sigma.accentAcidMuted,
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({required this.label, required this.value, this.color});

  final String label;
  final String value;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text('$label ', style: context.sigma.caption),
        Text(
          value,
          style: context.sigma.compactMetric.copyWith(
            fontSize: 12,
            color: color ?? context.sigma.textPrimary,
          ),
        ),
      ],
    );
  }
}

class _DesktopDayColumn extends StatelessWidget {
  const _DesktopDayColumn({
    required this.day,
    required this.onOpenActivity,
    required this.onEditWellness,
    required this.onAddEvent,
    required this.onEditEvent,
  });

  final DayCellData day;
  final ValueChanged<ActivitySummary> onOpenActivity;
  final VoidCallback onEditWellness;
  final VoidCallback onAddEvent;
  final ValueChanged<CalendarEvent> onEditEvent;

  @override
  Widget build(BuildContext context) {
    final hrv = day.wellness?.hrvMs;
    final lowHrv = hrv != null && hrv < 60;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // Date & clickable Wellness HRV badge
        Wrap(
          spacing: 4,
          runSpacing: 4,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: <Widget>[
            Text(
              SigmaFormatters.shortMonthDay(day.date),
              style: context.sigma.caption.copyWith(
                color: context.sigma.textSecondary,
                fontWeight: FontWeight.w600,
              ),
            ),
            InkWell(
              onTap: onEditWellness,
              borderRadius: BorderRadius.circular(6),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                decoration: BoxDecoration(
                  color: lowHrv
                      ? context.sigma.statusFatigue.withValues(alpha: 0.16)
                      : context.sigma.surfaceElevated,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  hrv != null ? 'HRV ${hrv.round()}' : 'HRV --',
                  style: context.sigma.caption.copyWith(
                    fontSize: 9.5,
                    color: lowHrv
                        ? context.sigma.statusFatigue
                        : context.sigma.zone2,
                  ),
                ),
              ),
            ),
          ],
        ),
        Divider(height: 12, color: context.sigma.hairlineBorder),
        if (day.isRestDay)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Center(
              child: Text(
                '休息',
                style: context.sigma.caption.copyWith(
                  color: context.sigma.textMuted,
                ),
              ),
            ),
          ),
        ...day.activities.map(
          (act) => Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: _ActivityMiniTile(
              activity: act,
              onTap: () => onOpenActivity(act),
            ),
          ),
        ),
        ...day.plannedEvents.map(
          (ev) => Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: _PlannedEventMiniTile(
              event: ev,
              onTap: () => onEditEvent(ev),
            ),
          ),
        ),
        const Spacer(),
        const SizedBox(height: 6),
        InkWell(
          onTap: onAddEvent,
          borderRadius: BorderRadius.circular(7),
          child: Container(
            height: 24,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: context.sigma.surfacePrimary.withValues(alpha: 0.65),
              borderRadius: BorderRadius.circular(7),
              border: Border.all(color: context.sigma.hairlineBorder),
            ),
            child: Icon(
              Icons.add_rounded,
              size: 14,
              color: context.sigma.textMuted,
            ),
          ),
        ),
      ],
    );
  }
}

class _ActivityMiniTile extends StatelessWidget {
  const _ActivityMiniTile({required this.activity, required this.onTap});

  final ActivitySummary activity;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(9),
      child: Material(
        color: context.sigma.surfacePrimary,
        child: InkWell(
          onTap: onTap,
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(9),
              border: Border.all(color: context.sigma.hairlineBorder),
            ),
            child: Stack(
              children: <Widget>[
                Positioned(
                  left: 0,
                  top: 0,
                  bottom: 0,
                  width: 3,
                  child: ColoredBox(color: context.sigma.tone(activity.primaryZone.color)),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(9, 7, 7, 7),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Icon(
                            activity.sport.icon,
                            size: 13,
                            color: context.sigma.tone(activity.primaryZone.color),
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              activity.title,
                              style: context.sigma.compactMetric.copyWith(
                                fontSize: 11.5,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: Text(
                              SigmaFormatters.duration(
                                activity.durationSeconds,
                                compact: true,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: context.sigma.caption.copyWith(
                                fontSize: 10.5,
                                color: context.sigma.textSecondary,
                              ),
                            ),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            'L:${activity.trainingLoad}',
                            style: context.sigma.caption.copyWith(
                              fontSize: 10.5,
                              color: context.sigma.tone(activity.primaryZone.color),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PlannedEventMiniTile extends StatelessWidget {
  const _PlannedEventMiniTile({required this.event, required this.onTap});

  final CalendarEvent event;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(9),
      child: Container(
        padding: const EdgeInsets.all(7),
        decoration: BoxDecoration(
          color: context.sigma.accentForestMuted.withValues(alpha: 0.45),
          borderRadius: BorderRadius.circular(9),
          border: Border.all(
            color: context.sigma.accentForest.withValues(alpha: 0.3),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(
                  event.type == CalendarEventType.note
                      ? Icons.sticky_note_2_outlined
                      : Icons.event_note_rounded,
                  size: 12,
                  color: context.sigma.accentForest,
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    event.title,
                    style: context.sigma.compactMetric.copyWith(
                      fontSize: 11,
                      color: context.sigma.textPrimary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            if (event.plannedDurationSeconds > 0 ||
                event.plannedLoad > 0) ...<Widget>[
              const SizedBox(height: 3),
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      SigmaFormatters.duration(
                        event.plannedDurationSeconds,
                        compact: true,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.sigma.caption.copyWith(
                        fontSize: 10.5,
                        color: context.sigma.textSecondary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    'P:${event.plannedLoad}',
                    style: context.sigma.caption.copyWith(
                      fontSize: 10.5,
                      color: context.sigma.accentForest,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Mobile Hero Summary Card (Android OLED Dark).
class _MobileWeekSummaryCard extends StatelessWidget {
  const _MobileWeekSummaryCard({
    required this.week,
    required this.onOpenDeepDive,
    this.onAiReview,
  });

  final WeekSummary week;
  final VoidCallback onOpenDeepDive;
  final VoidCallback? onAiReview;

  @override
  Widget build(BuildContext context) {
    return SigmaCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                child: SigmaMetricTile(
                  label: 'DURATION',
                  value: SigmaFormatters.duration(week.totalDurationSeconds),
                  hero: true,
                ),
              ),
              const SizedBox(width: 10),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: <Widget>[
                    Text('TSS · 实际 / 计划', style: context.sigma.microLabel),
                    const SizedBox(height: 4),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: Text(
                        week.plannedLoad == 0
                            ? '${week.actualLoad}'
                            : '${week.actualLoad} / ${week.plannedLoad}',
                        style: context.sigma.cardMetric.copyWith(
                          color: context.sigma.accentAcid,
                        ),
                      ),
                    ),
                    if (week.plannedLoad > 0)
                      Text(
                        '完成率 ${week.completionPct}%',
                        style: context.sigma.caption,
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          _WeekVolumeMetrics(week: week),
          const SizedBox(height: 16),
          SigmaZoneDistributionBar(
            zones: week.zoneDistribution,
            height: 8,
            showLegend: true,
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: <Widget>[
              if (week.hasFitnessData)
                SigmaPill(
                  label: 'CTL ${week.ctl.toStringAsFixed(0)}',
                  color: context.sigma.zone2,
                ),
              if (week.hasFitnessData)
                SigmaPill(
                  label: 'ATL ${week.atl.toStringAsFixed(0)}',
                  color: context.sigma.zone5,
                ),
              if (week.hasFitnessData)
                SigmaPill(
                  label:
                      'TSB ${SigmaFormatters.signedNumber(week.tsb, decimals: 0)}',
                  color: context.sigma.tsbColor(week.tsb),
                ),
              if (week.hasHrvData)
                SigmaPill(
                  label: 'HRV ${week.avgHrvMs.round()}ms',
                  color: context.sigma.accentForest,
                ),
            ],
          ),
          const SizedBox(height: 14),
          if (week.activityCount > 0)
            ExpansionTile(
              title: const Text('分运动汇总'),
              tilePadding: EdgeInsets.zero,
              childrenPadding: const EdgeInsets.only(bottom: 8),
              children: [
                for (final sport in week.computeSportBreakdown())
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          sport.sport.icon,
                          size: 16,
                          color: context.sigma.zone2,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '${sport.sport.labelZh} ${sport.sessionCount} 次 · '
                            '${SigmaFormatters.duration(sport.durationSeconds)} · '
                            '${sport.load} TSS · ${SigmaFormatters.distance(sport.distanceKm)}'
                            '${sport.caloriesKcal == null ? '' : ' · ${SigmaFormatters.wholeMetric(sport.caloriesKcal, 'kcal')}'}',
                            style: context.sigma.caption,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton(
                onPressed: onOpenDeepDive,
                child: const Text('深入分析本周'),
              ),
              if (onAiReview != null)
                OutlinedButton.icon(
                  onPressed: onAiReview,
                  icon: const Icon(Icons.auto_awesome_rounded, size: 16),
                  label: const Text('AI 周复盘'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _WeekVolumeMetrics extends StatelessWidget {
  const _WeekVolumeMetrics({required this.week, this.showDistance = true});

  final WeekSummary week;
  final bool showDistance;

  @override
  Widget build(BuildContext context) {
    final metrics = [
      ('总热量', SigmaFormatters.wholeMetric(week.totalCaloriesKcal, 'kcal')),
      ('累计爬升', SigmaFormatters.wholeMetric(week.totalElevationGainM, 'm')),
      ('活动次数', '${week.activityCount} 次'),
      if (showDistance) ('总距离', SigmaFormatters.distance(week.totalDistanceKm)),
      if (week.plannedDurationSeconds > 0)
        ('计划时长', SigmaFormatters.duration(week.plannedDurationSeconds)),
      if (week.totalWorkJoules case final work?)
        ('机械做功', SigmaFormatters.wholeMetric(work / 1000, 'kJ')),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final columns = constraints.maxWidth >= 290 ? 3 : 2;
            final width = (constraints.maxWidth - (columns - 1) * 8) / columns;
            return Wrap(
              spacing: 8,
              runSpacing: 10,
              children: [
                for (final (label, value) in metrics)
                  SizedBox(
                    width: width,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(label, style: context.sigma.caption),
                        const SizedBox(height: 3),
                        Text(
                          value,
                          style: context.sigma.compactMetric,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
              ],
            );
          },
        ),
        if (week.calorieActivityCount > 0 &&
            week.calorieActivityCount < week.activityCount) ...[
          const SizedBox(height: 6),
          Text(
            '热量覆盖 ${week.calorieActivityCount}/${week.activityCount} 项活动',
            style: context.sigma.caption,
          ),
        ],
      ],
    );
  }
}

class _MobileDayCard extends StatelessWidget {
  const _MobileDayCard({
    required this.dayIndex,
    required this.day,
    required this.onOpenActivity,
    required this.onEditWellness,
    required this.onAddEvent,
    required this.onEditEvent,
  });

  final int dayIndex;
  final DayCellData day;
  final ValueChanged<ActivitySummary> onOpenActivity;
  final VoidCallback onEditWellness;
  final VoidCallback onAddEvent;
  final ValueChanged<CalendarEvent> onEditEvent;

  @override
  Widget build(BuildContext context) {
    final hrv = day.wellness?.hrvMs;
    return SigmaCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Text(
                '${SigmaFormatters.weekdayZh(dayIndex)} · ${SigmaFormatters.shortMonthDay(day.date)}',
                style: context.sigma.sectionTitle,
              ),
              const SizedBox(width: 8),
              SigmaPill(
                label: hrv != null ? 'HRV ${hrv.round()}ms' : '补录 Wellness',
                color: (hrv != null && hrv < 60)
                    ? context.sigma.statusFatigue
                    : context.sigma.zone2,
                onTap: onEditWellness,
              ),
              const Spacer(),
              IconButton(
                onPressed: onAddEvent,
                icon: const Icon(Icons.add_circle_outline_rounded, size: 19),
                tooltip: '新建课表/备注',
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
          if (day.isRestDay)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                '休息日 · 点击右上角 + 可快速新增课表或备注',
                style: context.sigma.caption,
              ),
            ),
          if (day.totalLoad > 0 ||
              day.plannedLoad > 0 ||
              day.caloriesKcal != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Wrap(
                spacing: 10,
                runSpacing: 4,
                children: [
                  Text(
                    '实际 ${day.totalLoad} TSS',
                    style: context.sigma.caption,
                  ),
                  if (day.plannedLoad > 0)
                    Text(
                      '计划 ${day.plannedLoad} TSS',
                      style: context.sigma.caption,
                    ),
                  if (day.caloriesKcal case final calories?)
                    Text(
                      SigmaFormatters.wholeMetric(calories, 'kcal'),
                      style: context.sigma.caption,
                    ),
                ],
              ),
            ),
          ...day.activities.map(
            (act) => Padding(
              padding: const EdgeInsets.only(top: 8),
              child: _ActivityMiniTile(
                activity: act,
                onTap: () => onOpenActivity(act),
              ),
            ),
          ),
          ...day.plannedEvents.map(
            (ev) => Padding(
              padding: const EdgeInsets.only(top: 8),
              child: _PlannedEventMiniTile(
                event: ev,
                onTap: () => onEditEvent(ev),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
