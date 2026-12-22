import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

const kMetricOrder = [
  'temperature',
  'humidity',
  'pressure',
  'illuminance',
  'presence',
];

String metricLabel(String metric) => switch (metric) {
  'temperature' => '温度',
  'humidity' => '湿度',
  'pressure' => '气压',
  'illuminance' => '光照',
  'presence' => '人体存在',
  _ => metric,
};

String metricUnit(String metric) => switch (metric) {
  'temperature' => '°C',
  'humidity' => '%RH',
  'pressure' => 'hPa',
  'illuminance' => 'lx',
  'presence' => '',
  _ => '',
};

IconData metricIcon(String metric) => switch (metric) {
  'temperature' => Icons.thermostat_rounded,
  'humidity' => Icons.water_drop_rounded,
  'pressure' => Icons.speed_rounded,
  'illuminance' => Icons.light_mode_rounded,
  'presence' => Icons.sensors_rounded,
  _ => Icons.sensors_rounded,
};

Color metricColor(String metric) => switch (metric) {
  'temperature' => const Color(0xFFE4763D),
  'humidity' => const Color(0xFF2C86D8),
  'pressure' => const Color(0xFF7C62D8),
  'illuminance' => const Color(0xFFE7A62D),
  'presence' => AppColors.aqua,
  _ => AppColors.aqua,
};

String formatMetricValue(String metric, Object? value) {
  if (value == null) return '—';
  if (metric == 'presence') {
    if (value is bool) return value ? '有人' : '无人';
    return value.toString();
  }
  if (value is num) {
    if (metric == 'temperature' || metric == 'humidity') {
      return value.toStringAsFixed(1);
    }
    if (metric == 'pressure') return value.toStringAsFixed(1);
    if (metric == 'illuminance') {
      return value == value.roundToDouble()
          ? value.toStringAsFixed(0)
          : value.toStringAsFixed(1);
    }
  }
  return value.toString();
}

String two(int v) => v.toString().padLeft(2, '0');

String formatClock(DateTime dt) {
  final local = dt.toLocal();
  return '${two(local.hour)}:${two(local.minute)}';
}

String formatTime(DateTime? dt, {bool seconds = false}) {
  if (dt == null) return '—';
  final local = dt.toLocal();
  return '${local.month}/${local.day} ${two(local.hour)}:${two(local.minute)}'
      '${seconds ? ':${two(local.second)}' : ''}';
}

String formatFullTime(DateTime? dt) {
  if (dt == null) return '—';
  final local = dt.toLocal();
  return '${local.year}-${two(local.month)}-${two(local.day)} '
      '${two(local.hour)}:${two(local.minute)}:${two(local.second)}';
}

String formatRelative(DateTime? dt) {
  if (dt == null) return '暂无记录';
  final diff = DateTime.now().toUtc().difference(dt.toUtc());
  if (diff.isNegative) return '刚刚';
  if (diff.inSeconds < 10) return '刚刚';
  if (diff.inSeconds < 60) return '${diff.inSeconds} 秒前';
  if (diff.inMinutes < 60) return '${diff.inMinutes} 分钟前';
  if (diff.inHours < 24) return '${diff.inHours} 小时前';
  if (diff.inDays < 30) return '${diff.inDays} 天前';
  return formatTime(dt);
}

String formatDurationFromMs(int? ms) {
  if (ms == null) return '—';
  if (ms < 1000) return '$ms ms';
  final seconds = ms / 1000;
  if (seconds < 60) {
    return '${seconds.toStringAsFixed(seconds == seconds.roundToDouble() ? 0 : 1)} 秒';
  }
  final minutes = ms / 60000;
  return '${minutes.toStringAsFixed(minutes == minutes.roundToDouble() ? 0 : 1)} 分钟';
}

String eventTypeLabel(String type) => switch (type) {
  'device_boot' => '设备启动',
  'config_applied' => '配置已应用',
  'automation_applied' => '自动化已应用',
  'automation_executed' => '自动化已执行',
  'telemetry_invalid' => '遥测数据无效',
  _ => type,
};

