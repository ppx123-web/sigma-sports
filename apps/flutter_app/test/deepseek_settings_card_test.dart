import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sports_sigma_app/src/features/settings/deepseek_settings_card.dart';
import 'package:sports_sigma_app/src/services/deepseek_credentials.dart';

void main() {
  testWidgets('stores a hidden API key and restores the shell key on removal', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({});
    const shellKey = 'dev-environment-key';
    const settingsKey = 'dev-settings-key';
    final credentials = DeepSeekCredentials(environmentKey: shellKey);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: DeepSeekSettingsCard(credentials: credentials)),
      ),
    );
    await tester.pumpAndSettle();

    final field = find.byType(TextField);
    expect(tester.widget<TextField>(field).obscureText, isTrue);
    expect(tester.widget<TextField>(field).controller!.text, isEmpty);
    expect(find.text('使用环境变量 DEEPSEEK_API_KEY'), findsOneWidget);

    await tester.enterText(field, 'invalid key');
    await tester.tap(find.text('保存密钥'));
    await tester.pumpAndSettle();
    expect(find.text('请输入有效的 DeepSeek API Key。'), findsOneWidget);
    expect(await credentials.read(), shellKey);

    await tester.enterText(field, ' $settingsKey ');
    await tester.tap(find.text('保存密钥'));
    await tester.pumpAndSettle();
    expect(find.text('使用设置中保存的密钥'), findsOneWidget);
    expect(tester.widget<TextField>(field).controller!.text, isEmpty);
    expect(await credentials.read(), settingsKey);

    await tester.tap(find.text('移除本地密钥'));
    await tester.pumpAndSettle();
    expect(find.text('使用环境变量 DEEPSEEK_API_KEY'), findsOneWidget);
    expect(await credentials.read(), shellKey);
  });
}
