import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sports_sigma_app/src/features/settings/settings_screen.dart';
import 'package:sports_sigma_app/src/models/enums.dart';
import 'package:sports_sigma_app/src/repositories/sports_repository.dart';
import 'package:sports_sigma_app/src/services/platform_capabilities.dart';
import 'package:sports_sigma_app/src/state/app_controller.dart';
import 'package:sports_sigma_app/src/theme/sigma_theme.dart';

class _AccountController extends AppController {
  _AccountController()
    : super(
        capabilities: PlatformCapabilities.detect(
          platformOverride: TargetPlatform.android,
        ),
        sportsRepository: DevSportsRepository(),
      );

  @override
  bool get productionMode => true;

  @override
  String? connectedAthleteId;

  @override
  bool get isCheckingIntervalsAccount => false;

  @override
  bool get isConnectingIntervals => false;

  @override
  SyncStatus get syncStatus => SyncStatus.synced;

  @override
  String get syncBannerText => '已同步';

  @override
  DateTime? lastSyncedAt;

  String? requestedAthleteId;

  @override
  Future<void> connectIntervals({
    required String apiKey,
    String athleteId = '0',
  }) async {
    if (apiKey != 'testing-api-key') throw StateError('API Key 无效。');
    requestedAthleteId = athleteId;
    connectedAthleteId = 'i123';
    notifyListeners();
  }

  @override
  Future<void> triggerSync({String mode = 'manual'}) async {
    lastSyncedAt = DateTime(2026, 12, 7, 9);
    notifyListeners();
  }

  @override
  Future<void> disconnectIntervals() async {
    connectedAthleteId = null;
    lastSyncedAt = null;
    notifyListeners();
  }
}

void main() {
  testWidgets('production settings connects, refreshes and disconnects', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final controller = _AccountController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: SigmaTheme.build(platformOverride: TargetPlatform.android),
        home: Scaffold(
          body: ListenableBuilder(
            listenable: controller,
            builder: (context, child) => SettingsScreen(controller: controller),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Intervals.icu 账户'), findsOneWidget);
    expect(find.textContaining('Deep Link'), findsNothing);

    final field = find.byType(TextField);
    final connect = find.text('连接 Intervals.icu');
    expect(tester.widget<TextField>(field).obscureText, isTrue);
    expect(tester.widget<TextField>(field).controller!.text, isEmpty);

    await tester.enterText(field, 'incorrect-key');
    await tester.tap(connect);
    await tester.pumpAndSettle();
    expect(find.text('API Key 无效。'), findsOneWidget);

    await tester.enterText(field, ' testing-api-key ');
    await tester.tap(connect);
    await tester.pumpAndSettle();
    expect(controller.requestedAthleteId, '0');
    expect(find.text('运动员 i123'), findsOneWidget);
    expect(field, findsNothing);

    await tester.tap(find.text('刷新数据'));
    await tester.pumpAndSettle();
    expect(find.text('最近同步 2026-12-07 09:00'), findsOneWidget);

    await tester.tap(find.text('更新密钥'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(field).controller!.text, isEmpty);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('断开连接'));
    await tester.pumpAndSettle();
    expect(connect, findsOneWidget);
    expect(tester.widget<TextField>(field).controller!.text, isEmpty);
  });
}
