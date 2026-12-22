import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/error/app_exception.dart';
import '../data/models.dart';
import '../state/device_controller.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';
import '../widgets/common.dart';

class ControlPage extends ConsumerStatefulWidget {
  const ControlPage({super.key});

  @override
  ConsumerState<ControlPage> createState() => _ControlPageState();
}

class _ControlPageState extends ConsumerState<ControlPage> {
  final Set<String> _busy = {};
  double? _brightnessDraft;

  Future<void> _send(
    String component,
    String action,
    Map<String, dynamic> params, {
    String? successMessage,
  }) async {
    final deviceId = ref.read(devicesProvider).selectedId;
    if (deviceId == null || _busy.contains(component)) return;
    setState(() => _busy.add(component));
    try {
      await ref
          .read(devicesProvider.notifier)
          .sendCommand(
            deviceId: deviceId,
            component: component,
            action: action,
            params: params,
          );
      if (mounted && successMessage != null) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$successMessage · 等待设备确认')));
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
      if (mounted) setState(() => _busy.remove(component));
    }
  }

  bool _capable(DeviceView view, String component, String action) => view
      .capabilities
      .any((c) => c.component == component && c.action == action && c.enabled);

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(devicesProvider);
    final deviceId = state.selectedId;
    if (deviceId == null) {
      return const EmptyState(
        icon: Icons.tune_rounded,
        title: '没有可控制的设备',
        message: '设备接入后，就可以在这里进行远程控制了。',
      );
    }
    final view = state.viewFor(deviceId);
    final summary = state.summaryFor(deviceId);
    if (view == null) {
      if (state.detailLoading.contains(deviceId) ||
          state.detailErrors[deviceId] == null) {
        return const LoadingBlock();
      }
      return Center(
        child: InlineError(
          message: state.detailErrors[deviceId]!,
          onRetry: () =>
              ref.read(devicesProvider.notifier).loadDetail(deviceId),
        ),
      );
    }
    final deviceState = view.state;
    final online = summary?.online ?? false;
    final theme = Theme.of(context);
    return RefreshIndicator(
      onRefresh: () =>
          ref.read(devicesProvider.notifier).loadDetail(deviceId, silent: true),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 30),
        children: [
          if (!online) ...[const OfflineBanner(), const SizedBox(height: 12)],
          if (deviceState == null)
            const InlineError(message: '设备尚未上报状态快照，控制前请先等待状态同步。')
          else ...[
            _ModeCard(
              mode: deviceState.mode,
              busy: _busy.contains('device'),
              enabled: online && _capable(view, 'device', 'setMode'),
              onChanged: (value) =>
                  _send('device', 'setMode', {'value': value}),
            ),
            const SizedBox(height: 18),
            SectionHeader('空气与光', subtitle: '所有输出都以设备最近一次上报的状态为准'),
            const SizedBox(height: 12),
            _SwitchControl(
              icon: Icons.wind_power_rounded,
              title: '通风风扇',
              subtitle: '低边开关，仅支持开关，无档位',
              tint: AppColors.aqua,
              value: deviceState.fanPower,
              busy: _busy.contains('fan'),
              enabled: online && _capable(view, 'fan', 'setPower'),
              onChanged: (value) => _send('fan', 'setPower', {
                'value': value,
              }, successMessage: '风扇已切换'),
            ),
            const SizedBox(height: 10),
            _SwitchControl(
              icon: Icons.lightbulb_rounded,
              title: '环境灯',
              subtitle: 'WS2812B 单灯 · 逻辑开关',
              tint: AppColors.warm,
              value: deviceState.lightPower,
              busy: _busy.contains('ambient_light'),
              enabled: online && _capable(view, 'ambient_light', 'setPower'),
              onChanged: (value) => _send('ambient_light', 'setPower', {
                'value': value,
              }, successMessage: '环境灯已切换'),
            ),
            const SizedBox(height: 10),
            SurfaceCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.brightness_6_rounded,
                        size: 22,
                        color: AppColors.warm,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          '灯光亮度',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      Text(
                        '${(_brightnessDraft ?? deviceState.lightBrightness).round()}%',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                  Slider(
                    value: (_brightnessDraft ?? deviceState.lightBrightness)
                        .clamp(0, 100)
                        .toDouble(),
                    min: 0,
                    max: 100,
                    divisions: 100,
                    label:
                        '${(_brightnessDraft ?? deviceState.lightBrightness).round()}%',
                    onChanged:
                        online &&
                            _capable(view, 'ambient_light', 'setBrightness')
                        ? (value) => setState(() => _brightnessDraft = value)
                        : null,
                    onChangeEnd: (value) async {
                      await _send('ambient_light', 'setBrightness', {
                        'value': value.round(),
                      });
                      if (mounted) setState(() => _brightnessDraft = null);
                    },
                  ),
                  Text(
                    '亮度 0–100 · 不改开关状态，也不改变颜色',
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            SurfaceCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.palette_rounded,
                        size: 22,
                        color: AppColors.aqua,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          '环境光颜色',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      Container(
                        width: 26,
                        height: 26,
                        decoration: BoxDecoration(
                          color: Color.fromARGB(
                            255,
                            deviceState.lightR,
                            deviceState.lightG,
                            deviceState.lightB,
                          ),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: theme.colorScheme.outlineVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      for (final preset in _colorPresets)
                        _ColorDot(
                          color: preset.$2,
                          label: preset.$1,
                          selected:
                              deviceState.lightR == preset.$2.$1 &&
                              deviceState.lightG == preset.$2.$2 &&
                              deviceState.lightB == preset.$2.$3,
                          onTap:
                              online &&
                                  _capable(view, 'ambient_light', 'setColor')
                              ? () => _send('ambient_light', 'setColor', {
                                  'value': {
                                    'r': preset.$2.$1,
                                    'g': preset.$2.$2,
                                    'b': preset.$2.$3,
                                  },
                                }, successMessage: '颜色已发送')
                              : null,
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '将颜色写入设备需要设备在线；setColor 不会自动开灯。',
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            SectionHeader('提示与显示'),
            const SizedBox(height: 10),
            _SwitchControl(
              icon: Icons.notifications_active_rounded,
              title: '蜂鸣器',
              subtitle: '有源 2.4kHz，仅支持开 / 关',
              tint: AppColors.danger,
              value: deviceState.buzzerPower,
              busy: _busy.contains('buzzer'),
              enabled: online && _capable(view, 'buzzer', 'setPower'),
              onChanged: (value) => _send('buzzer', 'setPower', {
                'value': value,
              }, successMessage: '蜂鸣器已切换'),
            ),
            const SizedBox(height: 10),
            _SwitchControl(
              icon: Icons.fullscreen_rounded,
              title: 'OLED 显示',
              subtitle: '逻辑显示开关，无内容编辑能力',
              tint: AppColors.seed,
              value: deviceState.displayPower,
              busy: _busy.contains('display'),
              enabled: online && _capable(view, 'display', 'setPower'),
              onChanged: (value) => _send('display', 'setPower', {
                'value': value,
              }, successMessage: '显示状态已发送'),
            ),
            const SizedBox(height: 20),
            _CommandHistory(commands: state.commandsFor(deviceId)),
          ],
        ],
      ),
    );
  }
}

const _colorPresets = <(String, (int, int, int))>[
  ('暖白', (255, 214, 153)),
  ('晨光', (255, 179, 92)),
  ('薄雾', (160, 212, 255)),
  ('松绿', (87, 204, 156)),
  ('暮粉', (255, 154, 182)),
  ('星紫', (185, 150, 255)),
];

class _ColorDot extends StatelessWidget {
  const _ColorDot({
    required this.color,
    required this.label,
    required this.selected,
    this.onTap,
  });
  final (int, int, int) color;
  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: label,
      button: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
          child: Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: Color.fromARGB(255, color.$1, color.$2, color.$3),
              shape: BoxShape.circle,
              border: Border.all(
                color: selected
                    ? Theme.of(context).colorScheme.primary
                    : Colors.white24,
                width: selected ? 3 : 1,
              ),
              boxShadow: [
                BoxShadow(
                  color: Color.fromARGB(
                    255,
                    color.$1,
                    color.$2,
                    color.$3,
                  ).withValues(alpha: 0.3),
                  blurRadius: 8,
                ),
              ],
            ),
            child: selected
                ? const Icon(
                    Icons.check_rounded,
                    size: 20,
                    color: Colors.black87,
                  )
                : null,
          ),
        ),
      ),
    );
  }
}

