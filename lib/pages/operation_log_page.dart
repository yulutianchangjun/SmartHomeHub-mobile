import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/models.dart';
import '../state/operation_log_controller.dart';
import '../state/session_controller.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';
import '../widgets/common.dart';

const _actions = <String, String>{
  'LOGIN_SUCCESS': '登录成功',
  'LOGIN_FAILURE': '登录失败',
  'UPDATE_CONFIG': '修改设备配置',
  'CREATE_COMMAND': '下发命令',
  'CREATE_RULE': '创建规则',
  'UPDATE_RULE': '更新规则',
  'DELETE_RULE': '删除规则',
};

const _resourceTypes = <String, String>{
  'AUTH': '身份认证',
  'DEVICE_CONFIG': '设备配置',
  'COMMAND': '设备命令',
  'AUTOMATION_RULE': '自动化规则',
};

String operationActionLabel(String action) => _actions[action] ?? action;

String operationResourceLabel(String type) => _resourceTypes[type] ?? type;

class OperationLogPage extends ConsumerStatefulWidget {
  const OperationLogPage({super.key});

  @override
  ConsumerState<OperationLogPage> createState() => _OperationLogPageState();
}

class _OperationLogPageState extends ConsumerState<OperationLogPage> {
  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (mounted && ref.read(sessionProvider).isAdmin) {
        ref.read(operationLogProvider.notifier).load();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionProvider);
    final state = ref.watch(operationLogProvider);
    final controller = ref.read(operationLogProvider.notifier);
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('操作日志'),
        actions: [
          IconButton(
            tooltip: '刷新',
            onPressed: state.loading ? null : controller.load,
            icon: const Icon(Icons.refresh_rounded),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: !session.isAdmin
          ? const EmptyState(
              icon: Icons.lock_outline_rounded,
              title: '仅管理员可查看',
              message: '当前账号没有查看操作审计日志的权限。',
            )
          : RefreshIndicator(
              onRefresh: controller.load,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
                children: [
                  Text(
                    '谁在什么时候做了什么、结果如何，都留有记录。',
                    style: theme.textTheme.bodySmall?.copyWith(height: 1.4),
                  ),
                  const SizedBox(height: 12),
                  _FilterCard(
                    state: state,
                    onAction: (value) => controller.setFilters(
                      action: value,
                      resourceType: state.resourceType,
                      result: state.result,
                    ),
                    onResource: (value) => controller.setFilters(
                      action: state.action,
                      resourceType: value,
                      result: state.result,
                    ),
                    onResult: (value) => controller.setFilters(
                      action: state.action,
                      resourceType: state.resourceType,
                      result: value,
                    ),
                    onClear: state.hasFilter ? controller.clearFilters : null,
                  ),
                  const SizedBox(height: 12),
                  if (state.error != null) ...[
                    InlineError(
                      message: state.error!,
                      onRetry: controller.load,
                    ),
                    const SizedBox(height: 10),
                  ],
                  if (state.loading && state.items.isEmpty)
                    const LoadingBlock(message: '正在读取操作日志…')
                  else if (state.items.isEmpty && state.error == null)
                    EmptyState(
                      icon: Icons.fact_check_outlined,
                      title: state.hasFilter ? '没有符合条件的记录' : '暂无操作日志',
                      message: state.hasFilter
                          ? '换一组筛选条件，或清除筛选查看全部记录。'
                          : '登录、配置修改、命令下发与规则变更会记录在这里。',
                    )
                  else ...[
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Text(
                        '共 ${state.total} 条记录 · 第 ${state.page}/${state.totalPages < 1 ? 1 : state.totalPages} 页',
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                    const SizedBox(height: 8),
                    for (final log in state.items)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 9),
                        child: _OperationLogCard(log: log),
                      ),
                    if (state.loadingMore)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 12),
                        child: Center(
                          child: CircularProgressIndicator(strokeWidth: 2.4),
                        ),
                      )
                    else if (state.hasMore)
                      Center(
                        child: TextButton(
                          onPressed: controller.loadMore,
                          child: const Text('加载更多'),
                        ),
                      ),
                  ],
                ],
              ),
            ),
    );
  }
}

class _FilterCard extends StatelessWidget {
  const _FilterCard({
    required this.state,
    required this.onAction,
    required this.onResource,
    required this.onResult,
    required this.onClear,
  });

