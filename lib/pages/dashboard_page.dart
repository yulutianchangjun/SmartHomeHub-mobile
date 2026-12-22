import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/error/app_exception.dart';
import '../data/models.dart';
import '../state/device_controller.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';
import '../widgets/common.dart';
import 'device_binding_dialog.dart';

class DashboardPage extends ConsumerStatefulWidget {
  const DashboardPage({super.key});

  @override
  ConsumerState<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends ConsumerState<DashboardPage> {
  final Set<String> _sending = {};

  Future<void> _refresh() async {
    await ref.read(devicesProvider.notifier).loadDevices(showBusy: false);
  }

  Future<void> _toggle(String component, String action, bool next) async {
    final provider = ref.read(devicesProvider);
    final deviceId = provider.selectedId;
    if (deviceId == null || _sending.contains(component)) return;
    setState(() => _sending.add(component));
    try {
      await ref
          .read(devicesProvider.notifier)
          .sendCommand(
            deviceId: deviceId,
            component: component,
            action: action,
            params: {'value': next},
          );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${component == 'fan' ? '风扇' : '环境灯'}指令已发送，等待设备确认…'),
          ),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(friendlyError(error)),
            backgroundColor: AppColors.danger,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _sending.remove(component));
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(devicesProvider);
    if (state.loadingDevices && state.devices.isEmpty) {
      return const LoadingBlock(message: '正在发现你的设备…');
    }
    if (state.deviceListError != null && state.devices.isEmpty) {
      return Center(
        child: InlineError(
          message: state.deviceListError!,
          onRetry: () => ref.read(devicesProvider.notifier).loadDevices(),
        ),
      );
    }
    if (state.devices.isEmpty) {
      return EmptyState(
        icon: Icons.sensors_off_rounded,
        title: '还没有绑定的设备',
        message: '输入设备标签上的 SN 完成绑定，绑定后的环境节点会自动出现在这里。',
        actionLabel: '绑定设备',
        onAction: () => openDeviceBindingDialog(context),
      );
    }

    final deviceId = state.selectedId;
    if (deviceId == null) return const SizedBox.shrink();
    final summary = state.summaryFor(deviceId);
    final view = state.viewFor(deviceId);
    final latest = state.latestFor(deviceId);
    final events = state.eventsFor(deviceId);
    final detailError = state.detailErrors[deviceId];
    final isFirstLoad = view == null && state.detailLoading.contains(deviceId);

    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 30),
        children: [
          if (detailError != null)
            InlineError(message: detailError, onRetry: () => _refresh()),
          if (detailError != null) const SizedBox(height: 12),
          if (isFirstLoad) const LoadingBlock(message: '正在同步设备状态…'),
          if (isFirstLoad) const SizedBox(height: 8),
          _HeroEnvironmentCard(latest: latest, summary: summary),
          const SizedBox(height: 22),
          SectionHeader('快捷控制', subtitle: '每一项操作都会等待设备的真实回执'),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _QuickControlCard(
                  title: '通风风扇',
                  subtitle: '让空气流动起来',
                  icon: Icons.wind_power_rounded,
                  tint: AppColors.aqua,
                  value: view?.state?.fanPower ?? false,
                  busy: _sending.contains('fan'),
                  enabled: view != null && (summary?.online ?? false),
                  onChanged: (next) => _toggle('fan', 'setPower', next),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _QuickControlCard(
                  title: '环境灯',
                  subtitle: '点亮此刻的氛围',
                  icon: Icons.light_mode_rounded,
                  tint: AppColors.warm,
                  value: view?.state?.lightPower ?? false,
                  busy: _sending.contains('ambient_light'),
                  enabled: view != null && (summary?.online ?? false),
                  onChanged: (next) =>
                      _toggle('ambient_light', 'setPower', next),
                ),
              ),
            ],
          ),
          if (summary != null && !summary.online) ...[
            const SizedBox(height: 12),
            const OfflineBanner(),
          ],
          const SizedBox(height: 24),
          SectionHeader(
            '设备状态',
            subtitle: summary == null
                ? null
                : '设备自报 · ${formatRelative(summary.stateReportedAt)}',
          ),
          const SizedBox(height: 12),
          _DeviceHealthCard(summary: summary, view: view),
          const SizedBox(height: 24),
          SectionHeader(
            '最近动态',
            trailing: Text(
              '${events.length} 条',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
          const SizedBox(height: 10),
          if (events.isEmpty)
            SurfaceCard(
              child: Row(
                children: [
                  Icon(
                    Icons.inbox_outlined,
                    color: Theme.of(context).colorScheme.outline,
                  ),
                  const SizedBox(width: 10),
                  const Expanded(child: Text('暂时没有设备事件')),
                ],
              ),
            )
          else
            ...events
                .take(3)
                .map(
                  (e) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: _EventTile(event: e),
                  ),
                ),
        ],
      ),
    );
  }
}

class _HeroEnvironmentCard extends StatelessWidget {
  const _HeroEnvironmentCard({required this.latest, required this.summary});
  final List<TelemetryLatest> latest;
  final DeviceSummary? summary;