class _ModeCard extends StatelessWidget {
  const _ModeCard({
    required this.mode,
    required this.busy,
    required this.enabled,
    required this.onChanged,
  });
  final String mode;
  final bool busy;
  final bool enabled;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SurfaceCard(
      color: scheme.primaryContainer.withValues(alpha: 0.45),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.schedule_rounded, color: scheme.primary, size: 22),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  '运行模式',
                  style: Theme.of(context).textTheme.titleSmall
                      ?.copyWith(fontWeight: FontWeight.w800),
                ),
              ),
              if (busy)
                const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
            ],
          ),
          const SizedBox(height: 7),
          Text(
            mode == 'manual'
                ? '手动模式：本地自动化不干预，等待你亲自决定。'
                : '自动模式：设备会依照本地规则与后端规则调节环境。',
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(height: 1.45),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<String>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(
                  value: 'automatic',
                  icon: Icon(Icons.auto_awesome_rounded, size: 17),
                  label: Text('自动'),
                ),
                ButtonSegment(
                  value: 'manual',
                  icon: Icon(Icons.touch_app_rounded, size: 17),
                  label: Text('手动'),
                ),
              ],
              selected: {mode == 'manual' ? 'manual' : 'automatic'},
              onSelectionChanged: enabled && !busy
                  ? (value) => onChanged(value.first)
                  : null,
            ),
          ),
        ],
      ),
    );
  }
}

