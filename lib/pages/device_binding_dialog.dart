import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/error/app_exception.dart';
import '../data/models.dart';
import '../state/device_controller.dart';

/// Opens the SN binding dialog and reports a successful binding through a
/// snack bar. The dialog itself owns validation and error presentation.
Future<void> openDeviceBindingDialog(BuildContext context) async {
  final binding = await showDialog<DeviceBinding>(
    context: context,
    builder: (dialogContext) => const DeviceBindingDialog(),
  );
  if (binding == null || !context.mounted) return;
  ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text('设备 ${binding.sn} 已绑定')));
}

class DeviceBindingDialog extends ConsumerStatefulWidget {
  const DeviceBindingDialog({super.key});

  @override
  ConsumerState<DeviceBindingDialog> createState() =>
      _DeviceBindingDialogState();
}

class _DeviceBindingDialogState extends ConsumerState<DeviceBindingDialog> {
  final TextEditingController _snController = TextEditingController();
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _snController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    final sn = _snController.text.trim().toUpperCase();
    if (sn.isEmpty) {
      setState(() => _error = '请输入设备标签上的 SN');
      return;
    }
    if (sn.length < 4 || sn.length > 64) {
      setState(() => _error = 'SN 应为 4–64 个字符，请核对设备标签');
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final binding = await ref.read(devicesProvider.notifier).bindDevice(sn);
      if (!mounted) return;
      Navigator.of(context).pop(binding);
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = friendlyError(error));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      icon: Icon(Icons.link_rounded, color: theme.colorScheme.primary),
      title: const Text('绑定设备'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '输入设备标签或 OLED 屏幕上的 SN，将环境节点加入当前账户。',
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _snController,
              autofocus: true,
              enabled: !_submitting,
              textCapitalization: TextCapitalization.characters,
              maxLength: 64,
              onSubmitted: (_) => _submit(),
              decoration: InputDecoration(
                labelText: '设备 SN',
                hintText: '例如 SHH-D543B5E57DA6',
                errorText: _error,
                prefixIcon: const Icon(Icons.qr_code_2_rounded),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '首次绑定前请确保设备已通电并连接网络。绑定后可随时在设置中解绑。',
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _submitting ? null : () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: _submitting ? null : _submit,
          child: _submitting
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('确认绑定'),
        ),
      ],
    );
  }
}