  final OperationLogState state;
  final ValueChanged<String?> onAction;
  final ValueChanged<String?> onResource;
  final ValueChanged<String?> onResult;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SurfaceCard(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.tune_rounded,
                size: 17,
                color: theme.colorScheme.primary,
              ),
              const SizedBox(width: 6),
              Text(
                '筛选',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const Spacer(),
              if (onClear != null)
                TextButton(
                  onPressed: onClear,
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  child: const Text('清除筛选'),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _FilterDropdown(
                icon: Icons.bolt_rounded,
                value: state.action ?? '',
                items: {'': '全部操作', ..._actions},
                onChanged: onAction,
              ),
              _FilterDropdown(
                icon: Icons.category_outlined,
                value: state.resourceType ?? '',
                items: {'': '全部资源', ..._resourceTypes},
                onChanged: onResource,
              ),
              _FilterDropdown(
                icon: Icons.verified_outlined,
                value: state.result ?? '',
                items: const {'': '全部结果', 'SUCCESS': '成功', 'FAILURE': '失败'},
                onChanged: onResult,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _FilterDropdown extends StatelessWidget {
  const _FilterDropdown({
    required this.icon,
    required this.value,
    required this.items,
    required this.onChanged,
  });

  final IconData icon;
  final String value;
  final Map<String, String> items;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.only(left: 9, right: 4),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(11),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(width: 3),
          DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              value: value,
              isDense: true,
              borderRadius: BorderRadius.circular(12),
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurface,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 8),
              icon: const Icon(Icons.expand_more_rounded, size: 18),
              items: [
                for (final entry in items.entries)
                  DropdownMenuItem(value: entry.key, child: Text(entry.value)),
              ],
              onChanged: (next) =>
                  onChanged(next == null || next.isEmpty ? null : next),
            ),
          ),
        ],
      ),
    );
  }
}

class _OperationLogCard extends StatelessWidget {
  const _OperationLogCard({required this.log});

  final OperationLog log;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final success = log.result == 'SUCCESS';
    final detail = log.detail;
    return SurfaceCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: (success ? AppColors.ok : AppColors.danger).withValues(
                    alpha: 0.12,
                  ),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  success ? Icons.check_rounded : Icons.close_rounded,
                  size: 19,
                  color: success ? AppColors.ok : AppColors.danger,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      operationActionLabel(log.action),
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${log.username} · ${formatFullTime(log.createdAt)}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 11.5,
                      ),
                    ),
                  ],
                ),
              ),
              StatusPill(
                label: success ? '成功' : '失败',
                color: success ? AppColors.ok : AppColors.danger,
                compact: true,
              ),
            ],
          ),
          const SizedBox(height: 9),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              StatusPill(
                label: operationResourceLabel(log.resourceType),
                color: AppColors.aqua,
                compact: true,
              ),
              if (log.errorCode != null)
                StatusPill(
                  label: log.errorCode!,
                  color: AppColors.danger,
                  compact: true,
                ),
              if (log.method != null && log.path != null)
                Text(
                  '${log.method} ${log.path}',
                  style: theme.textTheme.bodySmall?.copyWith(fontSize: 11.5),
                ),
            ],
          ),
          if (log.resourceId != null) ...[
            const SizedBox(height: 5),
            Text(
              '资源 ID：${log.resourceId}',
              style: theme.textTheme.bodySmall?.copyWith(fontSize: 11.5),
            ),
          ],
          if (detail != null && detail.isNotEmpty) ...[
            const SizedBox(height: 7),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(9),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest.withValues(
                  alpha: 0.4,
                ),
                borderRadius: BorderRadius.circular(9),
              ),
              child: Text(
                detail.entries.map((e) => '${e.key}: ${e.value}').join(' · '),
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontSize: 11.5,
                  height: 1.4,
                ),
              ),
            ),
          ],
          if (log.requestId != null || log.ipAddress != null) ...[
            const SizedBox(height: 7),
            Text(
              [
                if (log.ipAddress != null) 'IP ${log.ipAddress}',
                if (log.requestId != null) '请求 ${log.requestId}',
              ].join(' · '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(fontSize: 10.5),
            ),
          ],
        ],
      ),
    );
  }
}
