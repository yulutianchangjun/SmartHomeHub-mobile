import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../state/realtime_controller.dart';
import '../theme/app_theme.dart';
import 'common.dart';

class RealtimeBadge extends ConsumerWidget {
  const RealtimeBadge({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(realtimeProvider);
    final (color, label) = switch (state.phase) {
      RealtimePhase.connected => (AppColors.ok, '实时'),
      RealtimePhase.connecting => (AppColors.warm, '连接中'),
      RealtimePhase.reconnecting => (AppColors.warm, '重连中'),
      RealtimePhase.authFailed => (AppColors.danger, '需登录'),
      RealtimePhase.idle => (const Color(0xFF8B8B8B), '未连接'),
    };
    return Padding(
      padding: const EdgeInsets.only(right: 12),
      child: InkWell(
        borderRadius: BorderRadius.circular(30),
        onTap: () => showModalBottomSheet<void>(
          context: context,
          showDragHandle: true,
          builder: (_) => const _RealtimeSheet(),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 6),
          child: StatusPill(label: label, color: color, compact: true),
        ),
      ),
    );
  }
}

class _RealtimeSheet extends ConsumerWidget {
  const _RealtimeSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(realtimeProvider);
    final theme = Theme.of(context);
    final (title, detail) = switch (state.phase) {
      RealtimePhase.connected => ('实时通道已连接', '设备状态、遥测与控制结果会即时更新。'),
      RealtimePhase.connecting => ('正在连接实时通道', '连接成功后自动订阅服务端事件。'),
      RealtimePhase.reconnecting => ('实时通道重连中', '稍后会自动重试；当前可下拉刷新获取最新数据。'),
      RealtimePhase.authFailed => ('实时认证失败', '请重新登录后再继续。'),
      RealtimePhase.idle => ('实时通道未连接', '登录后自动建立连接。'),
    };
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 0, 22, 26),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.wifi_tethering_rounded,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 10),
                Text(
                  title,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              detail,
              style: theme.textTheme.bodyMedium?.copyWith(height: 1.5),
            ),
            if (state.lastError != null &&
                state.phase != RealtimePhase.connected) ...[
              const SizedBox(height: 12),
              Text(
                state.lastError!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ],
            const SizedBox(height: 18),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (state.attempt > 0)
                  StatusPill(
                    label: '第 ${state.attempt} 次重试',
                    color: AppColors.warm,
                    compact: true,
                  ),
                if (state.epoch != null)
                  StatusPill(
                    label: '事件 #${state.lastSequence}',
                    color: AppColors.aqua,
                    compact: true,
                  ),
                StatusPill(
                  label: '快照同步 ${state.resyncToken}',
                  color: theme.colorScheme.primary,
                  compact: true,
                ),
              ],
            ),
            if (state.protocolUnsupported) ...[
              const SizedBox(height: 12),
              const InlineError(
                message: '实时事件协议版本不兼容，已回退到定时刷新快照。',
                compact: true,
              ),
            ],
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () {
                  ref.read(realtimeProvider.notifier).reconnectNow();
                  Navigator.of(context).pop();
                },
                icon: const Icon(Icons.sync_rounded),
                label: const Text('立即重新连接'),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '连接断开后按 1 / 2 / 4 / 8 / 16 / 30 秒退避重试（±20% 抖动）。每次重连成功都会重新拉取 REST 快照。',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                height: 1.45,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
