import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../state/session_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import 'operation_log_page.dart';

class SettingsPage extends ConsumerStatefulWidget {
  const SettingsPage({super.key});

  @override
  ConsumerState<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends ConsumerState<SettingsPage> {
  Future<void> _refresh() =>
      ref.read(sessionProvider.notifier).refreshProfile();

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
                _InfoRow(label: '应用名称', value: '栖境 · Smart Env Hub'),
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
