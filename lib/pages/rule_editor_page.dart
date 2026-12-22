import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/models.dart';
import '../state/automation_controller.dart';
import '../state/device_controller.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';
import '../widgets/common.dart';

class RuleEditorPage extends ConsumerStatefulWidget {
  const RuleEditorPage({super.key, this.rule});
  final AutomationRule? rule;

  @override
  ConsumerState<RuleEditorPage> createState() => _RuleEditorPageState();
}

class _RuleEditorPageState extends ConsumerState<RuleEditorPage> {
  late final TextEditingController _name;
  late final TextEditingController _description;
  late final TextEditingController _priority;
  late final TextEditingController _cooldownSeconds;
  late final TextEditingController _conditionValue;
  late final TextEditingController _hysteresis;
  late String _deviceId;
  late String _engine;
  late String _metric;
  late String _operator;
  late bool _presenceValue;
  late List<AutomationAction> _onTrue;
  late List<AutomationAction> _onFalse;
  bool _saving = false;

  bool get _editing => widget.rule != null;

  @override
  void initState() {
    super.initState();
    final rule = widget.rule;
    _name = TextEditingController(text: rule?.name ?? '');
    _description = TextEditingController(text: rule?.description ?? '');
    _priority = TextEditingController(text: '${rule?.priority ?? 10}');
    _cooldownSeconds = TextEditingController(
      text: '${((rule?.cooldownMs ?? 0) / 1000).round()}',
    );
    _conditionValue = TextEditingController(
      text: rule == null || rule.condition.value is bool
          ? ''
          : '${rule.condition.value}',
    );
    _hysteresis = TextEditingController(
      text: rule?.condition.hysteresis?.toString() ?? '',
    );
    _deviceId =
        rule?.deviceId ?? ref.read(devicesProvider).selectedId ?? 'esp32-main';
    _engine = rule?.engine ?? 'BACKEND';
    _metric = rule?.metric ?? 'temperature';
    _operator =
        rule?.condition.operator ?? (_metric == 'presence' ? 'eq' : 'gt');
    _presenceValue = rule?.condition.value == true;
    _onTrue = [...?rule?.onTrue];
    _onFalse = [...?rule?.onFalse];
  }

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    _priority.dispose();
    _cooldownSeconds.dispose();
    _conditionValue.dispose();
    _hysteresis.dispose();
    super.dispose();
  }

  String? _validate() {
    if (_name.text.trim().isEmpty) return '请填写规则名称';
    if (_name.text.trim().length > 80) return '规则名称不能超过 80 个字符';
    if (int.tryParse(_priority.text.trim()) == null) return '优先级必须是整数';
    final cooldown = int.tryParse(_cooldownSeconds.text.trim());
    if (cooldown == null || cooldown < 0) return '冷却时间必须是不小于 0 的整数（秒）';
    if (_metric != 'presence' &&
        num.tryParse(_conditionValue.text.trim()) == null) {
      return '条件阈值必须是数字';
    }
    final hys = _hysteresis.text.trim();
    if (hys.isNotEmpty && num.tryParse(hys) == null) return '回差必须是数字';
    if (_metric == 'presence' && hys.isNotEmpty) return 'presence 指标不支持迟滞';
    if (_onTrue.isEmpty && _onFalse.isEmpty) return '至少需要配置一个动作';
    if (_engine == 'DEVICE' &&
        (_onTrue.any((a) => !_deviceAllowedActions.contains(a.key)) ||
            _onFalse.any((a) => !_deviceAllowedActions.contains(a.key)))) {
      return '设备本地规则只支持风扇、灯光、蜂鸣器、显示四类动作';
    }
    return null;
  }

  Future<void> _save() async {
    if (_saving) return;
    final error = _validate();
    if (error != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error), backgroundColor: AppColors.danger),
      );
      return;
    }
    setState(() => _saving = true);
    try {
      final condition = <String, dynamic>{
        'operator': _operator,
        'value': _metric == 'presence'
            ? _presenceValue
            : num.parse(_conditionValue.text.trim()),
      };
      if (_metric != 'presence' && _hysteresis.text.trim().isNotEmpty) {
        condition['hysteresis'] = num.parse(_hysteresis.text.trim());
      }
      final body = <String, dynamic>{
        'deviceId': _deviceId,
        'name': _name.text.trim(),
        if (_description.text.trim().isNotEmpty)
          'description': _description.text.trim(),
        'engine': _engine,
        'enabled': widget.rule?.enabled ?? true,
        'priority': int.parse(_priority.text.trim()),
        'trigger': {'metric': _metric},
        'condition': condition,
        'onTrue': _onTrue.map((a) => a.toJson()).toList(),
        if (_onFalse.isNotEmpty)
          'onFalse': _onFalse.map((a) => a.toJson()).toList(),
        'cooldownMs': int.parse(_cooldownSeconds.text.trim()) * 1000,
        if (widget.rule != null) 'version': widget.rule!.version,
      };
      final controller = ref.read(automationProvider.notifier);
      if (_editing) {
        await controller.updateRule(widget.rule!.ruleId, body);
      } else {
        await controller.createRule(body);
      }
      if (!mounted) return;
      final mutationError = ref.read(automationProvider).mutationError;
      if (mutationError != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(mutationError),
            backgroundColor: AppColors.danger,
          ),
        );
        return;
      }
      Navigator.of(context).pop(true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final devices = ref.watch(devicesProvider).devices;
    final isPresence = _metric == 'presence';
    return Scaffold(
      appBar: AppBar(
        title: Text(_editing ? '编辑自动化规则' : '新建自动化规则'),
        actions: [
          TextButton(
            onPressed: _saving ? null : _save,
            child: _saving
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text(
                    '保存',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 40),
        children: [
          Text(
            _editing
                ? '修改后版本号会 +1，并重新下发到设备。'
                : '规则会按优先级依次评估；同一时刻每个引擎只允许 16 条启用规则。',
            style: theme.textTheme.bodySmall?.copyWith(height: 1.45),
          ),
          const SizedBox(height: 14),
          SurfaceCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const _FormHeading(
                  icon: Icons.edit_note_rounded,
                  title: '基本信息',
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _name,
                  maxLength: 80,
                  decoration: const InputDecoration(
                    labelText: '规则名称',
                    hintText: '例如：高温时开启风扇',
                  ),
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: _description,
                  maxLines: 2,
                  maxLength: 240,
                  decoration: const InputDecoration(labelText: '规则说明（可选）'),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: _engine,
                  decoration: const InputDecoration(
                    labelText: '执行引擎',
                    helperText: '引擎创建后不可修改',
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: 'BACKEND',
                      child: Text('后端规则 · BACKEND（按优先级依次评估）'),
                    ),
                    DropdownMenuItem(
                      value: 'DEVICE',
                      child: Text('设备本地 · DEVICE（下发快照，断网可运行）'),
                    ),
                  ],
                  onChanged: _editing
                      ? null
                      : (value) => setState(() => _engine = value ?? 'BACKEND'),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: devices.any((d) => d.deviceId == _deviceId)
                      ? _deviceId
                      : null,
                  decoration: const InputDecoration(labelText: '所属设备'),
                  items: [
                    for (final d in devices)
                      DropdownMenuItem(
                        value: d.deviceId,
                        child: Text('${d.name} · ${d.deviceId}'),
                      ),
                    if (!devices.any((d) => d.deviceId == _deviceId))
                      DropdownMenuItem(
                        value: _deviceId,
                        child: Text(_deviceId),
                      ),
                  ],
                  onChanged: _editing
                      ? null
                      : (value) =>
                            setState(() => _deviceId = value ?? _deviceId),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _priority,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: '优先级',
                          helperText: '越小越先评估',
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextField(
                        controller: _cooldownSeconds,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: '冷却时间（秒）'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          SurfaceCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const _FormHeading(icon: Icons.bolt_rounded, title: '触发条件'),
                const SizedBox(height: 14),
                DropdownButtonFormField<String>(
                  initialValue: _metric,
                  decoration: const InputDecoration(labelText: '遥测指标'),
                  items: [
                    for (final m in _telemetryMetrics)
                      DropdownMenuItem(
                        value: m,
                        child: Text('${metricLabel(m)} · $m'),
                      ),
                  ],
                  onChanged: (value) {
                    if (value == null) return;
                    setState(() {
                      _metric = value;
                      if (value == 'presence') {
                        _operator = 'eq';
                        _hysteresis.clear();
                      } else if (_operator == 'eq' || _operator == 'ne') {
                        _operator = 'gt';
                      }
                    });
                  },
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: _operator,
                        decoration: const InputDecoration(labelText: '比较运算'),
                        items: [
                          for (final op
                              in isPresence
                                  ? const ['eq', 'ne']
                                  : const [
                                      'gt',
                                      'gte',
                                      'lt',
                                      'lte',
                                      'eq',
                                      'ne',
                                    ])
                            DropdownMenuItem(
                              value: op,
                              child: Text(_operatorLabel(op)),
                            ),
                        ],
                        onChanged: (value) =>
                            setState(() => _operator = value ?? _operator),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: isPresence
                          ? DropdownButtonFormField<bool>(
                              initialValue: _presenceValue,
                              decoration: const InputDecoration(
                                labelText: '目标值',
                              ),
                              items: const [
                                DropdownMenuItem(
                                  value: true,
                                  child: Text('有人 true'),
                                ),
                                DropdownMenuItem(
                                  value: false,
                                  child: Text('无人 false'),
                                ),
                              ],
                              onChanged: (value) => setState(
                                () => _presenceValue = value ?? false,
                              ),
                            )
                          : TextField(
                              controller: _conditionValue,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                    decimal: true,
                                    signed: true,
                                  ),
                              decoration: InputDecoration(
                                labelText: '阈值',
                                suffixText: metricUnit(_metric),
                              ),
                            ),
                    ),
                  ],
                ),
                if (!isPresence) ...[
                  const SizedBox(height: 12),
                  TextField(
                    controller: _hysteresis,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: '迟滞回差（可选）',
                      helperText: '用于避免阈值附近来回震荡；仅数值指标支持',
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),
          _ActionSection(
            title: '条件成立时 · onTrue',
            subtitle: '至少配置一个动作；按列表顺序执行',
            actions: _onTrue,
            onAdd: () async {
              final action = await _pickAction(context);
              if (action != null) setState(() => _onTrue.add(action));
            },
            onRemove: (index) => setState(() => _onTrue.removeAt(index)),
          ),
          const SizedBox(height: 10),
          _ActionSection(
            title: '条件不成立时 · onFalse',
            subtitle: '可选：边沿离开时撤销动作',
            actions: _onFalse,
            onAdd: () async {
              final action = await _pickAction(context);
              if (action != null) setState(() => _onFalse.add(action));
            },
            onRemove: (index) => setState(() => _onFalse.removeAt(index)),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: theme.colorScheme.primaryContainer.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.info_outline_rounded,
                  size: 19,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    '自动化只支持既有 7 项设备能力中的 6 项；device.setMode 仅供手动控制。真实执行仍受设备在线与能力掩码约束。',
                    style: theme.textTheme.bodySmall?.copyWith(height: 1.45),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

const _telemetryMetrics = [
  'temperature',
  'humidity',
  'illuminance',
  'pressure',
  'presence',
];
const _deviceAllowedActions = {
  'fan.setPower',
  'ambient_light.setPower',
  'ambient_light.setBrightness',
  'ambient_light.setColor',
  'buzzer.setPower',
  'display.setPower',
};

String _operatorLabel(String op) => switch (op) {
  'gt' => '> 大于',
  'gte' => '≥ 大于等于',
  'lt' => '< 小于',
  'lte' => '≤ 小于等于',
  'eq' => '= 等于',
  'ne' => '≠ 不等于',
  _ => op,
};

class _FormHeading extends StatelessWidget {
  const _FormHeading({required this.icon, required this.title});
  final IconData icon;
  final String title;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 20, color: Theme.of(context).colorScheme.primary),
        const SizedBox(width: 8),
        Text(
          title,
          style: Theme.of(context).textTheme.titleSmall
              ?.copyWith(fontWeight: FontWeight.w800),
        ),
      ],
    );
  }
}

class _ActionSection extends StatelessWidget {
  const _ActionSection({
    required this.title,
    required this.subtitle,
    required this.actions,
    required this.onAdd,
    required this.onRemove,
  });

  final String title;
  final String subtitle;
  final List<AutomationAction> actions;
  final VoidCallback onAdd;
  final ValueChanged<int> onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SurfaceCard(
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
          Text(subtitle, style: theme.textTheme.bodySmall),
          const SizedBox(height: 10),
          if (actions.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text('暂无动作', style: theme.textTheme.bodySmall),
            )
          else
            for (var i = 0; i < actions.length; i++)
              Container(
                margin: const EdgeInsets.only(bottom: 7),
                padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest.withValues(
                    alpha: 0.45,
                  ),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.bolt_rounded,
                      size: 17,
                      color: AppColors.warm,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        describeAction({
                          ...actions[i].toJson(),
                          'params': actions[i].params,
                        }),
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: '移除动作',
                      visualDensity: VisualDensity.compact,
                      onPressed: () => onRemove(i),
                      icon: const Icon(Icons.close_rounded, size: 18),
                    ),
                  ],
                ),
              ),
          const SizedBox(height: 4),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              onPressed: onAdd,
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('添加动作'),
            ),
          ),
        ],
      ),
    );
  }
}

