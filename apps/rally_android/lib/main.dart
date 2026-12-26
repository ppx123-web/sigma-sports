import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'core/appearance.dart';
import 'core/core.dart';
import 'shell/shell.dart';
import 'sports/badminton/badminton.dart' as badminton;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final appearance = await ThemePreference.load();
  runApp(
    SportsApp(
      appearance: appearance,
      home: SportsShell(appearance: appearance),
    ),
  );
}

class SportsApp extends StatelessWidget {
  const SportsApp({super.key, required this.appearance, required this.home});
  final ThemePreference appearance;
  final Widget home;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<ThemeMode>(
    valueListenable: appearance,
    child: home,
    builder: (context, mode, child) => MaterialApp(
      title: 'Sigma Sports',
      debugShowCheckedModeBanner: false,
      theme: sportsTheme(Brightness.light),
      darkTheme: sportsTheme(Brightness.dark),
      themeMode: mode,
      themeAnimationDuration: Duration.zero,
      builder: (context, navigator) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: sportsOverlay(context),
        child: navigator!,
      ),
      home: child,
    ),
  );
}

// Android starts a second Flutter engine by the original root entry point.
@pragma('vm:entry-point')
Future<void> queueMain() => badminton.startWorker();
