import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/models.dart';
import '../state/automation_controller.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';
import '../widgets/common.dart';
import 'rule_editor_page.dart';

class AutomationPage extends ConsumerStatefulWidget {
  const AutomationPage({super.key});

  @override
  ConsumerState<AutomationPage> createState() => _AutomationPageState();
}

class _AutomationPageState extends ConsumerState<AutomationPage> {
  @override
  void initState() {
    super.initState();
    Future.microtask(
      () => ref.read(automationProvider.notifier).refresh(silent: true),
    );
  }

  Future<void> _openEditor([AutomationRule? rule]) async {
    final changed = await Navigator.of(
      context,
    ).push<bool>(MaterialPageRoute(builder: (_) => RuleEditorPage(rule: rule)));
    if (changed == true && mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(rule == null ? '规则已创建' : '规则已更新')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(automationProvider);
    final controller = ref.read(automationProvider.notifier);
    return DefaultTabController(
      length: 2,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '让环境自己思考，让变化有据可依。',
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(height: 1.4),
                  ),
                ),
                FilledButton.tonalIcon(
                  onPressed: state.mutating ? null : () => _openEditor(),
                  icon: const Icon(Icons.add_rounded, size: 19),
                  label: const Text('新建规则'),
                ),
              ],
            ),
          ),
          const TabBar(
            tabs: [
              Tab(icon: Icon(Icons.auto_awesome_rounded, size: 20), text: '规则'),
              Tab(
                icon: Icon(Icons.receipt_long_rounded, size: 20),
                text: '执行日志',
              ),
            ],
          ),
          Expanded(
            child: TabBarView(
              children: [
                _RulesTab(
                  state: state,
                  onRefresh: () => controller.refresh(),
                  onEdit: _openEditor,
                  onToggle: (rule, enabled) async {
                    await controller.toggleRule(rule, enabled);
                    if (!context.mounted) return;
                    final error = ref.read(automationProvider).mutationError;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(error ?? (enabled ? '规则已启用' : '规则已停用')),
                        backgroundColor: error == null
                            ? null
                            : AppColors.danger,
                      ),
                    );
                  },
                  onDelete: (rule) async {
                    final confirmed = await showDialog<bool>(
                      context: context,
                      builder: (dialogContext) => AlertDialog(
                        title: const Text('删除这条规则？'),
                        content: Text('「${rule.name}」将被永久删除；历史执行日志会保留。'),
                        actions: [
                          TextButton(
                            onPressed: () =>
                                Navigator.pop(dialogContext, false),
                            child: const Text('取消'),
                          ),
                          FilledButton(
                            onPressed: () => Navigator.pop(dialogContext, true),
                            child: const Text('删除'),
                          ),
                        ],
                      ),
                    );
                    if (confirmed != true) return;
                    await controller.deleteRule(rule);
                    if (!context.mounted) return;
                    final error = ref.read(automationProvider).mutationError;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(error ?? '规则已删除'),
                        backgroundColor: error == null
                            ? null
                            : AppColors.danger,
                      ),
                    );
                  },
                ),
                _LogsTab(
                  state: state,
                  onRefresh: () => controller.loadLogs(),
                  onMore: () => controller.loadLogs(append: true),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RulesTab extends StatelessWidget {
  const _RulesTab({
    required this.state,
    required this.onRefresh,
    required this.onEdit,
    required this.onToggle,
    required this.onDelete,
  });

  final AutomationState state;
  final Future<void> Function() onRefresh;
  final void Function([AutomationRule?]) onEdit;
  final void Function(AutomationRule, bool) onToggle;
  final void Function(AutomationRule) onDelete;

  @override
  Widget build(BuildContext context) {
    if (state.loadingRules && state.rules.isEmpty) {
      return const LoadingBlock(message: '正在读取自动化规则…');
    }
    final rules = [...state.rules]
      ..sort((a, b) {
        final byEngine = a.engine.compareTo(b.engine);
        if (byEngine != 0) return byEngine;
        final byPriority = a.priority.compareTo(b.priority);
        return byPriority != 0 ? byPriority : a.ruleId.compareTo(b.ruleId);
      });
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 30),
        children: [
          if (state.rulesError != null)
            InlineError(message: state.rulesError!, onRetry: onRefresh),
          if (state.rulesError != null) const SizedBox(height: 10),
          if (rules.isEmpty)
            const EmptyState(
              icon: Icons.auto_awesome_rounded,
              title: '还没有自动化规则',
              message: '点击右上角「新建规则」，例如：温度高于 30°C 时打开风扇。',
            )
          else ...[
            Text(
              '共 ${rules.length} 条规则 · 启用后按引擎与优先级生效',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 10),
            for (final rule in rules)
              Padding(
                padding: const EdgeInsets.only(bottom: 11),
                child: _RuleCard(
                  rule: rule,
                  onEdit: () => onEdit(rule),
                  onToggle: (v) => onToggle(rule, v),
                  onDelete: () => onDelete(rule),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _RuleCard extends StatelessWidget {
  const _RuleCard({
    required this.rule,
    required this.onEdit,
    required this.onToggle,
    required this.onDelete,
  });
  final AutomationRule rule;
  final VoidCallback onEdit;
  final ValueChanged<bool> onToggle;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDevice = rule.engine == 'DEVICE';
    final accent = isDevice ? AppColors.aqua : AppColors.seed;
    final actions = [
      ...rule.onTrue.map((a) => describeAction(a.toJson())),
      if (rule.onFalse.isNotEmpty)
        ...rule.onFalse.map((a) => '反向: ${describeAction(a.toJson())}'),
    ];
    final cond = rule.condition;
    return SurfaceCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
      borderColor: rule.enabled ? accent.withValues(alpha: 0.35) : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              StatusPill(
                label: engineLabel(rule.engine),
                color: accent,
                compact: true,
              ),
              const SizedBox(width: 6),
              StatusPill(
                label: rule.enabled ? '已启用' : '已停用',
                color: rule.enabled ? AppColors.ok : const Color(0xFF8B8B8B),
                compact: true,
              ),
              const Spacer(),
              Switch.adaptive(value: rule.enabled, onChanged: onToggle),
              PopupMenuButton<String>(
                tooltip: '规则操作',
                icon: const Icon(Icons.more_horiz_rounded, size: 21),
                onSelected: (value) => value == 'edit' ? onEdit() : onDelete(),
                itemBuilder: (_) => const [
                  PopupMenuItem(
                    value: 'edit',
                    child: Row(
                      children: [
                        Icon(Icons.edit_outlined, size: 19),
                        SizedBox(width: 8),
                        Text('编辑规则'),
                      ],
                    ),
                  ),
                  PopupMenuItem(
                    value: 'delete',
                    child: Row(
                      children: [
                        Icon(Icons.delete_outline_rounded, size: 19),
                        SizedBox(width: 8),
                        Text('删除规则'),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  rule.name,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (rule.description != null &&
                    rule.description!.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    rule.description!,
                    style: theme.textTheme.bodySmall?.copyWith(height: 1.4),
                  ),
                ],
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(11),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainerHighest.withValues(
                      alpha: 0.4,
                    ),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.bolt_rounded, size: 17, color: accent),
                          const SizedBox(width: 5),
                          Expanded(
                            child: Text(
                              '${automationSummary(rule.trigger, cond.toJson())}${cond.hysteresis == null ? '' : ' · 回差 ${cond.hysteresis}'}',
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 5),
                      Text(
                        actions.isEmpty ? '（无动作）' : actions.join(' → '),
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontSize: 12,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 9),
                Wrap(
                  spacing: 12,
                  runSpacing: 3,
                  children: [
                    _meta(theme, Icons.flag_outlined, '优先级 ${rule.priority}'),
                    _meta(
                      theme,
                      Icons.timer_outlined,
                      '冷却 ${formatDurationFromMs(rule.cooldownMs)}',
                    ),
                    _meta(theme, Icons.history_rounded, 'v${rule.version}'),
                    if (isDevice && rule.automationVersion != null)
                      _meta(
                        theme,
                        Icons.memory_rounded,
                        '设备版本 ${rule.automationVersion}',
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _meta(ThemeData theme, IconData icon, String text) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, size: 13, color: theme.colorScheme.onSurfaceVariant),
      const SizedBox(width: 3),
      Text(text, style: theme.textTheme.bodySmall?.copyWith(fontSize: 11.5)),
    ],
  );
}

class _LogsTab extends StatelessWidget {
  const _LogsTab({
    required this.state,
    required this.onRefresh,
    required this.onMore,
  });
  final AutomationState state;
  final Future<void> Function() onRefresh;
  final Future<void> Function() onMore;

  @override
  Widget build(BuildContext context) {
    if (state.loadingLogs && state.logs.isEmpty) {
      return const LoadingBlock(message: '正在读取执行日志…');
    }
    final logs = state.logs;
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 30),
        children: [
          if (state.logsError != null)
            InlineError(message: state.logsError!, onRetry: onRefresh),
          if (state.logsError != null) const SizedBox(height: 10),
          if (logs.isEmpty)
            const EmptyState(
              icon: Icons.receipt_long_rounded,
              title: '暂无执行日志',
              message: '当自动化条件被满足并触发动作时，这里会出现记录。',
            )
          else ...[
            Text(
              '共 ${state.logTotal} 条 · 最新的在前',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 10),
            for (final log in logs)
              Padding(
                padding: const EdgeInsets.only(bottom: 9),
                child: _LogCard(log: log),
              ),
            if (state.hasMoreLogs)
              Center(
                child: TextButton(
                  onPressed: state.loadingLogs ? null : onMore,
                  child: Text(state.loadingLogs ? '加载中…' : '加载更多'),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _LogCard extends StatelessWidget {
  const _LogCard({required this.log});
  final AutomationLog log;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final detail = log.detail;
    return SurfaceCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                log.success ? Icons.check_circle_rounded : Icons.cancel_rounded,
                size: 19,
                color: log.success ? AppColors.ok : AppColors.danger,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  log.ruleName,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13.5,
                  ),
                ),
              ),
              Text(
                formatRelative(log.triggeredAt),
                style: theme.textTheme.bodySmall?.copyWith(fontSize: 11.5),
              ),
            ],
          ),
          const SizedBox(height: 5),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              StatusPill(
                label: engineLabel(log.engine),
                color: log.engine == 'DEVICE' ? AppColors.aqua : AppColors.seed,
                compact: true,
              ),
              StatusPill(
                label: edgeLabel(log.edge),
                color: AppColors.warm,
                compact: true,
              ),
              if (!log.success)
                StatusPill(
                  label: log.errorCode ?? '执行失败',
                  color: AppColors.danger,
                  compact: true,
                ),
            ],
          ),
          if (detail != null && detail.isNotEmpty) ...[
            const SizedBox(height: 7),
            Text(
              detail.entries
                  .map(
                    (e) =>
                        '${e.key}: ${e.value is Iterable ? (e.value as Iterable).join(', ') : e.value}',
                  )
                  .join(' · '),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: 11.5,
                height: 1.35,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
