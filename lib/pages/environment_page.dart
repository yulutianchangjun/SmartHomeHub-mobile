import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/models.dart';
import '../state/device_controller.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';
import '../widgets/common.dart';

class EnvironmentPage extends ConsumerStatefulWidget {
  const EnvironmentPage({super.key});

  @override
  ConsumerState<EnvironmentPage> createState() => _EnvironmentPageState();
}

class _EnvironmentPageState extends ConsumerState<EnvironmentPage> {
  static const _metrics = [
    'temperature',
    'humidity',
    'illuminance',
    'pressure',
    'presence',
  ];
  String _metric = 'temperature';
  String _interval = 'raw';

  @override
  void initState() {
    super.initState();
    Future.microtask(_reload);
  }

  Future<void> _reload() async {
    final deviceId = ref.read(devicesProvider).selectedId;
    if (deviceId == null) return;
    final to = DateTime.now().toUtc();
    final from = switch (_interval) {
      'raw' => to.subtract(const Duration(minutes: 115)),
      '1m' => to.subtract(const Duration(hours: 23, minutes: 50)),
      _ => to.subtract(const Duration(days: 6, hours: 20)),
    };
    await ref
        .read(devicesProvider.notifier)
        .loadHistory(
          deviceId,
          _metric,
          interval: _interval,
          from: from,
          to: to,
        );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(devicesProvider);
    ref.listen<String?>(devicesProvider.select((s) => s.selectedId), (
      previous,
      next,
    ) {
      if (next != null && next != previous) _reload();
    });
    final deviceId = state.selectedId;
    if (deviceId == null) {
      return const EmptyState(
        icon: Icons.sensors_off_rounded,
        title: '没有可查看的设备',
        message: '连接设备后，这里会展示温度、湿度、光照等环境曲线。',
      );
    }
    final latest = state.latestFor(deviceId);
    final history = state.historyFor(deviceId, _metric);
    final loading = state.isHistoryLoading(deviceId, _metric);
    final error = state.detailErrors[deviceId];

    return RefreshIndicator(
      onRefresh: () async {
        await ref
            .read(devicesProvider.notifier)
            .loadDetail(deviceId, silent: true);
        await _reload();
      },
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 30),
        children: [
          SectionHeader('栖息环境', subtitle: '每一份读数都来自设备的有效遥测'),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final metric in _metrics)
                ChoiceChip(
                  label: Text(metricLabel(metric)),
                  avatar: Icon(
                    metricIcon(metric),
                    size: 18,
                    color: metricColor(metric),
                  ),
                  selected: _metric == metric,
                  onSelected: (_) {
                    if (_metric == metric) return;
                    setState(() => _metric = metric);
                    _reload();
                  },
                ),
            ],
          ),
          const SizedBox(height: 14),
          _MetricSpotlight(metric: _metric, latest: latest),
          const SizedBox(height: 16),
          SurfaceCard(
            padding: const EdgeInsets.fromLTRB(14, 16, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${metricLabel(_metric)}变化',
                        style: Theme.of(context).textTheme.titleSmall
                            ?.copyWith(fontWeight: FontWeight.w800),
                      ),
                    ),
                    SegmentedButton<String>(
                      showSelectedIcon: false,
                      style: const ButtonStyle(
                        visualDensity: VisualDensity.compact,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      segments: const [
                        ButtonSegment(value: 'raw', label: Text('实时')),
                        ButtonSegment(value: '1m', label: Text('1 分钟')),
                        ButtonSegment(value: '1h', label: Text('1 小时')),
                      ],
                      selected: {_interval},
                      onSelectionChanged: (value) {
                        setState(() => _interval = value.first);
                        _reload();
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  _interval == 'raw'
                      ? '最近 2 小时内 · 原始有效点'
                      : (_interval == '1m'
                            ? '最近 24 小时 · 每分钟聚合'
                            : '最近 7 天 · 每小时聚合'),
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  height: 250,
                  child: loading
                      ? const LoadingBlock(message: '正在读取曲线…')
                      : error != null && history == null
                      ? InlineError(message: error, onRetry: _reload)
                      : _HistoryChart(
                          history: history,
                          metric: _metric,
                          interval: _interval,
                        ),
                ),
                if (history != null && history.points.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Icon(
                        Icons.info_outline_rounded,
                        size: 14,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 5),
                      Expanded(
                        child: Text(
                          '${history.points.length} 个${_interval == 'raw' ? '有效' : '聚合'}点 · ${formatTime(history.from)} — ${formatTime(history.to)}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 20),
          SectionHeader('实时指标', subtitle: '来自 latest_telemetry 的最新有效值'),
          const SizedBox(height: 10),
          if (latest.isEmpty)
            SurfactEmpty()
          else
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final item in latest)
                  SizedBox(
                    width: (MediaQuery.sizeOf(context).width - 42) / 2,
                    child: SurfaceCard(
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        children: [
                          Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              color: metricColor(item.metric)
                                  .withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(
                              metricIcon(item.metric),
                              size: 20,
                              color: metricColor(item.metric),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  metricLabel(item.metric),
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${formatMetricValue(item.metric, item.value)} ${item.unit}',
                                  style: Theme.of(context).textTheme.titleSmall
                                      ?.copyWith(fontWeight: FontWeight.w800),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

class SurfactEmpty extends StatelessWidget {
  const SurfactEmpty({super.key});

  @override
  Widget build(BuildContext context) => SurfaceCard(
    child: Row(
      children: [
        const Icon(
          Icons.hourglass_empty_rounded,
          size: 20,
          color: AppColors.aqua,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            '还没有收到有效读数，等待设备上报…',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        ),
      ],
    ),
  );
}

class _MetricSpotlight extends StatelessWidget {
  const _MetricSpotlight({required this.metric, required this.latest});
  final String metric;
  final List<TelemetryLatest> latest;

  @override
  Widget build(BuildContext context) {
    TelemetryLatest? found;
    for (final item in latest) {
      if (item.metric == metric) found = item;
    }
    final color = metricColor(metric);
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: color.withValues(
          alpha: Theme.of(context).brightness == Brightness.dark ? 0.15 : 0.09,
        ),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: color.withValues(alpha: 0.22)),
      ),
      child: Row(
        children: [
          Container(
            width: 58,
            height: 58,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.16),
              shape: BoxShape.circle,
            ),
            child: Icon(metricIcon(metric), color: color, size: 30),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '当前${metricLabel(metric)}',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                const SizedBox(height: 3),
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: found == null
                            ? '--'
                            : formatMetricValue(metric, found.value),
                        style: TextStyle(
                          fontSize: 32,
                          fontWeight: FontWeight.w800,
                          color: color,
                          letterSpacing: -0.8,
                        ),
                      ),
                      TextSpan(
                        text: found == null
                            ? ''
                            : '  ${found.unit.isEmpty ? metricUnit(metric) : found.unit}',
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Icon(
                Icons.schedule_rounded,
                size: 16,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
              const SizedBox(height: 3),
              Text(
                formatRelative(found?.recordedAt),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _HistoryChart extends StatelessWidget {
  const _HistoryChart({
    required this.history,
    required this.metric,
    required this.interval,
  });
  final TelemetryHistory? history;
  final String metric;
  final String interval;

  double? _y(TelemetryHistoryPoint point) {
    if (interval == 'raw') {
      if (point.value is bool) return (point.value as bool) ? 1 : 0;
      if (point.value is num) return (point.value as num).toDouble();
      return null;
    }
    if (metric == 'presence') {
      return point.trueRatio == null ? null : point.trueRatio! * 100;
    }
    return point.avg;
  }

  @override
  Widget build(BuildContext context) {
    final points = history?.points ?? const <TelemetryHistoryPoint>[];
    final spots = <FlSpot>[];
    for (var i = 0; i < points.length; i++) {
      final y = _y(points[i]);
      if (y != null && y.isFinite) spots.add(FlSpot(i.toDouble(), y));
    }
    if (spots.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.show_chart_rounded,
              size: 38,
              color: Theme.of(context).colorScheme.outline,
            ),
            const SizedBox(height: 8),
            Text('这个时间窗还没有曲线', style: Theme.of(context).textTheme.bodyMedium),
            const SizedBox(height: 2),
            Text('稍后下拉刷新试试', style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
      );
    }
    var minY = spots.first.y;
    var maxY = spots.first.y;
    for (final spot in spots) {
      minY = math.min(minY, spot.y);
      maxY = math.max(maxY, spot.y);
    }
    if (metric == 'presence' && interval == 'raw') {
      minY = 0;
      maxY = 1;
    }
    var delta = maxY - minY;
    if (delta.abs() < 0.01) delta = math.max(maxY.abs() * 0.08, 1);
    final low = math.max(0.0, minY - delta * 0.15);
    final high = maxY + delta * 0.15;
    final color = metricColor(metric);
    return LineChart(
      LineChartData(
        minY: low,
        maxY: high,
        clipData: const FlClipData.all(),
        gridData: FlGridData(
          show: true,
          drawVerticalLine: false,
          horizontalInterval: math.max(0.1, (high - low) / 3),
          getDrawingHorizontalLine: (_) => FlLine(
            color: Theme.of(context).colorScheme.outlineVariant
                .withValues(alpha: 0.35),
            strokeWidth: 1,
          ),
        ),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          rightTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          bottomTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 40,
              interval: math.max(0.1, (high - low) / 3),
              getTitlesWidget: (value, meta) => Padding(
                padding: const EdgeInsets.only(right: 4),
                child: Text(
                  metric == 'presence' && interval == 'raw'
                      ? (value >= 0.5 ? '有人' : '无人')
                      : value.toStringAsFixed(value.abs() >= 100 ? 0 : 1),
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(fontSize: 10),
                ),
              ),
            ),
          ),
        ),
        borderData: FlBorderData(show: false),
        lineTouchData: const LineTouchData(
          enabled: true,
          handleBuiltInTouches: true,
        ),
        lineBarsData: [
          LineChartBarData(
            spots: spots,
            isCurved: spots.length > 3,
            preventCurveOverShooting: true,
            color: color,
            barWidth: 2.6,
            isStrokeCapRound: true,
            dotData: FlDotData(show: spots.length < 20),
            belowBarData: BarAreaData(
              show: true,
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  color.withValues(alpha: 0.22),
                  color.withValues(alpha: 0.01),
                ],
              ),
            ),
          ),
        ],
      ),
      duration: const Duration(milliseconds: 220),
    );
  }
}