class _SwitchControl extends StatelessWidget {
  const _SwitchControl({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.tint,
    required this.value,
    required this.busy,
    required this.enabled,
    required this.onChanged,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Color tint;
  final bool value;
  final bool busy;
  final bool enabled;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SurfaceCard(
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 12),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: tint.withValues(alpha: 0.13),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icon, color: tint, size: 23),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: theme.textTheme.bodySmall?.copyWith(fontSize: 11.5),
                ),
              ],
            ),
          ),
          if (busy)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 12),
              child: SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2.2),
              ),
            )
          else
            Switch.adaptive(
              value: value,
              onChanged: enabled ? onChanged : null,
            ),
        ],
      ),
    );
  }
}

class _CommandHistory extends StatelessWidget {
  const _CommandHistory({required this.commands});
  final List<CommandDto> commands;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final slice = commands.take(8).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader('操作记录', subtitle: '最近下发的命令与设备回执'),
        const SizedBox(height: 10),
        if (slice.isEmpty)
          SurfaceCard(
            padding: const EdgeInsets.all(15),
            child: Text('还没有控制记录', style: theme.textTheme.bodyMedium),
          )
        else
          for (final command in slice)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: SurfaceCard(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 11,
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.receipt_long_rounded,
                      size: 19,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${command.component}.${command.action}',
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${formatRelative(command.createdAt)} · ${command.source}',
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                    _CommandStatusChip(command: command),
                  ],
                ),
              ),
            ),
      ],
    );
  }
}

class _CommandStatusChip extends StatelessWidget {
  const _CommandStatusChip({required this.command});
  final CommandDto command;

  @override
  Widget build(BuildContext context) {
    final (color, label) = switch (command.status) {
      'SUCCEEDED' => (AppColors.ok, '成功'),
      'FAILED' => (AppColors.danger, '失败'),
      'TIMEOUT' => (AppColors.warm, '超时'),
      'RECEIVED' || 'EXECUTING' => (AppColors.aqua, '执行中'),
      _ => (AppColors.warm, '等待中'),
    };
    return StatusPill(
      label: commandStatusLabel(command.status) == command.status
          ? label
          : commandStatusLabel(command.status),
      color: color,
      compact: true,
    );
  }
}
