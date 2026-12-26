import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sports_sigma_app/src/app.dart';
import 'package:sports_sigma_app/src/repositories/agent_repository.dart';
import 'package:sports_sigma_app/src/repositories/seed_data.dart';
import 'package:sports_sigma_app/src/repositories/sports_repository.dart';
import 'package:sports_sigma_app/src/routing/deep_link_router.dart';
import 'package:sports_sigma_app/src/services/platform_capabilities.dart';
import 'package:sports_sigma_app/src/services/sse_client.dart';
import 'package:sports_sigma_app/src/state/agent_controller.dart';
import 'package:sports_sigma_app/src/state/app_controller.dart';
import 'package:sports_sigma_app/src/theme/sigma_colors.dart';

void main() {
  group('DeepLinkParser (Section 3.1)', () {
    test('parses all sportsapp:// contract routes', () {
      expect(
        DeepLinkParser.parse('sportsapp://weeks'),
        isA<WeeksDashboardLink>(),
      );

      final week = DeepLinkParser.parse('sportsapp://weeks/2026-12-07');
      expect(week, isA<WeekDeepDiveLink>());
      expect((week! as WeekDeepDiveLink).weekStart, '2026-12-07');

      final act = DeepLinkParser.parse(
        'sportsapp://activities/act_20261205_threshold_run',
      );
      expect(act, isA<ActivityDeepDiveLink>());
      expect(
        (act! as ActivityDeepDiveLink).activityId,
        'act_20261205_threshold_run',
      );

      expect(DeepLinkParser.parse('sportsapp://trends'), isA<TrendsLink>());

      final chat = DeepLinkParser.parse(
        'sportsapp://agent/chat?week_start=2026-12-07&activity_id=act_1',
      );
      expect(chat, isA<AgentChatLink>());
      final chatLink = chat! as AgentChatLink;
      expect(chatLink.weekStart, '2026-12-07');
      expect(chatLink.activityId, 'act_1');

      final approval = DeepLinkParser.parse(
        'sportsapp://agent/approvals/apr_123',
      );
      expect(approval, isA<AgentApprovalLink>());
      expect((approval! as AgentApprovalLink).approvalId, 'apr_123');

      final sync = DeepLinkParser.parse('sportsapp://settings/sync');
      expect((sync! as SettingsLink).tab, SettingsTab.sync);

      final audit = DeepLinkParser.parse('sportsapp://settings/audit');
      expect((audit! as SettingsLink).tab, SettingsTab.audit);
    });
  });

  group('SseHttpClient.parseLines', () {
    test('parses named SSE events and JSON payloads', () async {
      final stream = Stream<String>.fromIterable(<String>[
        ': heartbeat',
        'event: sync.completed',
        'id: 42',
        'data: {"message":"done"}',
        '',
        'event: approval.required',
        'data: {"approval_id":"apr_1"}',
        '',
      ]);

      final frames = await SseHttpClient.parseLines(stream).toList();
      expect(frames.length, 2);
      expect(frames[0].event, 'sync.completed');
      expect(frames[0].id, '42');
      expect(frames[0].tryDecodeJson()?['message'], 'done');
      expect(frames[1].event, 'approval.required');
      expect(frames[1].tryDecodeJson()?['approval_id'], 'apr_1');
    });
  });

  group('Desktop Sigma UI Flow', () {
    testWidgets(
      'renders weekly data, opens details, and applies an approved change locally',
      (tester) async {
        tester.view.physicalSize = const Size(1440, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final store = SeedSportsStore();
        final sportsRepo = DevSportsRepository(
          store: store,
          simulatedDelay: Duration.zero,
        );
        final agentRepo = LocalDaemonAgentRepository(
          simulatedStepDelay: Duration.zero,
        );
        final agentCtrl = AgentController(repository: agentRepo);
        final controller = AppController(
          capabilities: PlatformCapabilities.detect(
            platformOverride: TargetPlatform.macOS,
          ),
          sportsRepository: sportsRepo,
          agentController: agentCtrl,
          isDevMode: true,
        );
        await controller.initialize();
        addTearDown(() {
          agentCtrl.dispose();
          controller.dispose();
        });

        await tester.pumpWidget(
          SportsSigmaApp(
            controller: controller,
            platformOverride: TargetPlatform.macOS,
          ),
        );
        await tester.pumpAndSettle();

        // Verify Sigma hero numbers from 2026-W49 & initial 4 cached weeks
        expect(controller.weeks.length, 4);
        expect(find.text('8h 45m'), findsOneWidget);
        expect(find.text('142.6 km'), findsOneWidget);
        expect(find.text('TSS 512 / 560'), findsOneWidget);

        // Verify lazy pagination loads historical weeks
        await controller.loadMoreHistoricalWeeks();
        await tester.pumpAndSettle();
        expect(controller.weeks.length, 8);

        // Drill down into Single-Week Deep-Dive
        await tester.tap(find.text('深入分析本周 →').first);
        await tester.pumpAndSettle();
        expect(find.text('2026-W49 单周深度分析'), findsOneWidget);
        expect(find.text('负荷 vs 恢复叠加图'), findsOneWidget);

        final beforeAuditCount = controller.auditLogs.length;
        await tester.tap(find.text('生成本周 AI 深度复盘'));
        await tester.pumpAndSettle();

        expect(controller.auditLogs.length, beforeAuditCount);

        final approveBtn = find.text('批准并更新示例数据');
        await tester.ensureVisible(approveBtn);
        await tester.pumpAndSettle();
        await tester.tap(approveBtn);
        await tester.pumpAndSettle();

        expect(find.text('已批准并写入'), findsOneWidget);
        expect(controller.auditLogs.length, greaterThan(beforeAuditCount));
        expect(controller.auditLogs.first.actor, 'agent');
        expect(controller.auditLogs.first.status, contains('本地'));

        // Navigate via Deep Link to Activity Deep-Dive ([12/05 阈值跑])
        await controller.handleDeepLink(
          'sportsapp://activities/act_20261205_threshold_run',
        );
        await tester.pumpAndSettle();
        expect(find.text('12/05 阈值跑'), findsAtLeastNWidgets(1));
        expect(find.text('联动曲线分析'), findsOneWidget);

        // Navigate via Deep Link to Trends & Fitness
        await controller.handleDeepLink('sportsapp://trends');
        await tester.pumpAndSettle();
        expect(find.text('趋势与体能 (Trends & Fitness)'), findsOneWidget);
        expect(find.text('PMC 体能管理图 (CTL / ATL / TSB)'), findsOneWidget);

        tester.view.physicalSize = const Size(800, 600);
        await tester.pumpAndSettle();
        final navigation = tester.widget<NavigationBar>(
          find.byType(NavigationBar),
        );
        expect(navigation.destinations, hasLength(4));
      },
    );
  });

  group('Android Mobile OLED Layout', () {
    testWidgets(
      'uses OLED dark canvas and 3-tab bottom navigation without AI sidebar',
      (tester) async {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final store = SeedSportsStore();
        final controller = AppController(
          capabilities: PlatformCapabilities.detect(
            platformOverride: TargetPlatform.android,
          ),
          sportsRepository: DevSportsRepository(
            store: store,
            simulatedDelay: Duration.zero,
          ),
          isDevMode: true,
        );
        await controller.initialize();
        addTearDown(controller.dispose);

        await tester.pumpWidget(
          SportsSigmaApp(
            controller: controller,
            platformOverride: TargetPlatform.android,
          ),
        );
        await tester.pumpAndSettle();

        final scaffold = tester.widget<Scaffold>(find.byType(Scaffold).first);
        expect(scaffold.bottomNavigationBar, isNotNull);
        expect(
          tester.widget<NavigationBar>(find.byType(NavigationBar)).destinations,
          hasLength(3),
        );
        expect(find.byType(NavigationRail), findsNothing);
        expect(find.text('深入分析本周'), findsOneWidget);

        // Verify Android OLED dark background token
        final theme = Theme.of(tester.element(find.byType(Scaffold).first));
        expect(theme.scaffoldBackgroundColor, SigmaColors.canvasMobile);
      },
    );
  });
}
