import 'package:material_ui/material_ui.dart';

import '../../models/enums.dart';
import '../../state/app_controller.dart';
import '../../theme/sigma_colors.dart';
import '../activity_detail/activity_deep_dive_screen.dart';
import '../agent/ai_coach_panel.dart';
import '../settings/settings_screen.dart';
import '../trends/trends_screen.dart';
import '../week_detail/week_deep_dive_screen.dart';
import '../weeks/weekly_dashboard_screen.dart';

/// Responsive Sigma App Shell (Section 2.1):
/// - Desktop (macOS / Linux, width >= 900): 64px NavigationRail + Main Area + Toggleable Right AI Coach Split Pane (380px~440px).
/// - Mobile: bottom navigation and a full-height AI chat panel.
class SigmaAppShell extends StatelessWidget {
  const SigmaAppShell({super.key, required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final toast = controller.toastMessage;
        if (toast != null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            controller.clearToast();
            final messenger = ScaffoldMessenger.maybeOf(context);
            messenger?.hideCurrentSnackBar();
            messenger?.showSnackBar(
              SnackBar(
                content: Text(toast),
                behavior: SnackBarBehavior.floating,
                backgroundColor: SigmaColors.surfaceElevated,
              ),
            );
          });
        }

        return LayoutBuilder(
          builder: (context, constraints) {
            final isDesktopLayout =
                controller.capabilities.isDesktop &&
                constraints.maxWidth >= 860;

            if (!isDesktopLayout) {
              return Scaffold(
                body: SafeArea(child: _buildMobilePages(context)),
                bottomNavigationBar: _buildMobileBottomNav(),
              );
            }

            final mainContent = _buildMainContent(context, isDesktopLayout);
            final sidebarWidth = (constraints.maxWidth * 0.30).clamp(
              380.0,
              440.0,
            );

            return Scaffold(
              body: SafeArea(
                child: Row(
                  children: <Widget>[
                    _buildDesktopRail(),
                    const VerticalDivider(
                      width: 1,
                      thickness: 1,
                      color: SigmaColors.hairlineBorder,
                    ),
                    Expanded(child: mainContent),
                    if (controller.aiSidebarOpen &&
                        !controller.aiFullScreen &&
                        controller.agentController != null) ...<Widget>[
                      const VerticalDivider(
                        width: 1,
                        thickness: 1,
                        color: SigmaColors.hairlineBorder,
                      ),
                      SizedBox(
                        width: sidebarWidth,
                        child: AiCoachPanel(
                          key: ValueKey(controller.accountRevision),
                          controller: controller.agentController!,
                          findTrainingContexts: controller.findTrainingContexts,
                          isDevMode: controller.isDevMode,
                          isFullScreen: false,
                          onToggleFullScreen: () =>
                              controller.setAiFullScreen(true),
                          onClose: controller.toggleAiSidebar,
                          onOpenSettings: controller.openDeepSeekSettings,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildMobilePages(BuildContext context) {
    final destinations = <PrimaryNavDestination>[
      PrimaryNavDestination.weeks,
      PrimaryNavDestination.trends,
      if (controller.supportsAiCoach) PrimaryNavDestination.aiCoach,
      PrimaryNavDestination.settings,
    ];
    final active =
        controller.aiSidebarOpen &&
            controller.destination != PrimaryNavDestination.settings
        ? PrimaryNavDestination.aiCoach
        : controller.destination;

    return IndexedStack(
      index: destinations.indexOf(active).clamp(0, destinations.length - 1),
      children: [
        for (final destination in destinations)
          _LazyMobilePage(
            key: ValueKey(destination),
            active: destination == active,
            builder: () => _buildMobileDestination(context, destination),
          ),
      ],
    );
  }

  Widget _buildMobileDestination(
    BuildContext context,
    PrimaryNavDestination destination,
  ) {
    if (controller.productionMode &&
        controller.connectedAthleteId == null &&
        (destination == PrimaryNavDestination.weeks ||
            destination == PrimaryNavDestination.trends)) {
      return Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: controller.isCheckingIntervalsAccount
                ? const CircularProgressIndicator()
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '连接 Intervals.icu',
                        style: Theme.of(context).textTheme.titleLarge,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        '使用你的 Intervals.icu 帐号同步训练、日历和恢复记录。',
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 20),
                      FilledButton(
                        onPressed: () => controller.selectDestination(
                          PrimaryNavDestination.settings,
                        ),
                        child: const Text('前往设置'),
                      ),
                    ],
                  ),
          ),
        ),
      );
    }

    return switch (destination) {
      PrimaryNavDestination.weeks =>
        controller.activeActivityId != null
            ? ActivityDeepDiveScreen(controller: controller)
            : controller.activeWeekDeepDiveStart != null
            ? WeekDeepDiveScreen(controller: controller)
            : WeeklyDashboardScreen(
                controller: controller,
                isDesktopLayout: false,
              ),
      PrimaryNavDestination.trends => TrendsScreen(controller: controller),
      PrimaryNavDestination.aiCoach =>
        controller.agentController == null
            ? WeeklyDashboardScreen(
                controller: controller,
                isDesktopLayout: false,
              )
            : AiCoachPanel(
                key: ValueKey(controller.accountRevision),
                controller: controller.agentController!,
                findTrainingContexts: controller.findTrainingContexts,
                isDevMode: controller.isDevMode,
                isFullScreen: true,
                onClose: () => controller.setAiFullScreen(false),
                onOpenSettings: controller.openDeepSeekSettings,
              ),
      PrimaryNavDestination.settings => SettingsScreen(controller: controller),
    };
  }

  Widget _buildMainContent(BuildContext context, bool isDesktopLayout) {
    if (controller.productionMode &&
        controller.connectedAthleteId == null &&
        (controller.destination == PrimaryNavDestination.weeks ||
            controller.destination == PrimaryNavDestination.trends)) {
      return Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: controller.isCheckingIntervalsAccount
                ? const CircularProgressIndicator()
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '连接 Intervals.icu',
                        style: Theme.of(context).textTheme.titleLarge,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        '使用你的 Intervals.icu 帐号同步训练、日历和恢复记录。',
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 20),
                      FilledButton(
                        onPressed: () => controller.selectDestination(
                          PrimaryNavDestination.settings,
                        ),
                        child: const Text('前往设置'),
                      ),
                    ],
                  ),
          ),
        ),
      );
    }

    if (controller.aiFullScreen && controller.agentController != null) {
      final desktop = controller.capabilities.isDesktop;
      return AiCoachPanel(
        key: ValueKey(controller.accountRevision),
        controller: controller.agentController!,
        findTrainingContexts: controller.findTrainingContexts,
        isDevMode: controller.isDevMode,
        isFullScreen: true,
        onToggleFullScreen: desktop
            ? () => controller.setAiFullScreen(false)
            : null,
        onClose: desktop ? null : () => controller.setAiFullScreen(false),
        onOpenSettings: controller.openDeepSeekSettings,
      );
    }

    switch (controller.destination) {
      case PrimaryNavDestination.weeks:
        if (controller.activeActivityId != null) {
          return ActivityDeepDiveScreen(controller: controller);
        }
        if (controller.activeWeekDeepDiveStart != null) {
          return WeekDeepDiveScreen(controller: controller);
        }
        return WeeklyDashboardScreen(
          controller: controller,
          isDesktopLayout: isDesktopLayout,
        );
      case PrimaryNavDestination.trends:
        return TrendsScreen(controller: controller);
      case PrimaryNavDestination.aiCoach:
        if (controller.agentController != null) {
          return AiCoachPanel(
            key: ValueKey(controller.accountRevision),
            controller: controller.agentController!,
            findTrainingContexts: controller.findTrainingContexts,
            isDevMode: controller.isDevMode,
            isFullScreen: true,
            onClose: () => controller.setAiFullScreen(false),
            onOpenSettings: controller.openDeepSeekSettings,
          );
        }
        return WeeklyDashboardScreen(
          controller: controller,
          isDesktopLayout: isDesktopLayout,
        );
      case PrimaryNavDestination.settings:
        return SettingsScreen(controller: controller);
    }
  }

  Widget _buildDesktopRail() {
    final selectedIndex = switch (controller.destination) {
      PrimaryNavDestination.weeks => 0,
      PrimaryNavDestination.trends => 1,
      PrimaryNavDestination.aiCoach => 2,
      PrimaryNavDestination.settings => 3,
    };

    return SizedBox(
      width: 64,
      child: NavigationRail(
        minWidth: 64,
        selectedIndex: selectedIndex,
        labelType: NavigationRailLabelType.none,
        leading: Padding(
          padding: const EdgeInsets.only(top: 10, bottom: 14),
          child: Container(
            width: 34,
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: SigmaColors.accentAcidMuted,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: SigmaColors.accentAcid.withValues(alpha: 0.45),
              ),
            ),
            child: const Text(
              'Σ',
              style: TextStyle(
                color: SigmaColors.accentAcid,
                fontSize: 18,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
        destinations: const <NavigationRailDestination>[
          NavigationRailDestination(
            icon: Tooltip(
              message: '周看板 (Weeks)',
              child: Icon(Icons.calendar_view_week_outlined),
            ),
            selectedIcon: Icon(Icons.calendar_view_week_rounded),
            label: Text('周看板'),
          ),
          NavigationRailDestination(
            icon: Tooltip(
              message: '趋势与体能 (Trends & Fitness)',
              child: Icon(Icons.show_chart_rounded),
            ),
            selectedIcon: Icon(Icons.insights_rounded),
            label: Text('趋势'),
          ),
          NavigationRailDestination(
            icon: Tooltip(
              message: '本机 AI 教练 (AI Coach)',
              child: Icon(Icons.auto_awesome_outlined),
            ),
            selectedIcon: Icon(Icons.auto_awesome_rounded),
            label: Text('AI 教练'),
          ),
          NavigationRailDestination(
            icon: Tooltip(
              message: '同步、设置与审计 (Settings & Audit)',
              child: Icon(Icons.tune_rounded),
            ),
            selectedIcon: Icon(Icons.tune_rounded),
            label: Text('设置'),
          ),
        ],
        onDestinationSelected: (idx) {
          final dest = PrimaryNavDestination.values[idx];
          controller.selectDestination(dest);
        },
      ),
    );
  }

  Widget _buildMobileBottomNav() {
    final showCoach = controller.supportsAiCoach;
    final tabs = [
      PrimaryNavDestination.weeks,
      PrimaryNavDestination.trends,
      if (showCoach) PrimaryNavDestination.aiCoach,
      PrimaryNavDestination.settings,
    ];
    final active =
        controller.aiSidebarOpen &&
            controller.destination != PrimaryNavDestination.settings
        ? PrimaryNavDestination.aiCoach
        : controller.destination;

    return Container(
      decoration: const BoxDecoration(
        border: Border(
          top: BorderSide(color: SigmaColors.hairlineBorder, width: 1),
        ),
      ),
      child: NavigationBar(
        selectedIndex: tabs.indexOf(active).clamp(0, tabs.length - 1),
        onDestinationSelected: (idx) {
          final tab = tabs[idx];
          if (controller.aiSidebarOpen &&
              tab != PrimaryNavDestination.aiCoach) {
            controller.toggleAiSidebar();
          }
          controller.selectDestination(tab);
        },
        destinations: <NavigationDestination>[
          const NavigationDestination(
            icon: Icon(Icons.calendar_view_week_outlined),
            selectedIcon: Icon(Icons.calendar_view_week_rounded),
            label: '周看板',
          ),
          const NavigationDestination(
            icon: Icon(Icons.show_chart_rounded),
            selectedIcon: Icon(Icons.insights_rounded),
            label: '趋势',
          ),
          if (showCoach)
            const NavigationDestination(
              icon: Icon(Icons.auto_awesome_outlined),
              selectedIcon: Icon(Icons.auto_awesome_rounded),
              label: 'AI 教练',
            ),
          const NavigationDestination(
            icon: Icon(Icons.tune_rounded),
            selectedIcon: Icon(Icons.tune_rounded),
            label: '设置',
          ),
        ],
      ),
    );
  }
}

class _LazyMobilePage extends StatefulWidget {
  const _LazyMobilePage({
    super.key,
    required this.active,
    required this.builder,
  });

  final bool active;
  final Widget Function() builder;

  @override
  State<_LazyMobilePage> createState() => _LazyMobilePageState();
}

class _LazyMobilePageState extends State<_LazyMobilePage> {
  Widget? _page;

  @override
  Widget build(BuildContext context) {
    if (widget.active) _page = widget.builder();
    return Offstage(
      offstage: !widget.active,
      child: TickerMode(
        enabled: widget.active,
        child: _page ?? const SizedBox(),
      ),
    );
  }
}
