import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sports_sigma_app/src/app.dart';
import 'package:sports_sigma_app/src/features/shell/app_shell.dart';
import 'package:sqflite/sqflite.dart'
    show databaseFactory, databaseFactorySqflitePlugin;

void main() {
  testWidgets('macOS production opens without an account or sample data', (
    tester,
  ) async {
    // Widget tests on Linux do not run the macOS plugin registrant.
    databaseFactory = databaseFactorySqflitePlugin;
    FlutterSecureStorage.setMockInitialValues({});
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const SportsSigmaApp(platformOverride: TargetPlatform.macOS),
    );
    await tester.pumpAndSettle();
    final controller = tester
        .widget<SigmaAppShell>(find.byType(SigmaAppShell))
        .controller;
    expect(controller.productionMode, isTrue);
    expect(controller.connectedAthleteId, isNull);
    expect(controller.weeks, isEmpty);
    expect(controller.isDevMode, isFalse);
    expect(find.text('前往设置'), findsOneWidget);
    await tester.tap(find.text('前往设置'));
    await tester.pumpAndSettle();
    expect(find.text('账户与同步'), findsOneWidget);
    expect(tester.takeException(), isNull);
  }, skip: !const bool.fromEnvironment('SIGMA_MACOS_PRODUCTION'));
}
