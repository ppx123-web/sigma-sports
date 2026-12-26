part of 'core.dart';

typedef Json = Map<String, dynamic>;
const device = MethodChannel('rally/device');
const vault = FlutterSecureStorage();
const providers = ['DeepSeek Flash', 'OpenAI'];
const defaults = ['deepseek-flash', 'gpt-5-mini'];
const endpoints = [
  'https://api.deepseek.com/chat/completions',
  'https://api.openai.com/v1/chat/completions',
];

class Problem implements Exception {
  final String message;
  const Problem(this.message);
}

String explain(Object error) {
  if (error is Problem) return error.message;
  if (error is PlatformException) return error.message ?? '无法访问手机存储';
  if (error is TimeoutException) return '请求超时，请检查网络后重试';
  return '处理失败，请检查视频、复盘文件和手机剩余空间。';
}

class Config {
  int provider = 0;
  List<String> models = [...defaults];
  List<bool> keys = [false, false];
  Future<void> load() async {
    final saved = await vault.read(key: 'settings');
    if (saved != null) {
      final v = jsonDecode(saved);
      provider = v['provider'] == 1 ? 1 : 0;
      models = List<String>.from(v['models']);
      // Discard the pre-1.2 server preference without touching either token.
      if (v.containsKey('host')) {
        await vault.write(
          key: 'settings',
          value: jsonEncode({'provider': provider, 'models': models}),
        );
      }
    }
    for (var i = 0; i < 2; i++) {
      keys[i] = await vault.containsKey(key: 'token$i');
    }
  }

  Future<void> save(
    int selected,
    List<String> names,
    List<String?> newKeys,
  ) async {
    for (var i = 0; i < 2; i++) {
      final key = newKeys[i];
      if (key == null) continue;
      if (key.isEmpty) {
        await vault.delete(key: 'token$i');
      } else {
        await vault.write(key: 'token$i', value: key);
      }
      keys[i] = key.isNotEmpty;
    }
    await vault.write(
      key: 'settings',
      value: jsonEncode({'provider': selected, 'models': names}),
    );
    provider = selected;
    models = names;
  }
}

final config = Config();
dynamic parseBytes(Uint8List bytes) => jsonDecode(utf8.decode(bytes));

Future<String> requestAnalysis(
  int provider,
  String model,
  String role,
  Json summary, {
  http.Client Function()? clientFactory,
}) async {
  final key = await vault.read(key: 'token$provider');
  if (key == null || key.isEmpty) throw const Problem('请先保存所选模型的 API Key');
  final payload = {
    'model': model,
    'stream': false,
    'response_format': {'type': 'json_object'},
    'messages': [
      {'role': 'system', 'content': role},
      {'role': 'user', 'content': jsonEncode(summary)},
    ],
    if (provider == 0) ...{
      'thinking': {'type': 'disabled'},
      'max_tokens': 3200,
    } else ...{
      'store': false,
      'max_completion_tokens': 6500,
    },
  };
  final req = http.Request('POST', Uri.parse(endpoints[provider]))
    ..followRedirects = false
    ..headers.addAll({
      'Authorization': 'Bearer $key',
      'Content-Type': 'application/json',
    })
    ..bodyBytes = utf8.encode(jsonEncode(payload));
  final client = clientFactory?.call() ?? http.Client();
  try {
    final res = await client.send(req).timeout(const Duration(seconds: 100));
    if (res.statusCode != 200) {
      throw Problem(switch (res.statusCode) {
        401 || 403 => '密钥无效或无模型权限，请检查所选服务和 Key',
        402 || 429 => '额度不足或请求过于频繁，请检查账户后重试',
        400 || 404 || 422 => '模型名称或参数不支持，请检查模型设置',
        _ => '模型服务暂不可用（${res.statusCode}）',
      });
    }
    final body = await res.stream
        .bytesToString(utf8)
        .timeout(const Duration(seconds: 45));
    final text = jsonDecode(body)['choices'][0]['message']['content'];
    if (text is! String || text.trim().isEmpty) {
      throw const Problem('模型没有返回正文，请稍后重试');
    }
    return text.trim();
  } on Problem {
    rethrow;
  } on TimeoutException {
    throw const Problem('模型响应超时，请稍后重试');
  } catch (_) {
    throw const Problem('无法完成模型请求，请检查网络和模型设置');
  } finally {
    client.close();
  }
}
