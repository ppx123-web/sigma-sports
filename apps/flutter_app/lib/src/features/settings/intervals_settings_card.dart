import 'package:material_ui/material_ui.dart';

import '../../models/enums.dart';
import '../../state/app_controller.dart';
import '../../theme/sigma_colors.dart';
import '../../theme/sigma_typography.dart';
import '../../utils/formatters.dart';
import '../../widgets/sigma_card.dart';

class IntervalsSettingsCard extends StatefulWidget {
  const IntervalsSettingsCard({super.key, required this.controller});

  final AppController controller;

  @override
  State<IntervalsSettingsCard> createState() => _IntervalsSettingsCardState();
}

class _IntervalsSettingsCardState extends State<IntervalsSettingsCard> {
  final _keyController = TextEditingController();
  bool _replacingKey = false;
  bool _busy = false;
  String? _error;

  bool get _locked =>
      _busy ||
      widget.controller.isCheckingIntervalsAccount ||
      widget.controller.isConnectingIntervals ||
      widget.controller.syncStatus == SyncStatus.syncing;

  @override
  void dispose() {
    _keyController.dispose();
    super.dispose();
  }

  Future<void> _connect() async {
    if (_locked) return;
    final key = _keyController.text.trim();
    if (key.isEmpty) {
      setState(() => _error = '请输入 Intervals.icu API Key。');
      return;
    }
    FocusScope.of(context).unfocus();
    await _runAccountAction(() async {
      await widget.controller.connectIntervals(apiKey: key);
      if (mounted) _closeEditor();
    });
  }

  Future<void> _runAccountAction(Future<void> Function() action) async {
    if (_locked) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } on StateError catch (error) {
      if (mounted) setState(() => _error = error.message.toString());
    } catch (_) {
      if (mounted) setState(() => _error = '操作失败，请稍后重试。');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _closeEditor() {
    _keyController.clear();
    setState(() {
      _replacingKey = false;
      _error = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final athleteId = controller.connectedAthleteId;
    final lastSync = controller.lastSyncedAt?.toLocal();
    final checkingAccount = controller.isCheckingIntervalsAccount;

    return SigmaCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text('Intervals.icu 账户', style: context.sigma.sectionTitle),
          const SizedBox(height: 8),
          if (checkingAccount) ...<Widget>[
            Semantics(
              liveRegion: true,
              child: Text('正在读取账户…', style: context.sigma.bodySecondary),
            ),
          ] else if (athleteId != null) ...<Widget>[
            Text('运动员 $athleteId', style: context.sigma.body),
            const SizedBox(height: 6),
            Semantics(
              liveRegion: true,
              child: Text(
                controller.syncBannerText,
                style: controller.syncStatus == SyncStatus.error
                    ? context.sigma.body.copyWith(
                        color: context.sigma.statusFatigue,
                      )
                    : context.sigma.bodySecondary,
              ),
            ),
            if (lastSync != null)
              Text(
                '最近同步 ${SigmaFormatters.formatIsoDate(lastSync)} '
                '${SigmaFormatters.formatTimeHm(lastSync)}',
                style: context.sigma.caption,
              ),
            const SizedBox(height: 14),
          ] else if (controller.syncStatus == SyncStatus.error) ...<Widget>[
            Text(
              controller.syncBannerText,
              style: context.sigma.bodySecondary,
            ),
            const SizedBox(height: 10),
          ],
          if (!checkingAccount &&
              (athleteId == null || _replacingKey)) ...<Widget>[
            Text(
              '打开 intervals.icu/settings，在「Developer Settings」复制自己的 API Key。',
              style: context.sigma.bodySecondary,
            ),
            const SizedBox(height: 12),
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
              enabled: !_locked,
              onSubmitted: (_) => _connect(),
              decoration: const InputDecoration(
                labelText: 'Intervals.icu API Key',
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                FilledButton(
                  onPressed: _locked ? null : _connect,
                  child: Text(
                    _locked
                        ? '正在连接…'
                        : _replacingKey
                        ? '保存新密钥'
                        : '连接 Intervals.icu',
                  ),
                ),
                if (_replacingKey)
                  TextButton(
                    onPressed: _locked ? null : _closeEditor,
                    child: const Text('取消'),
                  ),
              ],
            ),
          ] else if (!checkingAccount)
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                FilledButton.icon(
                  icon: const Icon(Icons.refresh_rounded, size: 16),
                  onPressed: _locked
                      ? null
                      : () => _runAccountAction(controller.triggerSync),
                  label: const Text('刷新数据'),
                ),
                OutlinedButton(
                  onPressed: _locked
                      ? null
                      : () => setState(() {
                          _replacingKey = true;
                          _error = null;
                        }),
                  child: const Text('更新密钥'),
                ),
                TextButton(
                  onPressed: _locked
                      ? null
                      : () => _runAccountAction(controller.disconnectIntervals),
                  child: const Text('断开连接'),
                ),
              ],
            ),
          if (_error case final message?) ...<Widget>[
            const SizedBox(height: 8),
            Semantics(
              liveRegion: true,
              child: Text(
                message,
                style: context.sigma.caption.copyWith(
                  color: context.sigma.statusFatigue,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
