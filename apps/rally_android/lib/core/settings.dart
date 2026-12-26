part of 'core.dart';

class Preferences extends StatefulWidget {
  const Preferences({super.key});
  @override
  State<Preferences> createState() => _Preferences();
}

class _Preferences extends State<Preferences> {
  final keys = List.generate(2, (_) => TextEditingController());
  final models = config.models
      .map((s) => TextEditingController(text: s))
      .toList();
  final clear = [false, false];
  int selected = config.provider;
  bool loading = false;
  @override
  void initState() {
    super.initState();
    device.invokeMethod<void>('private', true);
  }

  @override
  void dispose() {
    device.invokeMethod<void>('private', false);
    for (final c in [...keys, ...models]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> save() async {
    final names = models.map((m) => m.text.trim()).toList();
    for (int i = 0; i < 2; i++) {
      if (names[i].isEmpty) names[i] = defaults[i];
      if (!RegExp(r'^[a-zA-Z0-9_./:-]{1,110}$').hasMatch(names[i])) {
        toast(context, '请检查模型名称');
        return;
      }
      if (keys[i].text.trim().isNotEmpty &&
          !RegExp(r'^[!-~]+$').hasMatch(keys[i].text.trim())) {
        toast(context, '请检查 Key 中的空格或换行');
        return;
      }
    }
    setState(() => loading = true);
    try {
      await config.save(
        selected,
        names,
        List.generate(2, (i) {
          final value = keys[i].text.trim();
          return value.isNotEmpty
              ? value
              : clear[i]
              ? ''
              : null;
        }),
      );
      if (mounted) {
        Navigator.pop(context, true);
        toast(context, '已保存设置');
      }
    } catch (_) {
      if (mounted) {
        toast(context, '无法保存，请检查系统安全存储');
        setState(() => loading = false);
      }
    }
  }

  Widget provider(int i) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: context.panel([
      Row(
        children: [
          Expanded(
            child: Text(
              providers[i],
              style: context.face(17, context.ink, FontWeight.bold),
            ),
          ),
          context.badge(
            clear[i]
                ? '将清除'
                : config.keys[i]
                ? '已保存'
                : '未配置',
            color: clear[i]
                ? context.warn
                : config.keys[i]
                ? context.tint
                : context.grey,
          ),
        ],
      ),
      g16,
      TextField(
        controller: keys[i],
        obscureText: true,
        enableSuggestions: false,
        autocorrect: false,
        enableIMEPersonalizedLearning: false,
        decoration: InputDecoration(
          labelText: 'API Key',
          hintText: config.keys[i] ? '留空保留原 Key' : '粘贴自己的 Key',
          prefixIcon: const Icon(Icons.key),
        ),
      ),
      if (config.keys[i])
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: () => setState(() {
              keys[i].clear();
              clear[i] = !clear[i];
            }),
            child: Text(clear[i] ? '撤销清除' : '清除已存密钥'),
          ),
        ),
      if (!config.keys[i]) g16,
      TextField(
        controller: models[i],
        autocorrect: false,
        enableSuggestions: false,
        decoration: InputDecoration(
          labelText: '模型名称',
          hintText: defaults[i],
          suffixIcon: IconButton(
            tooltip: '恢复默认',
            icon: const Icon(Icons.restore),
            onPressed: () => models[i].text = defaults[i],
          ),
        ),
      ),
      g8,
      context.sub(Uri.parse(endpoints[i]).host),
    ]),
  );
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('模型设置')),
    body: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        context.heading('运动报告默认模型'),
        g8,
        context.sub(
          '跑步、骑行、周报和羽球点评使用所选模型。综合训练教练使用 DeepSeek Flash，共用这里的 DeepSeek 密钥。',
        ),
        g16,
        SegmentedButton<int>(
          showSelectedIcon: false,
          segments: [
            for (int i = 0; i < 2; i++)
              ButtonSegment(value: i, label: Text(providers[i])),
          ],
          selected: {selected},
          onSelectionChanged: (s) => setState(() => selected = s.first),
        ),
        g16,
        provider(0),
        provider(1),
        context.sub(
          '密钥加密保存在手机上。生成报告会发送所选训练或逐拍数据的文字摘要，不发送视频和原始骨架。使用你的模型账户额度。建议使用单独的限额密钥。',
        ),
        g24,
      ],
    ),
    bottomNavigationBar: SafeArea(
      minimum: const EdgeInsets.all(16),
      child: FilledButton(
        onPressed: loading ? null : save,
        child: const Text('保存设置'),
      ),
    ),
  );
}
