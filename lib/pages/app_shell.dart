import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../state/device_controller.dart';
import '../state/session_controller.dart';
import '../widgets/realtime_indicator.dart';
import 'automation_page.dart';
import 'control_page.dart';
import 'dashboard_page.dart';
import 'environment_page.dart';
import 'settings_page.dart';

class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key});

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  int _index = 0;

  static const _titles = ['总览', '环境', '控制', '自动化', '设置'];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final devices = ref.watch(devicesProvider);
    final session = ref.watch(sessionProvider);
    return Scaffold(
      appBar: AppBar(
        leadingWidth: 64,
        leading: Padding(
          padding: const EdgeInsets.only(left: 16),
          child: Center(
            child: Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF00736B), Color(0xFF39A88B)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(13),
              ),
              child: const Icon(
                Icons.eco_rounded,
                color: Colors.white,
                size: 23,
              ),
            ),
          ),
        ),
        titleSpacing: 8,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              'SmartHomeHub · ${_titles[_index]}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
                letterSpacing: -0.3,
              ),
            ),
            const SizedBox(height: 1),
            Consumer(
              builder: (context, ref, _) {
                final selected = ref.watch(
                  devicesProvider.select((s) => s.selectedId),
                );
                final name = selected == null
                    ? '尚未连接设备'
                    : (ref.read(devicesProvider).summaryFor(selected)?.name ??
                          selected);
                return Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontSize: 11,
                  ),
                );
              },
            ),
          ],
        ),
        actions: [
          DeviceSwitcher(devices: devices),
          const RealtimeBadge(),
          PopupMenuButton<String>(
            tooltip: '账户',
            padding: EdgeInsets.zero,
            icon: const Icon(Icons.more_vert_rounded, size: 21),
            onSelected: (value) {
              if (value == 'logout') _confirmLogout();
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                enabled: false,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      session.user?.displayName ?? '用户',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    Text(
                      session.user?.role ?? '',
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              const PopupMenuDivider(),
              const PopupMenuItem(
                value: 'logout',
                child: Row(
                  children: [
                    Icon(Icons.logout_rounded, size: 19),
                    SizedBox(width: 10),
                    Text('退出登录'),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: IndexedStack(
        index: _index,
        children: const [
          DashboardPage(),
          EnvironmentPage(),
          ControlPage(),
          AutomationPage(),
          SettingsPage(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (value) => setState(() => _index = value),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.space_dashboard_outlined),
            selectedIcon: Icon(Icons.space_dashboard_rounded),
            label: '总览',
          ),
          NavigationDestination(
            icon: Icon(Icons.air_rounded),
            selectedIcon: Icon(Icons.air_rounded),
            label: '环境',
          ),
          NavigationDestination(
            icon: Icon(Icons.tune_rounded),
            selectedIcon: Icon(Icons.tune_rounded),
            label: '控制',
          ),
          NavigationDestination(
            icon: Icon(Icons.auto_awesome_outlined),
            selectedIcon: Icon(Icons.auto_awesome_rounded),
            label: '自动化',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings_rounded),
            label: '设置',
          ),
        ],
      ),
    );
  }

  Future<void> _confirmLogout() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('退出登录？'),
        content: const Text('本地保存的登录令牌会被清除。实时通道与控制功能随即停止。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('退出'),
          ),
        ],
      ),
    );
    if (ok == true && mounted) {
      await ref.read(sessionProvider.notifier).logout();
    }
  }
}

class DeviceSwitcher extends ConsumerWidget {
  const DeviceSwitcher({super.key, required this.devices});
  final DevicesState devices;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = devices.devices;
    if (list.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return PopupMenuButton<String>(
      tooltip: '切换设备',
      initialValue: devices.selectedId,
      onSelected: (id) => ref.read(devicesProvider.notifier).selectDevice(id),
      itemBuilder: (_) => [
        for (final device in list)
          PopupMenuItem(
            value: device.deviceId,
            child: Row(
              children: [
                Icon(
                  device.online ? Icons.circle : Icons.circle_outlined,
                  size: 12,
                  color: device.online
                      ? const Color(0xFF2E8F6A)
                      : theme.colorScheme.outline,
                ),
                const SizedBox(width: 9),
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(device.name),
                      Text(
                        'SN ${device.sn.isEmpty ? '—' : device.sn}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: theme.colorScheme.outlineVariant),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              devices.selectedId == null
                  ? '设备'
                  : devices.summaryFor(devices.selectedId!)?.name ?? '设备',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
            ),
            const SizedBox(width: 2),
            const Icon(Icons.keyboard_arrow_down_rounded, size: 17),
          ],
        ),
      ),
    );
  }
}
