import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sports_sigma_app/src/app.dart';
import 'package:sports_sigma_app/src/models/enums.dart';
import 'package:sports_sigma_app/src/repositories/sports_repository.dart';
import 'package:sports_sigma_app/src/services/platform_capabilities.dart';
import 'package:sports_sigma_app/src/state/app_controller.dart';
import 'package:sports_sigma_app/src/widgets/sigma_charts.dart';

void main() {
  testWidgets('Android opens week and activity analysis and switches trends', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final controller = AppController(
      capabilities: PlatformCapabilities.detect(
        platformOverride: TargetPlatform.android,
      ),
      sportsRepository: DevSportsRepository(simulatedDelay: Duration.zero),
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

    await tester.tap(find.text('深入分析本周'));
    await tester.pumpAndSettle();
    expect(find.textContaining('单周深度分析'), findsOneWidget);
    await _tapLabel(tester, '静息心率');
    expect(
      tester
          .widget<LoadVsRecoveryChart>(find.byType(LoadVsRecoveryChart))
          .showRestingHr,
      true,
    );
    await _tapLabel(tester, '功率区间');
    await _tapLabel(tester, '配速区间');
    await _tapLabel(tester, '心率区间');

    await controller.openActivityDeepDive('act_20261205_threshold_run');
    await tester.pumpAndSettle();
    await _tapLabel(tester, '踏频/步频');
    expect(
      tester
          .widget<SynchronizedStreamChart>(find.byType(SynchronizedStreamChart))
          .enabledMetrics,
      contains(StreamMetric.cadence),
    );
    await _scrollTo(tester, find.text('分段 / 间歇明细表'));
    expect(find.text('分段 / 间歇明细表'), findsOneWidget);
    await _scrollTo(tester, find.text('训练复盘笔记 & 主观反馈'));
    expect(find.text('训练复盘笔记 & 主观反馈'), findsOneWidget);

    controller.selectDestination(PrimaryNavDestination.trends);
    await tester.pumpAndSettle();
    for (final weeks in [8, 52, 16]) {
      await _tapLabel(tester, '$weeks 周');
      expect(controller.trendsData?.windowWeeks, weeks);
    }
    await _scrollTo(tester, find.text('能力曲线 (Power / HR / Pace Curves)'));
    for (final days in [(42, '42d'), (365, '1y'), (90, '90d')]) {
      await _tapLabel(tester, days.$2);
      expect(controller.curveWindowDays, days.$1);
    }
    await _tapLabel(tester, '心率');
    await _tapLabel(tester, '配速');
    await _tapLabel(tester, '功率');
  });
}

Future<void> _tapLabel(WidgetTester tester, String label) async {
  final target = find.text(label);
  if (target.evaluate().isEmpty) {
    await _scrollTo(tester, target);
  } else {
    await tester.ensureVisible(target);
  }
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> _scrollTo(WidgetTester tester, Finder target) {
  final list = find
      .byWidgetPredicate(
        (widget) =>
            widget is Scrollable && widget.axisDirection == AxisDirection.down,
      )
      .first;
  return tester.scrollUntilVisible(target, 180, scrollable: list);
}
