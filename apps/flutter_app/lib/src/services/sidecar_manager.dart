import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

enum SidecarLifecycleState {
  stopped,
  starting,
  ready,
  fallbackDemo,
}

/// Manages the macOS / Linux desktop sidecar lifecycle:
/// `sports-daemon --port 18420 --host 127.0.0.1 --data-dir <AppData>`
///
/// Probes `GET /api/v1/health` on startup and cleanly terminates the process
/// on application exit so no orphan daemon remains running.
class SidecarManager extends ChangeNotifier {
  SidecarManager({
    this.executableName = 'sports-daemon',
    this.host = '127.0.0.1',
    this.port = 18420,
    String? dataDir,
  }) : dataDir = dataDir ?? _defaultDataDir();

  final String executableName;
  final String host;
  final int port;
  final String dataDir;

  Process? _process;
  SidecarLifecycleState _state = SidecarLifecycleState.stopped;
  String _statusMessage = '未启动';

  SidecarLifecycleState get state => _state;
  String get statusMessage => _statusMessage;
  bool get isDaemonConnected => _state == SidecarLifecycleState.ready;
  Uri get baseUri => Uri.parse('http://$host:$port');

  List<String> get launchArgs => <String>[
        '--port',
        '$port',
        '--host',
        host,
        '--data-dir',
        dataDir,
      ];

  static String _defaultDataDir() {
    final home = Platform.environment['HOME'] ?? '/tmp';
    if (Platform.isMacOS) {
      return '$home/Library/Application Support/SportsSigma';
    }
    return '$home/.local/share/sports-sigma';
  }

  Future<bool> startAndProbe({
    Duration probeTimeout = const Duration(seconds: 2),
  }) async {
    _setState(SidecarLifecycleState.starting, '正在探测本机 Sidecar ($host:$port)…');

    // First check if a sidecar is already listening.
    if (await _probeHealth(timeout: const Duration(milliseconds: 600))) {
      _setState(SidecarLifecycleState.ready, '已连接本机 sports-daemon ($host:$port)');
      return true;
    }

    // Attempt to spawn local sidecar executable.
    try {
      _process = await Process.start(executableName, launchArgs);
      _process!.exitCode.then((code) {
        if (_state == SidecarLifecycleState.ready) {
          _setState(
            SidecarLifecycleState.fallbackDemo,
            'Sidecar 已退出 (code: $code)，切换至本地演示缓存',
          );
        }
      });

      final deadline = DateTime.now().add(probeTimeout);
      while (DateTime.now().isBefore(deadline)) {
        if (await _probeHealth(timeout: const Duration(milliseconds: 400))) {
          _setState(
            SidecarLifecycleState.ready,
            'Sidecar 已启动并就绪 ($host:$port)',
          );
          return true;
        }
        await Future<void>.delayed(const Duration(milliseconds: 200));
      }
    } catch (_) {
      // Binary not bundled/installed yet — gracefully fall back to local demo store.
    }

    _setState(
      SidecarLifecycleState.fallbackDemo,
      '未检测到本机 sports-daemon，已启用 Sigma 离线演示缓存（契约指向 $host:$port）',
    );
    return false;
  }

  Future<bool> _probeHealth({required Duration timeout}) async {
    final client = HttpClient()..connectionTimeout = timeout;
    try {
      final req = await client
          .getUrl(baseUri.resolve('/api/v1/health'))
          .timeout(timeout);
      final res = await req.close().timeout(timeout);
      await res.drain<void>();
      return res.statusCode == 200;
    } catch (_) {
      return false;
    } finally {
      client.close(force: true);
    }
  }

  Future<void> shutdown() async {
    final proc = _process;
    _process = null;
    if (proc == null) {
      _setState(SidecarLifecycleState.stopped, '已停止');
      return;
    }
    proc.kill(ProcessSignal.sigterm);
    try {
      await proc.exitCode.timeout(const Duration(seconds: 2));
    } catch (_) {
      proc.kill(ProcessSignal.sigkill);
    }
    _setState(SidecarLifecycleState.stopped, '已安全退出 Sidecar');
  }

  void _setState(SidecarLifecycleState next, String message) {
    _state = next;
    _statusMessage = message;
    notifyListeners();
  }
}