String commandStatusLabel(String status) => switch (status) {
  'CREATED' => '已创建',
  'PUBLISHED' => '已发布',
  'RECEIVED' => '设备已接收',
  'EXECUTING' => '执行中',
  'SUCCEEDED' => '执行成功',
  'FAILED' => '执行失败',
  'TIMEOUT' => '执行超时',
  _ => status,
};

String engineLabel(String engine) => engine == 'DEVICE' ? '设备本地' : '后端规则';

String edgeLabel(String edge) => edge == 'onFalse' ? '条件不成立' : '条件成立';

String severityLabel(String s) => switch (s.toUpperCase()) {
  'INFO' => '信息',
  'WARNING' || 'WARN' => '警告',
  'ERROR' => '错误',
  'CRITICAL' => '严重',
  _ => s,
};

String automationSummary(
  Map<String, dynamic> trigger,
  Map<String, dynamic> condition,
) {
  final metric = trigger['metric']?.toString() ?? '—';
  final op = condition['operator']?.toString() ?? 'eq';
  final value = condition['value'];
  final symbol = switch (op) {
    'gt' => '>',
    'gte' => '≥',
    'lt' => '<',
    'lte' => '≤',
    'eq' => '=',
    'ne' => '≠',
    _ => op,
  };
  final text = metric == 'presence'
      ? (value == true ? '有人' : '无人')
      : '${formatMetricValue(metric, value)} ${metricUnit(metric)}'.trim();
  return '${metricLabel(metric)} $symbol $text';
}

String describeAction(Map<String, dynamic> action) {
  final component = action['component']?.toString() ?? '';
  final name = action['action']?.toString() ?? '';
  final params = action['params'];
  final value = params is Map ? params['value'] : null;
  return switch ('$component.$name') {
    'fan.setPower' => value == true ? '打开风扇' : '关闭风扇',
    'ambient_light.setPower' => value == true ? '开灯' : '关灯',
    'ambient_light.setBrightness' => '亮度 $value%',
    'ambient_light.setColor' => '设置灯光颜色',
    'buzzer.setPower' => value == true ? '蜂鸣器响' : '蜂鸣器停',
    'display.setPower' => value == true ? '点亮屏幕' : '关闭屏幕',
    _ => '$component.$name',
  };
}

String describeCommand(Map<String, dynamic> command) {
  final component = command['component']?.toString() ?? '';
  final action = command['action']?.toString() ?? '';
  final params = command['params'];
  final value = params is Map ? params['value'] : null;
  final key = '$component.$action';
  String describe(dynamic v) => switch (key) {
    'fan.setPower' => v == true ? '打开风扇' : '关闭风扇',
    'ambient_light.setPower' => v == true ? '开灯' : '关灯',
    'ambient_light.setBrightness' => '亮度 $v%',
    'ambient_light.setColor' => '设置灯光颜色',
    'buzzer.setPower' => v == true ? '蜂鸣器响' : '蜂鸣器停',
    'display.setPower' => v == true ? '点亮屏幕' : '关闭屏幕',
    'device.setMode' => v == 'manual' ? '切换手动模式' : '切换自动模式',
    _ => key,
  };
  if (key == 'ambient_light.setColor' && value is Map) {
    return '颜色 (${value['r']}, ${value['g']}, ${value['b']})';
  }
  return describe(value);
}

String commandStatusDetail(
  String status,
  String? errorCode,
  String? errorMessage,
) {
  if (status == 'FAILED' || status == 'TIMEOUT') {
    final text = errorMessage ?? errorCode ?? '';
    return text.isEmpty ? '命令未完成' : text;
  }
  return switch (status) {
    'CREATED' => '命令已提交，等待发布',
    'PUBLISHED' => '已发往设备，等待确认',
    'RECEIVED' => '设备已收到，等待执行',
    'EXECUTING' => '设备正在执行',
    'SUCCEEDED' => '设备已成功执行',
    _ => '等待设备回报',
  };
}
