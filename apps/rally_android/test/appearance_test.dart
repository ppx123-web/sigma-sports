import 'dart:math' as math;

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rally_review/core/appearance.dart';
import 'package:rally_review/core/core.dart';
import 'package:rally_review/core/light_tabs.dart';
import 'package:rally_review/main.dart';
import 'package:rally_review/sports/cycling/module.dart';
import 'package:sports_sigma_app/training.dart';

double contrast(Color a, Color b) {
  final x = a.computeLuminance(), y = b.computeLuminance();
  return (math.max(x, y) + .05) / (math.min(x, y) + .05);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test('unknown values fall back to the system and quick selections persist in order', () async {
    FlutterSecureStorage.setMockInitialValues({
      ThemePreference.storageKey: 'unknown',
      'settings': 'untouched',
    });
    final prefs = await ThemePreference.load();
    expect(prefs.value, ThemeMode.system);
    await Future.wait([
      prefs.select(ThemeMode.dark),
      prefs.select(ThemeMode.system),
      prefs.select(ThemeMode.light),
    ]);
    expect((await ThemePreference.load()).value, ThemeMode.light);
    expect(await vault.read(key: 'settings'), 'untouched');
  });

  testWidgets(
    'theme changes keep the active route and manual mode overrides the OS until reset',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final platform = tester.platformDispatcher;
      addTearDown(platform.clearPlatformBrightnessTestValue);
      platform.platformBrightnessTestValue = Brightness.light;
      final prefs = await ThemePreference.load();
      await tester.pumpWidget(
        SportsApp(
          appearance: prefs,
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => push(
                  context,
                  Scaffold(
                    body: Padding(
                      padding: const EdgeInsets.all(18),
                      child: AppearancePanel(prefs),
                    ),
                  ),
                ),
                child: const Text('设置'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('设置'));
      await tester.pumpAndSettle();
      final heading = find.text('外观');
      void expectMode(Brightness brightness) {
        expect(heading, findsOneWidget);
        final context = tester.element(heading);
        expect(Theme.of(context).brightness, brightness);
        expect(tester.widget<Text>(heading).style!.color, context.ink);
        expect(
          sportsOverlay(context).systemNavigationBarIconBrightness,
          brightness == Brightness.light ? Brightness.dark : Brightness.light,
        );
        for (final foreground in [
          context.ink,
          context.grey,
          context.tint,
          context.sky,
          context.warn,
          const CyclingModule().accent(context),
        ]) {
          for (final background in [context.bg, context.card, context.well]) {
            expect(
              contrast(foreground, background),
              greaterThanOrEqualTo(4.5),
              reason: '$foreground on $background',
            );
          }
        }
        expect(tester.takeException(), isNull);
      }

      expectMode(Brightness.light);
      platform.platformBrightnessTestValue = Brightness.dark;
      await tester.pumpAndSettle();
      expectMode(Brightness.dark);
      await tester.tap(find.text('亮色'));
      await tester.pumpAndSettle();
      expectMode(Brightness.light);
      expect((await ThemePreference.load()).value, ThemeMode.light);
      await tester.tap(find.text('暗色'));
      await tester.pumpAndSettle();
      platform.platformBrightnessTestValue = Brightness.light;
      await tester.pumpAndSettle();
      expectMode(Brightness.dark);
      await tester.tap(find.text('跟随系统'));
      await tester.pumpAndSettle();
      expectMode(Brightness.light);
      expect((await ThemePreference.load()).value, ThemeMode.system);
    },
  );

  testWidgets(
    'light navigation keeps the badge and tap targets in high contrast',
    (tester) async {
      tester.view.physicalSize = const Size(320, 680);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      var selected = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: sportsTheme(Brightness.light),
          home: MediaQuery(
            data: const MediaQueryData(
              highContrast: true,
              disableAnimations: true,
            ),
            child: StatefulBuilder(
              builder: (context, setState) => Scaffold(
                bottomNavigationBar: LightTabs(
                  tabs: const [
                    ('总览', Icons.home),
                    ('运动', Icons.sports),
                    ('趋势', Icons.show_chart),
                    ('教练', Icons.chat),
                    ('设置', Icons.settings),
                  ],
                  selected: selected,
                  pending: 2,
                  onSelect: (i) => setState(() => selected = i),
                ),
              ),
            ),
          ),
        ),
      );
      expect(find.byType(BackdropFilter), findsNothing);
      expect(find.bySemanticsLabel('运动，2 项任务进行中'), findsOneWidget);
      for (final label in ['运动', '设置', '总览']) {
        final control = find
            .ancestor(
              of: find.text(label),
              matching: find.byType(GestureDetector),
            )
            .first;
        final size = tester.getSize(control);
        expect(math.min(size.width, size.height), greaterThanOrEqualTo(44));
        await tester.tap(control);
        await tester.pumpAndSettle();
        expect(selected, ['总览', '运动', '趋势', '教练', '设置'].indexOf(label));
      }
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'the shared trend screen recolors in place when brightness changes',
    (tester) async {
      tester.view.physicalSize = const Size(390, 880);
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
      controller.selectDestination(PrimaryNavDestination.trends);
      final prefs = ThemePreference(ThemeMode.light);
      await tester.pumpWidget(
        SportsApp(
          appearance: prefs,
          home: Scaffold(body: TrendsScreen(controller: controller)),
        ),
      );
      await tester.pumpAndSettle();
      final title = find.textContaining('趋势与体能');
      final before = tester.widget<Text>(title).style!.color!;
      expect(contrast(before, Colors.white), greaterThan(4.5));
      await prefs.select(ThemeMode.dark);
      await tester.pumpAndSettle();
      final after = tester.widget<Text>(title).style!.color!;
      expect(contrast(after, Colors.black), greaterThan(4.5));
      expect(tester.takeException(), isNull);
    },
  );
}
