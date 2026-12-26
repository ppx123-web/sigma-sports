import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

enum DeepSeekKeySource { settings, environment, missing }

class DeepSeekCredentials {
  DeepSeekCredentials({
    FlutterSecureStorage? storage,
    String? environmentKey,
    this._storageKey = 'deepseek_api_key',
  }) : _storage =
           storage ??
           const FlutterSecureStorage(
             mOptions: MacOsOptions(
               accountName: 'run.sigma.sports.deepseek',
               usesDataProtectionKeychain: false,
             ),
           ),
       _environmentKey = (environmentKey ?? Platform.environment[_envName])
           ?.trim();

  static const _envName = 'DEEPSEEK_API_KEY';
  final String _storageKey;
  final FlutterSecureStorage _storage;
  final String? _environmentKey;

  Future<String?> _readSavedKey() async {
    try {
      final key = (await _storage.read(key: _storageKey))?.trim();
      return key == null || key.isEmpty ? null : key;
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  Future<String?> read() async =>
      await _readSavedKey() ??
      (_environmentKey?.isNotEmpty == true ? _environmentKey : null);

  Future<DeepSeekKeySource> source() async {
    if (await _readSavedKey() != null) return DeepSeekKeySource.settings;
    return _environmentKey?.isNotEmpty == true
        ? DeepSeekKeySource.environment
        : DeepSeekKeySource.missing;
  }

  Future<void> save(String value) async {
    final key = value.trim();
    if (key.isEmpty || key.contains(RegExp(r'\s'))) {
      throw const FormatException('请输入有效的 DeepSeek API Key。');
    }
    await _storage.write(key: _storageKey, value: key);
  }

  Future<void> clear() => _storage.delete(key: _storageKey);
}
