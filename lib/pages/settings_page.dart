import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/error/app_exception.dart';
import '../state/device_controller.dart';
import '../state/session_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import 'device_binding_dialog.dart';
import 'operation_log_page.dart';

class SettingsPage extends ConsumerStatefulWidget {
  const SettingsPage({super.key});

  @override
  ConsumerState<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends ConsumerState<SettingsPage> {
  String? _confirmUnbindId;
  bool _unbinding = false;

  Future<void> _refresh() =>
      ref.read(sessionProvider.notifier).refreshProfile();

  Future<void> _unbindDevice(String deviceId) async {
    if (_confirmUnbindId != deviceId) {
      setState(() => _confirmUnbindId = deviceId);
      return;
    }
    if (_unbinding) return;
    setState(() {
      _confirmUnbindId = null;
      _unbinding = true;
    });
    try {
      await ref.read(devicesProvider.notifier).unbindDevice(deviceId);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('已解除该设备与当前账户的绑定')));
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(friendlyError(error)),
          backgroundColor: AppColors.danger,
        ),
      );
    } finally {
      if (mounted) setState(() => _unbinding = false);
    }
  }

  Future<void> _confirmLogout() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('退出登录？'),
        content: const Text('退出后需要重新输入账号密码；服务器地址会被保留。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('退出登录'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await ref.read(sessionProvider.notifier).logout();
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionProvider);
    final user = session.user;
    final theme = Theme.of(context);
    final server = session.serverUrl;
    final devices = ref.watch(devicesProvider);
    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 30),
        children: [
          const SectionHeader('我的账户'),
          SurfaceCard(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Container(
                  width: 54,
                  height: 54,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [AppColors.aqua, AppColors.seed],
                    ),
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Text(
                    ((user?.displayName ?? user?.username ?? '访').isEmpty
                            ? '访'
                            : (user?.displayName ?? user?.username ?? '访')
                                  .substring(0, 1))
                        .toUpperCase(),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        user?.displayName ?? user?.username ?? '未登录',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        user == null ? '—' : '@${user.username}',
                        style: theme.textTheme.bodySmall,
                      ),
                      const SizedBox(height: 7),
                      StatusPill(
                        label: session.isAdmin ? '管理员' : '普通成员',
                        color: session.isAdmin
                            ? AppColors.warm
                            : AppColors.aqua,
                        compact: true,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          const SectionHeader('设备绑定', subtitle: '用 SN 绑定环境节点'),
          SurfaceCard(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (devices.devices.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text(
                      '还没有可用的设备。点击下方按钮，输入设备标签上的 SN 即可完成绑定。',
                      style: theme.textTheme.bodySmall?.copyWith(height: 1.5),
                    ),
                  )
                else
                  for (final device in devices.devices)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  device.name,
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  'SN ${device.sn.isEmpty ? '—' : device.sn}',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    fontFamily: 'monospace',
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          TextButton(
                            onPressed: _unbinding
                                ? null
                                : () => _unbindDevice(device.deviceId),
                            style: TextButton.styleFrom(
                              foregroundColor:
                                  _confirmUnbindId == device.deviceId
                                  ? AppColors.danger
                                  : theme.colorScheme.primary,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                              ),
                            ),
                            child: Text(
                              _confirmUnbindId == device.deviceId
                                  ? '再点一次确认'
                                  : '解绑',
                            ),
                          ),
                        ],
                      ),
                    ),
                const SizedBox(height: 8),
                FilledButton.tonalIcon(
                  onPressed: () => openDeviceBindingDialog(context),
                  icon: const Icon(Icons.add_link_rounded),
                  label: const Text('绑定新设备'),
                ),
                const SizedBox(height: 8),
                Text(
                  '解绑只移除当前账户与设备的关联，不会删除遥测或自动化数据。',
                  style: theme.textTheme.bodySmall?.copyWith(fontSize: 12),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          const SectionHeader('服务连接'),
          SurfaceCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            child: Column(
              children: [
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    Icons.dns_rounded,
                    color: theme.colorScheme.primary,
                  ),
                  title: const Text('服务器地址'),
                  subtitle: Text(
                    server,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Divider(
                  height: 1,
                  color: theme.colorScheme.outlineVariant.withValues(
                    alpha: 0.4,
                  ),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    Icons.sync_rounded,
                    color: theme.colorScheme.primary,
                  ),
                  title: const Text('实时通道'),
                  subtitle: Text('STOMP over WebSocket · 自动重连与断线快照补偿'),
                  trailing: const StatusPill(
                    label: '已配置',
                    color: AppColors.ok,
                    compact: true,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(
              '下拉可刷新账号信息。需要更换服务器地址时，请退出登录后在登录页修改。',
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: 12,
                height: 1.4,
              ),
            ),
          ),
          const SizedBox(height: 20),
          const SectionHeader('管理员功能'),
          if (session.isAdmin)
            SurfaceCard(
              padding: const EdgeInsets.all(4),
              child: ListTile(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                ),
                leading: Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: AppColors.warm.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: const Icon(
                    Icons.fact_check_rounded,
                    color: AppColors.warm,
                  ),
                ),
                title: const Text('操作日志'),
                subtitle: const Text('登录、配置修改、下发命令与自动化规则变更的审计记录'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const OperationLogPage()),
                ),
              ),
            )
          else
            SurfaceCard(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Icon(
                    Icons.lock_outline_rounded,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      '操作日志仅管理员可见。当前账号为普通成员。',
                      style: theme.textTheme.bodySmall?.copyWith(height: 1.4),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 20),
          const SectionHeader('关于'),
          SurfaceCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Column(
              children: [
                _InfoRow(label: '应用名称', value: 'SmartHomeHub 智能家居'),
                _InfoRow(label: '版本', value: '1.0.0（Phase 5）'),
                _InfoRow(label: '数据来源', value: 'ESP32 传感器 · REST + STOMP'),
                _InfoRow(label: '时区显示', value: '本地时间（Asia/Shanghai）'),
              ],
            ),
          ),
          const SizedBox(height: 24),
          OutlinedButton.icon(
            onPressed: session.busy ? null : _confirmLogout,
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.danger,
              side: BorderSide(color: AppColors.danger.withValues(alpha: 0.45)),
              minimumSize: const Size(double.infinity, 52),
            ),
            icon: const Icon(Icons.logout_rounded),
            label: Text(session.busy ? '处理中…' : '退出登录'),
          ),
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 88,
            child: Text(label, style: theme.textTheme.bodySmall),
          ),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: theme.textTheme.bodyMedium?.copyWith(fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}
