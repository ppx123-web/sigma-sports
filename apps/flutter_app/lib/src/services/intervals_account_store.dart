import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class IntervalsAccount {
  const IntervalsAccount({required this.athleteId, required this.apiKey});

  final String athleteId;
  final String apiKey;
}

class IntervalsAccountStore {
  const IntervalsAccountStore({
    this.storage = const FlutterSecureStorage(
      mOptions: MacOsOptions(
        accountName: 'run.sigma.sports.intervals',
        usesDataProtectionKeychain: false,
      ),
    ),
  });

  final FlutterSecureStorage storage;
  static const _key = 'intervals_account';

  Future<IntervalsAccount?> read() async {
    final value = await storage.read(key: _key);
    if (value == null) return null;
    final account = jsonDecode(value) as Map<String, dynamic>;
    return IntervalsAccount(
      athleteId: account['athlete_id'] as String,
      apiKey: account['api_key'] as String,
    );
  }

  Future<void> save(IntervalsAccount account) => storage.write(
    key: _key,
    value: jsonEncode({
      'athlete_id': account.athleteId,
      'api_key': account.apiKey,
    }),
  );

  Future<void> clear() => storage.delete(key: _key);
}
