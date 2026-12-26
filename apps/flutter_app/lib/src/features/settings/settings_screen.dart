import 'package:material_ui/material_ui.dart';

import '../../routing/deep_link_router.dart';
import '../../state/app_controller.dart';
import '../../theme/sigma_colors.dart';
import '../../theme/sigma_theme.dart';
import '../../theme/sigma_typography.dart';
import '../../utils/formatters.dart';
import '../../widgets/sigma_card.dart';
import 'deepseek_settings_card.dart';
import 'intervals_settings_card.dart';

/// Section 2.1 & 3.1: Settings, Sidecar Sync Status, Deep Links & Write Audit Log.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, required this.controller});

  final AppController controller;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final TextEditingController _deepLinkCtrl = TextEditingController(
    text: 'sportsapp://weeks/2026-12-07',
  );

  @override
  void dispose() {
    _deepLinkCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.controller;
    final tab = ctrl.settingsTab;
    final credentials = ctrl.deepSeekCredentials;

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 32),
      children: <Widget>[
        Wrap(
          spacing: 12,
          runSpacing: 8,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: <Widget>[
            Text(
              ctrl.productionMode ? '设置' : '同步、设置与审计 (Settings & Audit)',
              style: context.sigma.pageTitle,
            ),
            SegmentedButton<SettingsTab>(
              segments: <ButtonSegment<SettingsTab>>[
                ButtonSegment<SettingsTab>(
                  value: SettingsTab.sync,
                  label: Text(
                    ctrl.productionMode
                        ? '账户与同步'
                        : ctrl.isDevMode
                        ? '连接与数据'
                        : '同步与连接',
                  ),
                ),
                const ButtonSegment<SettingsTab>(
                  value: SettingsTab.audit,
                  label: Text('审计日志'),
                ),
              ],
              selected: <SettingsTab>{tab},
              onSelectionChanged: (s) => ctrl.selectSettingsTab(s.first),
            ),
          ],
        ),
        const SizedBox(height: SigmaSpacing.sectionGap),
        if (tab == SettingsTab.sync) ...<Widget>[
          if (ctrl.productionMode) ...<Widget>[
            IntervalsSettingsCard(controller: ctrl),
            if (credentials != null) const SizedBox(height: 16),
          ],
          if (credentials != null) ...<Widget>[
            DeepSeekSettingsCard(
              key: ObjectKey(credentials),
              credentials: credentials,
              usesTrainingData: ctrl.productionMode,
            ),
            if (!ctrl.productionMode) const SizedBox(height: 16),
          ],
          if (!ctrl.productionMode) ...<Widget>[
            if (ctrl.isDevMode)
              _buildLocalDataCard(ctrl)
            else
              _buildSyncAndSidecarCard(ctrl),
            const SizedBox(height: 16),
            _buildDeepLinkTesterCard(ctrl),
          ],
        ] else
          _buildAuditCard(ctrl),
      ],
    );
  }

  Widget _buildLocalDataCard(AppController ctrl) {
    return SigmaCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text('运动数据', style: context.sigma.sectionTitle),
          const SizedBox(height: 14),
          _infoRow('运行模式', '开发模式'),
          _infoRow('数据来源', '本地示例数据'),
          _infoRow('已加载周数', '${ctrl.weeks.length} 周'),
        ],
      ),
    );
  }

  Widget _buildSyncAndSidecarCard(AppController ctrl) {
    final sidecar = ctrl.sidecarManager;
    final lastSynced = ctrl.lastSyncedAt == null
        ? '尚未完成同步'
        : '${SigmaFormatters.formatIsoDate(ctrl.lastSyncedAt!)} '
              '${SigmaFormatters.formatTimeHm(ctrl.lastSyncedAt!)}';

    return SigmaCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Text('数据同步与后端连接', style: context.sigma.sectionTitle),
              const Spacer(),
              SigmaSyncIndicator(
                status: ctrl.syncStatus,
                label: ctrl.syncBannerText,
                onRefresh: () => ctrl.triggerSync(mode: 'manual'),
              ),
            ],
          ),
          const SizedBox(height: 14),
          _infoRow('Repository 实现', ctrl.sportsRepository.modeLabel),
          _infoRow('最近同步时间', lastSynced),
          _infoRow('已缓存历史周数', '${ctrl.weeks.length} 周 (SQLite Lazy Window)'),
          if (sidecar != null) ...<Widget>[
            Divider(height: 22, color: context.sigma.hairlineBorder),
            Text('桌面 Sidecar 生命周期', style: context.sigma.sectionTitle),
            const SizedBox(height: 8),
            _infoRow(
              '启动命令',
              '${sidecar.executableName} ${sidecar.launchArgs.join(' ')}',
            ),
            _infoRow('健康探测', '${sidecar.baseUri}/api/v1/health'),
            _infoRow('当前状态', sidecar.statusMessage),
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              children: <Widget>[
                OutlinedButton.icon(
                  onPressed: () => sidecar.startAndProbe(),
                  icon: const Icon(Icons.radar_rounded, size: 15),
                  label: const Text('重新探测 Sidecar'),
                ),
                FilledButton.icon(
                  onPressed: () => ctrl.triggerSync(mode: 'on_launch'),
                  icon: const Icon(Icons.sync_rounded, size: 15),
                  label: const Text('触发 on_launch 增量同步'),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildDeepLinkTesterCard(AppController ctrl) {
    const samples = <String>[
      'sportsapp://weeks',
      'sportsapp://weeks/2026-12-07',
      'sportsapp://activities/act_20261205_threshold_run',
      'sportsapp://trends',
      'sportsapp://agent/chat?week_start=2026-12-07',
      'sportsapp://settings/audit',
    ];

    return SigmaCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            'Deep Link 统一路由 (sportsapp://)',
            style: context.sigma.sectionTitle,
          ),
          const SizedBox(height: 10),
          Row(
            children: <Widget>[
              Expanded(
                child: TextField(
                  controller: _deepLinkCtrl,
                  decoration: const InputDecoration(
                    labelText: '输入或选择 Deep Link URI',
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              FilledButton(
                onPressed: () => ctrl.handleDeepLink(_deepLinkCtrl.text),
                child: const Text('跳转'),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: samples.map((uri) {
              return SigmaPill(
                label: uri,
                color: context.sigma.zone2,
                onTap: () {
                  _deepLinkCtrl.text = uri;
                  ctrl.handleDeepLink(uri);
                },
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildAuditCard(AppController ctrl) {
    final logs = ctrl.auditLogs;
    return SigmaCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  ctrl.isDevMode ? '本地写入审计日志' : '写透审计日志',
                  style: context.sigma.sectionTitle,
                ),
              ),
              Text('共 ${logs.length} 条记录', style: context.sigma.caption),
            ],
          ),
          const SizedBox(height: 14),
          if (logs.isEmpty)
            Text('暂无写操作记录。', style: context.sigma.bodySecondary)
          else
            ...logs.map((entry) {
              final isAgent = entry.actor == 'agent';
              return Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: context.sigma.surfaceSecondary,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: context.sigma.hairlineBorder),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        SigmaPill(
                          label: isAgent ? 'AI AGENT' : 'USER',
                          color: isAgent
                              ? context.sigma.accentAcid
                              : context.sigma.accentForest,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            entry.target,
                            style: context.sigma.compactMetric,
                          ),
                        ),
                        Text(
                          '${SigmaFormatters.formatIsoDate(entry.timestamp)} '
                          '${SigmaFormatters.formatTimeHm(entry.timestamp)}',
                          style: context.sigma.caption,
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(entry.summary, style: context.sigma.bodySecondary),
                    const SizedBox(height: 4),
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            entry.action,
                            style: context.sigma.caption,
                          ),
                        ),
                        Text(
                          entry.status,
                          style: context.sigma.caption.copyWith(
                            color: context.sigma.accentForest,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _infoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SizedBox(
            width: 120,
            child: Text(label, style: context.sigma.caption),
          ),
          Expanded(child: Text(value, style: context.sigma.tableNumber)),
        ],
      ),
    );
  }
}
