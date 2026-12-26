import 'dart:async';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sports_sigma_app/src/app.dart';
import 'package:sports_sigma_app/src/features/agent/ai_coach_panel.dart';
import 'package:sports_sigma_app/src/models/agent.dart';
import 'package:sports_sigma_app/src/models/enums.dart';
import 'package:sports_sigma_app/src/repositories/deepseek_agent_repository.dart';
import 'package:sports_sigma_app/src/repositories/agent_repository.dart';
import 'package:sports_sigma_app/src/repositories/sports_repository.dart';
import 'package:sports_sigma_app/src/services/deepseek_credentials.dart';
import 'package:sports_sigma_app/src/services/platform_capabilities.dart';
import 'package:sports_sigma_app/src/state/agent_controller.dart';
import 'package:sports_sigma_app/src/state/app_controller.dart';

void main() {
  testWidgets('keeps the draft editable while Markdown is streaming', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repo = _ControlledStreamAgent();
    addTearDown(repo.events.close);
    final coach = AgentController(repository: repo);
    addTearDown(coach.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AiCoachPanel(
            controller: coach,
            isFullScreen: true,
            findTrainingContexts: (_) async => const [],
          ),
        ),
      ),
    );
    await coach.sendPrompt('比较最近两个月。');
    repo.events.add(const AgentTokenDeltaEvent('## 跑步趋势\n\n'));
    await tester.pump(const Duration(milliseconds: 60));

    final input = find.byType(TextField);
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.tap(input);
    await tester.pump();
    final field = tester.widget<TextField>(input);
    expect(field.focusNode!.hasFocus, isTrue);
    tester.testTextInput.enterText('再比较配速');
    await tester.pump();
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pump();
    expect(field.focusNode!.hasFocus, isTrue);
    expect(field.controller!.text, '再比较配速');

    for (var i = 0; i < 15; i++) {
      repo.events.add(const AgentTokenDeltaEvent('- 配速和心率的观察\n'));
      await tester.pump(const Duration(milliseconds: 10));
    }
    expect(coach.isStreaming, isTrue);
    expect(identical(tester.widget<TextField>(input), field), isTrue);
    expect(field.focusNode!.hasFocus, isTrue);
    expect(field.controller!.text, '再比较配速');

    repo.events.add(const AgentTokenDeltaEvent('这一段应保留。'));
    await tester.pump();
    await tester.tap(find.byTooltip('中止回复'));
    await tester.pumpAndSettle();
    expect(coach.isStreaming, isFalse);
    expect(coach.messages.last.content, endsWith('这一段应保留。'));
    expect(field.controller!.text, '再比较配速');
    await tester.tap(find.byTooltip('发送消息'));
    await tester.pump();
    expect(coach.messages[3].content, '再比较配速');
    expect(tester.takeException(), isNull);
  });

  testWidgets('renders Markdown tables and lists in a narrow coach view', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final coach = AgentController(repository: _MarkdownAgent());
    addTearDown(coach.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AiCoachPanel(
            controller: coach,
            isFullScreen: true,
            findTrainingContexts: (_) async => const [],
          ),
        ),
      ),
    );
    await coach.sendPrompt('总结跑步数据。');
    await tester.pumpAndSettle();
    expect(find.byType(MarkdownBody), findsWidgets);
    expect(find.byType(Table), findsOneWidget);
    expect(
      find.ancestor(
        of: find.byType(Table),
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is SingleChildScrollView &&
              widget.scrollDirection == Axis.horizontal,
        ),
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Android opens, clears, and reopens a week review', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    FlutterSecureStorage.setMockInitialValues({});

    final sports = DevSportsRepository(simulatedDelay: Duration.zero);
    final credentials = DeepSeekCredentials(environmentKey: '');
    final agent = AgentController(
      repository: DeepSeekAgentRepository(
        credentials: credentials,
        sportsRepository: sports,
      ),
    );
    final controller = AppController(
      capabilities: PlatformCapabilities.detect(
        platformOverride: TargetPlatform.android,
      ),
      sportsRepository: sports,
      deepSeekCredentials: credentials,
      agentController: agent,
      isDevMode: true,
    );
    addTearDown(agent.dispose);
    addTearDown(controller.dispose);
    await controller.initialize();
    await tester.pumpWidget(
      SportsSigmaApp(
        controller: controller,
        platformOverride: TargetPlatform.android,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('总热量'), findsOneWidget);
    expect(find.text('累计爬升'), findsOneWidget);
    expect(find.text('TSS · 实际 / 计划'), findsOneWidget);
    final review = find.text('AI 周复盘');
    await tester.ensureVisible(review);
    await tester.tap(review);
    await tester.pumpAndSettle();
    expect(controller.destination, PrimaryNavDestination.aiCoach);
    expect(agent.contexts.first.type, AgentContextType.week);
    expect(agent.contexts.first.id, controller.focusedWeek?.weekStart);
    expect(agent.selectedModelId, 'sigma-fixed-mock');
    expect(agent.messages.last.content, contains('固定演示回复（未调用真实模型）'));

    final moreOptions = find.byTooltip('更多对话选项');
    await tester.tap(moreOptions);
    await tester.pumpAndSettle();
    final clearContext = find.text('清除对话与引用');
    await tester.tap(clearContext);
    await tester.pumpAndSettle();
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(agent.contexts, hasLength(1));
    expect(agent.messages, hasLength(3));

    await tester.tap(moreOptions);
    await tester.pumpAndSettle();
    await tester.tap(clearContext);
    await tester.pumpAndSettle();
    await tester.tap(find.text('清除'));
    await tester.pumpAndSettle();
    expect(agent.contexts, isEmpty);
    expect(agent.messages, hasLength(1));
    expect(agent.messages.last.id, 'msg_welcome');

    await tester.tap(moreOptions);
    await tester.pumpAndSettle();
    await tester.tap(find.text('配置 DeepSeek API Key'));
    await tester.pumpAndSettle();
    expect(find.text('DeepSeek API Key'), findsOneWidget);

    await tester.tap(find.text('AI 教练'));
    await tester.pumpAndSettle();
    expect(agent.contexts, isEmpty);
    expect(agent.messages, hasLength(1));

    final input = find.byType(TextField);
    await tester.enterText(input, '邮件 person@example.com');
    await tester.pump(const Duration(milliseconds: 180));
    expect(find.text('日期'), findsNothing);

    agent.syncPrimaryContext(
      const AgentContextChip(
        type: AgentContextType.week,
        id: '2026-12-07',
        label: '当前训练周',
      ),
    );
    tester.view.viewInsets = const FakeViewPadding(bottom: 310);
    await tester.enterText(input, '对比 @2026/12/8');
    await tester.pump(const Duration(milliseconds: 180));
    await tester.pumpAndSettle();
    await tester.tap(find.text('2026-12-08'));
    await tester.pumpAndSettle();
    expect(agent.contexts.single.type, AgentContextType.day);
    expect(agent.contexts.single.id, '2026-12-08');
    expect(tester.widget<TextField>(input).controller!.text, '对比 ');

    await tester.enterText(input, '对比 以及 @阈值间歇跑');
    await tester.pump(const Duration(milliseconds: 180));
    await tester.pumpAndSettle();
    expect(find.text('阈值间歇跑 3×10m'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(agent.contexts.map((chip) => chip.id), [
      'act_20261208_threshold_run',
      '2026-12-08',
    ]);
    expect(tester.widget<TextField>(input).controller!.text, '对比 以及 ');
    expect(find.text('活动'), findsNothing);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byTooltip('发送消息'));
    await tester.pumpAndSettle();
    expect(agent.messages[1].contexts, hasLength(2));
    expect(agent.messages[1].content, '对比 以及');

    for (var i = 0; i < 3; i++) {
      await tester.tap(find.text('周看板'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('AI 教练'));
      await tester.pumpAndSettle();
    }
    expect(find.byType(TextField), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

class _MarkdownAgent extends LocalDaemonAgentRepository {
  @override
  Stream<AgentStreamEvent> sendMessage({
    required String sessionId,
    required String prompt,
    required String modelId,
    List<AgentContextChip> contexts = const [],
    List<AgentMessage> history = const [],
  }) async* {
    yield const AgentTokenDeltaEvent(
      '## 跑步趋势\n\n- **总量** 12 km\n\n'
      '| 周 | 距离 | 平均心率 | 训练负荷 | 累计爬升 |\n'
      '|---|---|---|---|---|\n'
      '| 第一周 | 12 km | 145 bpm | 45 TSS | 100 m |',
    );
  }
}

class _ControlledStreamAgent extends LocalDaemonAgentRepository {
  final events = StreamController<AgentStreamEvent>.broadcast();

  @override
  Stream<AgentStreamEvent> sendMessage({
    required String sessionId,
    required String prompt,
    required String modelId,
    List<AgentContextChip> contexts = const [],
    List<AgentMessage> history = const [],
  }) => events.stream;
}
