import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'features/shell/app_shell.dart';
import 'repositories/deepseek_agent_repository.dart';
import 'repositories/intervals_sports_repository.dart';
import 'repositories/sports_repository.dart';
import 'services/deepseek_credentials.dart';
import 'services/intervals_account_store.dart';
import 'services/platform_capabilities.dart';
import 'state/agent_controller.dart';
import 'state/app_controller.dart';
import 'theme/sigma_theme.dart';

/// Root Flutter application wiring Sigma Dark-First Theme, Platform Capabilities,
/// Desktop Sidecar Lifecycle, Repositories, and Shell.
class SportsSigmaApp extends StatefulWidget {
  const SportsSigmaApp({super.key, this.controller, this.platformOverride});

  final AppController? controller;
  final TargetPlatform? platformOverride;

  @override
  State<SportsSigmaApp> createState() => _SportsSigmaAppState();
}

class _SportsSigmaAppState extends State<SportsSigmaApp> {
  late final AppController _controller;
  late final bool _ownsController;
  AppLifecycleListener? _lifecycleListener;

  @override
  void initState() {
    super.initState();
    if (widget.controller != null) {
      _controller = widget.controller!;
      _ownsController = false;
    } else {
      _ownsController = true;
      _controller = _createDefaultController(widget.platformOverride);
      _controller.initialize();
    }

    _lifecycleListener = AppLifecycleListener(
      onExitRequested: () async {
        await _controller.sidecarManager?.shutdown();
        return AppExitResponse.exit;
      },
    );
  }

  static AppController _createDefaultController(
    TargetPlatform? platformOverride,
  ) {
    final caps = PlatformCapabilities.detect(
      platformOverride: platformOverride,
    );
    const productionAndroid = bool.fromEnvironment(
      'SIGMA_ANDROID_PRODUCTION',
      defaultValue: kReleaseMode,
    );
    const productionMac = bool.fromEnvironment(
      'SIGMA_MACOS_PRODUCTION',
      defaultValue: kReleaseMode,
    );
    final platform = platformOverride ?? defaultTargetPlatform;
    if ((productionAndroid && platform == TargetPlatform.android) ||
        (productionMac && platform == TargetPlatform.macOS)) {
      final repository = IntervalsSportsRepository(
        accountStore: const IntervalsAccountStore(),
      );
      final credentials = DeepSeekCredentials(environmentKey: '');
      return AppController(
        capabilities: caps,
        sportsRepository: repository,
        intervalsRepository: repository,
        deepSeekCredentials: credentials,
        agentController: AgentController(
          repository: DeepSeekAgentRepository(
            credentials: credentials,
            sportsRepository: repository,
            isSampleData: false,
          ),
          welcomeText: '我是 DeepSeek Flash 训练教练。配置密钥后，可以从周看板或活动详情发起复盘。',
        ),
      );
    }

    final sportsRepo = DevSportsRepository();
    final credentials = caps.supportsAiCoach ? DeepSeekCredentials() : null;
    return AppController(
      capabilities: caps,
      sportsRepository: sportsRepo,
      isDevMode: true,
      deepSeekCredentials: credentials,
      agentController: credentials == null
          ? null
          : AgentController(
              repository: DeepSeekAgentRepository(
                credentials: credentials,
                sportsRepository: sportsRepo,
              ),
              welcomeText: '我是 DeepSeek Flash 训练教练。选中一个示例训练周或活动，即可开始复盘。',
            ),
    );
  }

  @override
  void dispose() {
    _lifecycleListener?.dispose();
    if (_ownsController) {
      _controller.sidecarManager?.shutdown();
      _controller.agentController?.dispose();
      _controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Sigma Sports · Weekly Dashboard',
      debugShowCheckedModeBanner: false,
      theme: SigmaTheme.build(platformOverride: widget.platformOverride),
      home: SigmaAppShell(controller: _controller),
    );
  }
}