  TelemetryLatest? _metric(String name) {
    for (final item in latest) {
      if (item.metric == name) return item;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final temp = _metric('temperature');
    final humid = _metric('humidity');
    final light = _metric('illuminance');
    final pressure = _metric('pressure');
    final presence = _metric('presence');
    final online = summary?.online ?? false;
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: const LinearGradient(
          colors: [Color(0xFF075E55), Color(0xFF0A8273), Color(0xFF68B99A)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0A8273).withValues(alpha: 0.25),
            blurRadius: 26,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  '此刻的室内环境',
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(30),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.circle,
                      size: 8,
                      color: online ? const Color(0xFFB6F2CC) : Colors.white54,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      online ? '设备在线' : '设备离线',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                temp == null
                    ? '--'
                    : formatMetricValue('temperature', temp.value),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 64,
                  fontWeight: FontWeight.w300,
                  height: 0.95,
                  letterSpacing: -2.5,
                ),
              ),
              const Padding(
                padding: EdgeInsets.only(left: 6, bottom: 9),
                child: Text(
                  '°C',
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 22,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              const Spacer(),
              if (presence != null)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    const Icon(
                      Icons.sensors_rounded,
                      color: Colors.white70,
                      size: 20,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      formatMetricValue('presence', presence.value),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
            ],
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              _GlassMetric(
                label: '湿度',
                value: humid == null
                    ? '--'
                    : '${formatMetricValue('humidity', humid.value)}%',
              ),
              const SizedBox(width: 8),
              _GlassMetric(
                label: '光照',
                value: light == null
                    ? '--'
                    : '${formatMetricValue('illuminance', light.value)} lx',
              ),
              const SizedBox(width: 8),
              _GlassMetric(
                label: '气压',
                value: pressure == null
                    ? '--'
                    : '${formatMetricValue('pressure', pressure.value)} hPa',
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            latest.isEmpty
                ? '等待第一份环境读数…'
                : '读数更新于 ${formatRelative(latest.first.receivedAt)}',
            style: const TextStyle(color: Colors.white60, fontSize: 11),
          ),
        ],
      ),
    );
  }
}

class _GlassMetric extends StatelessWidget {
  const _GlassMetric({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.13),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: const TextStyle(color: Colors.white60, fontSize: 11),
            ),
            const SizedBox(height: 3),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                value,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                  fontSize: 15,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _QuickControlCard extends StatelessWidget {
  const _QuickControlCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.tint,
    required this.value,
    required this.busy,
    required this.enabled,
    required this.onChanged,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final Color tint;
  final bool value;
  final bool busy;
  final bool enabled;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SurfaceCard(
      padding: const EdgeInsets.all(15),
      onTap: enabled && !busy ? () => onChanged(!value) : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: tint.withValues(alpha: 0.13),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(icon, color: tint, size: 22),
              ),
              const Spacer(),
              if (busy)
                const SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(strokeWidth: 2.2),
                )
              else
                Switch.adaptive(
                  value: value,
                  onChanged: enabled ? onChanged : null,
                ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            title,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            enabled ? subtitle : '设备离线时不可控制',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontSize: 11.5,
            ),
          ),
        ],
      ),
    );
  }
}

class _DeviceHealthCard extends StatelessWidget {
  const _DeviceHealthCard({required this.summary, required this.view});
  final DeviceSummary? summary;
  final DeviceView? view;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = summary;
    if (s == null) return const SizedBox.shrink();
    return SurfaceCard(
      child: Column(
        children: [
          _row(
            theme,
            Icons.wifi_rounded,
            '连接状态',
            availabilityLabel(s.availability),
            availabilityColor(s.availability),
          ),
          const Divider(height: 24),
          _row(
            theme,
            Icons.qr_code_2_rounded,
            '设备 SN',
            s.sn.isEmpty ? '—' : s.sn,
            null,
          ),
          const Divider(height: 24),
          _row(
            theme,
            Icons.memory_rounded,
            '设备型号',
            s.model.isEmpty ? s.deviceId : s.model,
            null,
          ),
          const Divider(height: 24),
          _row(
            theme,
            Icons.schedule_rounded,
            '最后消息',
            formatRelative(s.lastSeenAt),
            null,
          ),
          const Divider(height: 24),
          _row(
            theme,
            Icons.system_update_alt_rounded,
            '固件 / 规则',
            'v${s.firmwareVersion ?? '—'} · automation ${s.automationAppliedVersion ?? s.automationVersion}',
            null,
          ),
          const Divider(height: 24),
          _row(
            theme,
            Icons.balance_rounded,
            '设备模式',
            (view?.state?.automatic ?? true) ? '自动模式' : '手动模式',
            null,
          ),
        ],
      ),
    );
  }

  Widget _row(
    ThemeData theme,
    IconData icon,
    String label,
    String value,
    Color? color,
  ) {
    return Row(
      children: [
        Icon(icon, size: 19, color: theme.colorScheme.onSurfaceVariant),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              color: theme.colorScheme.onSurfaceVariant,
              fontSize: 13,
            ),
          ),
        ),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 13,
              color: color,
            ),
          ),
        ),
      ],
    );
  }
}

class _EventTile extends StatelessWidget {
  const _EventTile({required this.event});
  final DeviceEvent event;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final severe =
        event.severity == 'ERROR' ||
        event.severity == 'CRITICAL' ||
        event.severity == 'WARN' ||
        event.severity == 'WARNING';
    return SurfaceCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: severe ? AppColors.danger : AppColors.ok,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  eventTypeLabel(event.eventType),
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13.5,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  formatRelative(event.occurredAt),
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
          Text(
            severityLabel(event.severity),
            style: theme.textTheme.bodySmall?.copyWith(
              color: severe
                  ? AppColors.danger
                  : theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