class _ActionChoice {
  const _ActionChoice(this.token, this.title, this.subtitle);
  final String token;
  final String title;
  final String subtitle;
}

const _actionChoices = [
  _ActionChoice('fan_on', '风扇 · 打开', 'fan.setPower = true'),
  _ActionChoice('fan_off', '风扇 · 关闭', 'fan.setPower = false'),
  _ActionChoice('light_on', '环境灯 · 打开', 'ambient_light.setPower = true'),
  _ActionChoice('light_off', '环境灯 · 关闭', 'ambient_light.setPower = false'),
  _ActionChoice(
    'brightness',
    '环境灯 · 设置亮度',
    'ambient_light.setBrightness · 0–100',
  ),
  _ActionChoice('color', '环境灯 · 设置颜色', 'ambient_light.setColor · RGB 预设'),
  _ActionChoice('buzzer_on', '蜂鸣器 · 打开', 'buzzer.setPower = true'),
  _ActionChoice('buzzer_off', '蜂鸣器 · 关闭', 'buzzer.setPower = false'),
  _ActionChoice('display_on', 'OLED 显示 · 打开', 'display.setPower = true'),
  _ActionChoice('display_off', 'OLED 显示 · 关闭', 'display.setPower = false'),
];

Future<AutomationAction?> _pickAction(BuildContext context) async {
  final token = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheetContext) => SafeArea(
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.75,
        maxChildSize: 0.95,
        minChildSize: 0.45,
        builder: (_, controller) => ListView(
          controller: controller,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
          children: [
            Padding(
              padding: const EdgeInsets.only(left: 6, bottom: 8),
              child: Text(
                '选择要执行的动作',
                style: Theme.of(sheetContext).textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
            ),
            for (final choice in _actionChoices)
              ListTile(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                title: Text(
                  choice.title,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                  ),
                ),
                subtitle: Text(
                  choice.subtitle,
                  style: const TextStyle(fontSize: 12),
                ),
                onTap: () => Navigator.pop(sheetContext, choice.token),
              ),
          ],
        ),
      ),
    ),
  );
  if (token == null || !context.mounted) return null;
  switch (token) {
    case 'fan_on':
      return const AutomationAction(
        component: 'fan',
        action: 'setPower',
        params: {'value': true},
      );
    case 'fan_off':
      return const AutomationAction(
        component: 'fan',
        action: 'setPower',
        params: {'value': false},
      );
    case 'light_on':
      return const AutomationAction(
        component: 'ambient_light',
        action: 'setPower',
        params: {'value': true},
      );
    case 'light_off':
      return const AutomationAction(
        component: 'ambient_light',
        action: 'setPower',
        params: {'value': false},
      );
    case 'buzzer_on':
      return const AutomationAction(
        component: 'buzzer',
        action: 'setPower',
        params: {'value': true},
      );
    case 'buzzer_off':
      return const AutomationAction(
        component: 'buzzer',
        action: 'setPower',
        params: {'value': false},
      );
    case 'display_on':
      return const AutomationAction(
        component: 'display',
        action: 'setPower',
        params: {'value': true},
      );
    case 'display_off':
      return const AutomationAction(
        component: 'display',
        action: 'setPower',
        params: {'value': false},
      );
    case 'brightness':
      final controller = TextEditingController(text: '70');
      final value = await showDialog<int>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('设置灯光亮度'),
          content: TextField(
            controller: controller,
            autofocus: true,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: '亮度（0–100）',
              suffixText: '%',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () {
                final parsed = int.tryParse(controller.text.trim());
                if (parsed == null || parsed < 0 || parsed > 100) return;
                Navigator.pop(dialogContext, parsed);
              },
              child: const Text('确定'),
            ),
          ],
        ),
      );
      controller.dispose();
      if (value == null) return null;
      return AutomationAction(
        component: 'ambient_light',
        action: 'setBrightness',
        params: {'value': value},
      );
    case 'color':
      final preset = await showDialog<({int r, int g, int b})>(
        context: context,
        builder: (dialogContext) => SimpleDialog(
          title: const Text('选择灯光颜色'),
          children: [
            for (final color in _ruleColors)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(dialogContext, color.$2),
                child: Row(
                  children: [
                    Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: Color.fromARGB(
                          255,
                          color.$2.r,
                          color.$2.g,
                          color.$2.b,
                        ),
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(color.$1),
                  ],
                ),
              ),
          ],
        ),
      );
      if (preset == null) return null;
      return AutomationAction(
        component: 'ambient_light',
        action: 'setColor',
        params: {
          'value': {'r': preset.r, 'g': preset.g, 'b': preset.b},
        },
      );
  }
  return null;
}

const _ruleColors = <(String, ({int r, int g, int b}))>[
  ('暖白', (r: 255, g: 214, b: 153)),
  ('晨光', (r: 255, g: 179, b: 92)),
  ('薄雾', (r: 160, g: 212, b: 255)),
  ('松绿', (r: 87, g: 204, b: 156)),
  ('暮粉', (r: 255, g: 154, b: 182)),
  ('星紫', (r: 185, g: 150, b: 255)),
];
