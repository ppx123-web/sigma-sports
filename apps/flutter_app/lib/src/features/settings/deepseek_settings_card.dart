import 'package:material_ui/material_ui.dart';

import '../../services/deepseek_credentials.dart';
import '../../theme/sigma_colors.dart';
import '../../theme/sigma_typography.dart';
import '../../widgets/sigma_card.dart';

class DeepSeekSettingsCard extends StatefulWidget {
  const DeepSeekSettingsCard({
    super.key,
    required this.credentials,
    this.usesTrainingData = false,
  });

  final DeepSeekCredentials credentials;
  final bool usesTrainingData;

  @override
  State<DeepSeekSettingsCard> createState() => _DeepSeekSettingsCardState();
}

class _DeepSeekSettingsCardState extends State<DeepSeekSettingsCard> {
  final _keyController = TextEditingController();
  late Future<DeepSeekKeySource> _keySource = widget.credentials.source();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _keyController.dispose();
    super.dispose();
  }

  Future<void> _updateKey({required bool remove}) async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      if (remove) {
        await widget.credentials.clear();
      } else {
        await widget.credentials.save(_keyController.text);
      }
      if (!mounted) return;
      _keyController.clear();
      setState(() => _keySource = widget.credentials.source());
    } on FormatException {
      if (mounted) setState(() => _error = '请输入有效的 DeepSeek API Key。');
    } catch (_) {
      if (mounted) setState(() => _error = '无法更新系统密钥存储。请检查访问权限后重试。');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SigmaCard(
      child: FutureBuilder<DeepSeekKeySource>(
        future: _keySource,
        builder: (context, snapshot) {
          final isSaved = snapshot.data == DeepSeekKeySource.settings;
          final status = snapshot.hasError
              ? '无法读取密钥来源'
              : switch (snapshot.data) {
                  DeepSeekKeySource.settings => '使用设置中保存的密钥',
                  DeepSeekKeySource.environment => '使用环境变量 DEEPSEEK_API_KEY',
                  DeepSeekKeySource.missing => '尚未配置 API Key',
                  null => '正在读取密钥来源…',
                };

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text('DeepSeek Flash', style: context.sigma.sectionTitle),
              const SizedBox(height: 6),
              Semantics(
                liveRegion: true,
                child: Text(status, style: context.sigma.bodySecondary),
              ),
              if (widget.usesTrainingData) ...<Widget>[
                const SizedBox(height: 8),
                Text(
                  '对话时，问题和所选的训练上下文会发送给 DeepSeek。',
                  style: context.sigma.caption,
                ),
              ],
              const SizedBox(height: 14),
              TextField(
                controller: _keyController,
                obscureText: true,
                enableSuggestions: false,
                enableIMEPersonalizedLearning: false,
                autocorrect: false,
                smartDashesType: SmartDashesType.disabled,
                smartQuotesType: SmartQuotesType.disabled,
                keyboardType: TextInputType.visiblePassword,
                textInputAction: TextInputAction.done,
                enabled: !_saving,
                onSubmitted: (_) => _updateKey(remove: false),
                decoration: InputDecoration(
                  labelText: 'DeepSeek API Key',
                  hintText: isSaved ? '输入新密钥以替换' : '输入密钥',
                  errorText: _error,
                  errorMaxLines: 2,
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  FilledButton(
                    onPressed: _saving ? null : () => _updateKey(remove: false),
                    child: Text(_saving ? '正在更新…' : '保存密钥'),
                  ),
                  if (isSaved)
                    OutlinedButton(
                      onPressed: _saving
                          ? null
                          : () => _updateKey(remove: true),
                      child: const Text('移除本地密钥'),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                '此处保存的密钥存入系统密钥存储，并优先于环境变量。',
                style: context.sigma.caption.copyWith(
                  color: context.sigma.textSecondary,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
