import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:material_ui/material_ui.dart';

import '../core/light_tabs.dart';

import 'package:sports_sigma_app/training.dart';

import '../core/core.dart';
import '../core/appearance.dart';
import '../core/entry.dart';
import '../weekly/studio.dart';
import '../core/records.dart';
import '../home/overview.dart';
import '../media/gallery.dart';
import '../sports/badminton/badminton.dart' show BadmintonSession;
import '../sports/badminton/module.dart';
import '../sports/module.dart';
import '../sports/running/module.dart';
import '../sports/cycling/module.dart';

part 'tools.dart';

AppController trainingController() {
  final repo = IntervalsSportsRepository();
  final credentials = DeepSeekCredentials(
    environmentKey: '',
    storageKey: 'token0',
  );
  return AppController(
    capabilities: PlatformCapabilities.detect(),
    sportsRepository: repo,
    intervalsRepository: repo,
    agentController: AgentController(
      repository: DeepSeekAgentRepository(
        credentials: credentials,
        sportsRepository: repo,
        isSampleData: false,
        allowMock: false,
      ),
      welcomeText: '我是 Sigma 训练教练。输入 @ 选择同步训练，也可以直接问我跑步分段、骑行功率、负荷变化与恢复情况。',
    ),
  );
}

class SportsShell extends StatefulWidget {
  const SportsShell({super.key, required this.appearance});
  final ThemePreference appearance;
  @override
  State<SportsShell> createState() => _SportsShellState();
}

class _SportsShellState extends State<SportsShell> with WidgetsBindingObserver {
  final sigma = trainingController();
  final session = BadmintonSession();
  late final rally = BadmintonModule(session);
  late final Map<SportType, SportModule> modules = {
    for (final m in <SportModule>[
      const RunningModule(),
      const CyclingModule(),
      rally,
      for (final t in SportType.values)
        if (t != SportType.running &&
            t != SportType.badminton &&
            t != SportType.cycling)
          BasicSport(t),
    ])
      m.type: m,
  };
  late final TrainingLog log;
  late final sports = SportContext(
    log,
    sigma,
    (a) {
      Navigator.of(context).popUntil((r) => r.isFirst);
      tools = false;
      calendar = false;
      sigma.openActivityDeepDive(a.id);
    },
    reviews: ReviewSource(
      () => session.jobs,
      (c, job) => rally.library(c, job: job),
    ),
  );
  bool ready = false,
      failed = false,
      tools = false,
      calendar = false,
      fitness = false,
      account = false;
  bool get connected => sigma.connectedAthleteId != null;
  bool get detail =>
      sigma.activeActivityId != null || sigma.activeWeekDeepDiveStart != null;
  int get index => switch (sigma.destination) {
    PrimaryNavDestination.weeks => tools && !detail ? 1 : 0,
    PrimaryNavDestination.trends => 2,
    PrimaryNavDestination.aiCoach => 3,
    PrimaryNavDestination.settings => 4,
  };

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    sigma.addListener(sigmaChanged);
    unawaited(sigma.initialize());
    unawaited(start());
  }

  Future<void> start() async {
    try {
      final directory = Directory((await device.invokeMethod<String>('root'))!);
      if (!mounted) return;
      log = TrainingLog(Directory('${directory.path}/sports'));
      await log.load();
      if (!mounted) return;
      try {
        await config.load();
      } catch (_) {
        if (mounted) toast(context, '安全存储不可用，请检查模型设置');
      }
      if (!mounted) return;
      if (log.skipped > 0) toast(context, '有 ${log.skipped} 条本机记录无法读取，已保留原文件');
      setState(() => ready = true);
      await session.start(directory, (weekly) {
        if (!mounted) return;
        Navigator.of(context).popUntil((route) => route.isFirst);
        if (weekly) {
          push(
            context,
            WeeklyStudio(
              sports,
              weekMonday(calendarDay(DateTime.now())),
              history: true,
            ),
          );
        } else {
          rally.library(context, tasks: true);
        }
      });
    } catch (_) {
      if (!mounted) return;
      if (!ready) {
        setState(() => failed = true);
      } else {
        toast(context, '无法加载羽球队列，请下拉刷新。');
      }
    }
  }

  void sigmaChanged() {
    if (!mounted) return;
    final msg = sigma.toastMessage;
    if (msg != null) {
      sigma.clearToast();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) toast(context, msg);
      });
    }
    if (!connected) {
      calendar = false;
      fitness = false;
    }
    setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (ready && state == AppLifecycleState.resumed) {
      unawaited(session.refresh());
      setState(() {});
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    sigma.removeListener(sigmaChanged);
    sigma.agentController?.dispose();
    sigma.dispose();
    session.dispose();
    if (ready) log.dispose();
    super.dispose();
  }

  void select(int tab) {
    FocusScope.of(context).unfocus();
    tools = tab == 1;
    calendar = false;
    fitness = false;
    account = false;
    sigma.selectDestination(switch (tab) {
      2 => PrimaryNavDestination.trends,
      3 => PrimaryNavDestination.aiCoach,
      4 => PrimaryNavDestination.settings,
      _ => PrimaryNavDestination.weeks,
    });
  }

  void connection() {
    select(4);
    sigma.selectSettingsTab(SettingsTab.sync);
    setState(() => account = true);
  }

  Future<void> preferences() async {
    await push(context, const Preferences());
    if (mounted) setState(() {});
  }

  Future<void> refresh() async {
    await Future.wait([session.refresh(), if (connected) sigma.triggerSync()]);
  }

  Future<void> add() async {
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      builder: (c) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              context.heading('添加记录'),
              g16,
              ListTile(
                leading: Icon(
                  Icons.monitor_heart_outlined,
                  color: context.warn,
                ),
                title: const Text('身体数据'),
                onTap: () => Navigator.pop(c, 'body'),
              ),
              const Divider(),
              g8,
              context.sub('手动记录训练'),
              g8,
              for (final m in modules.values)
                ListTile(
                  leading: SportGlyph(m.type, color: m.accent(context)),
                  title: Text(m.type.labelZh),
                  onTap: () => Navigator.pop(c, m.type.name),
                ),
            ],
          ),
        ),
      ),
    );
    if (!mounted || action == null) return;
    if (action == 'body') {
      await editBody(context, log);
      return;
    }
    final type = SportType.values.byName(action);
    if (type == SportType.badminton) {
      await editWorkout(context, log, type);
      return;
    }
    await modules[type]!.create(context, sports);
  }

  Widget nested(String title, Widget child, VoidCallback close) => Column(
    children: [
      Row(
        children: [
          BackButton(onPressed: close),
          context.heading(title),
        ],
      ),
      Expanded(child: child),
    ],
  );
  Widget _groupLabel(BuildContext context, String label) => Padding(
    padding: const EdgeInsets.only(left: 14, top: 4),
    child: Text(label, style: context.face(14, context.grey, FontWeight.w500)),
  );

  Widget _settingSymbol(IconData icon, Color color) => Container(
    width: 32,
    height: 32,
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(8),
    ),
    child: Icon(icon, color: Colors.white, size: 20),
  );
  Widget settings(BuildContext context) {
    if (account) {
      return _PrivateAccount(
        child: nested(
          'Intervals.icu',
          SettingsScreen(controller: sigma),
          () => setState(() => account = false),
        ),
      );
    }
    return ListView(
      padding: context.tabInsets(),
      children: [
        context.pageHeading('设置'),
        g16,
        AppearancePanel(widget.appearance),
        g16,
        if (context.isLight) ...[_groupLabel(context, '账户与服务'), g8],
        context.panel([
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: context.isLight
                ? _settingSymbol(
                    CupertinoIcons.arrow_2_circlepath,
                    const Color(0xff087ef6),
                  )
                : Icon(Icons.sync, color: context.tint),
            title: const Text('Intervals.icu'),
            subtitle: context.sub(
              connected ? sigma.syncBannerText : '连接账户 · 训练、课表与身体数据',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: connection,
          ),
          Divider(
            indent: context.isLight ? 48 : 0,
            height: context.isLight ? 1 : null,
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: context.isLight
                ? _settingSymbol(CupertinoIcons.sparkles, SigmaLight.indigo)
                : Icon(Icons.auto_awesome, color: context.tint),
            title: const Text('模型设置'),
            subtitle: context.sub('DeepSeek Flash / OpenAI'),
            trailing: const Icon(Icons.chevron_right),
            onTap: preferences,
          ),
        ], padding: context.isLight ? 12 : 16),
        g16,
        if (context.isLight) ...[_groupLabel(context, '隐私与存储'), g8],
        context.panel([
          context.heading('本机数据'),
          g8,
          context.sub('手动训练、身体记录、照片、视频和各项报告保存在此设备。不会自动上传到 Intervals.icu。'),
          g8,
          context.sub('连接后可同步训练与恢复数据。训练日历内的编辑会写回账户。切换账户后，本机手动记录和视频仍然可见。'),
          g8,
          context.sub('AI 分析需要联网。仅在发起报告或训练教练对话时，向相应服务发送文字和训练数据，视频始终留在手机。'),
        ]),
        g24,
        Center(child: context.sub('SIGMA SPORTS    /    2.3.0')),
      ],
    );
  }

  Widget coach(BuildContext context) {
    if (connected && config.keys[0]) {
      return AiCoachPanel(
        key: ValueKey(sigma.accountRevision),
        controller: sigma.agentController!,
        isFullScreen: true,
        findTrainingContexts: sigma.findTrainingContexts,
        onOpenSettings: preferences,
        onClose: () => sigma.setAiFullScreen(false),
      );
    }
    return ListView(
      padding: context.tabInsets(),
      children: [
        context.pageHeading('AI 教练'),
        g16,
        context.panel([
          context.heading('综合训练分析'),
          g8,
          context.sub(
            '用 DeepSeek Flash 对照 Intervals.icu 训练、分段和恢复数据，连续追问配速与表现。发送时会提供对应的训练数据。',
          ),
          g16,
          if (!connected)
            FilledButton(
              onPressed: connection,
              child: const Text('连接 Intervals.icu'),
            ),
          if (!config.keys[0]) ...[
            g8,
            OutlinedButton(
              onPressed: preferences,
              child: const Text('配置 DeepSeek API Key'),
            ),
          ],
        ]),
        g24,
        context.heading('单项复盘'),
        g8,
        for (final m in modules.values.where((m) => m is! BasicSport))
          ListTile(
            leading: SportGlyph(m.type, color: m.accent(context)),
            title: Text(m.type.labelZh),
            subtitle: context.sub(m.description),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => m.view(context, sports),
          ),
      ],
    );
  }

  Widget page() {
    switch (index) {
      case 1:
        return _Tools(sports, modules, rally);
      case 2:
        return fitness && connected
            ? nested(
                'Intervals.icu',
                TrendsScreen(controller: sigma),
                () => setState(() => fitness = false),
              )
            : _Trends(sports, modules, () {
                if (!connected) {
                  connection();
                } else {
                  setState(() => fitness = true);
                }
              });
      case 3:
        return Builder(builder: coach);
      case 4:
        return Builder(builder: settings);
    }
    if (sigma.activeActivityId != null) {
      return ActivityDeepDiveScreen(controller: sigma);
    }
    if (sigma.activeWeekDeepDiveStart != null) {
      return WeekDeepDiveScreen(controller: sigma);
    }
    if (calendar && connected) {
      return nested(
        'Intervals.icu',
        WeeklyDashboardScreen(controller: sigma, isDesktopLayout: false),
        () => setState(() => calendar = false),
      );
    }
    return Overview(
      sports: sports,
      modules: modules,
      pending: session.inProgress,
      tasks: () => rally.library(context, tasks: true),
      refresh: refresh,
      add: add,
      sync: connected ? refresh : connection,
      calendar: (date) {
        final index = sigma.weeks.indexWhere(
          (w) => w.weekStart == isoDay(date),
        );
        if (index >= 0) {
          sigma.setFocusedWeekIndex(index);
        } else {
          sigma.jumpToCurrentWeek();
        }
        setState(() => calendar = true);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!ready) {
      return Scaffold(
        body: Center(
          child: failed
              ? const Text('本机存储不可用，请检查手机空间后重新打开。')
              : const CircularProgressIndicator(),
        ),
      );
    }
    return ListenableBuilder(
      listenable: Listenable.merge([session, log]),
      builder: (context, _) => PopScope(
        canPop: index == 0 && !calendar && !detail,
        onPopInvokedWithResult: (popped, _) {
          if (popped) return;
          if (index == 0 && detail) {
            sigma.closeDeepDive();
            return;
          }
          if (index == 4 && account) {
            setState(() => account = false);
            return;
          }
          if (index == 2 && fitness) {
            setState(() => fitness = false);
            return;
          }
          if (index == 3 && detail) {
            sigma.setAiFullScreen(false);
            return;
          }
          select(0);
        },
        child: Scaffold(
          extendBody:
              context.isLight &&
              switch (index) {
                0 => !calendar && !detail,
                2 => !fitness,
                3 => !(connected && config.keys[0]),
                4 => !account,
                _ => true,
              },
          body: SafeArea(bottom: false, child: page()),
          bottomNavigationBar: context.isLight
              ? LightTabs(
                  selected: index,
                  onSelect: select,
                  pending: session.inProgress,
                  tabs: const [
                    ('总览', CupertinoIcons.house_fill),
                    ('运动', CupertinoIcons.bolt_fill),
                    ('趋势', CupertinoIcons.chart_bar_alt_fill),
                    ('教练', CupertinoIcons.bubble_left_bubble_right_fill),
                    ('设置', CupertinoIcons.gear_alt_fill),
                  ],
                )
              : NavigationBar(
                  selectedIndex: index,
                  onDestinationSelected: select,
                  height: 67,
                  destinations: [
                    const NavigationDestination(
                      icon: Icon(Icons.space_dashboard_outlined),
                      selectedIcon: Icon(Icons.space_dashboard_rounded),
                      label: '总览',
                    ),
                    NavigationDestination(
                      icon: Badge(
                        isLabelVisible: session.inProgress > 0,
                        backgroundColor: context.tint,
                        textColor: context.onAccent,
                        child: const Icon(Icons.sports_score_rounded),
                      ),
                      label: '运动',
                    ),
                    const NavigationDestination(
                      icon: Icon(Icons.stacked_line_chart),
                      selectedIcon: Icon(Icons.stacked_line_chart),
                      label: '趋势',
                    ),
                    const NavigationDestination(
                      icon: Icon(Icons.auto_awesome_outlined),
                      selectedIcon: Icon(Icons.auto_awesome),
                      label: '教练',
                    ),
                    const NavigationDestination(
                      icon: Icon(Icons.tune),
                      selectedIcon: Icon(Icons.tune),
                      label: '设置',
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

class _PrivateAccount extends StatefulWidget {
  const _PrivateAccount({required this.child});
  final Widget child;
  @override
  State<_PrivateAccount> createState() => _PrivateAccountState();
}

class _PrivateAccountState extends State<_PrivateAccount> {
  @override
  void initState() {
    super.initState();
    device.invokeMethod<void>('private', true);
  }

  @override
  void dispose() {
    device.invokeMethod<void>('private', false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
