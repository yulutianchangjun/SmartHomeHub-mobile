import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/error/app_exception.dart';
import '../core/websocket/ws_event.dart';
import '../data/models.dart' as m;
import 'session_controller.dart';
import 'realtime_controller.dart';

const Object _unsetDevices = Object();

/// UI projection of the selected device. Device state (reported by the
/// hardware) is kept separate from command status (accepted / executing /
/// finished by the command service).
class DevicesState {
  const DevicesState({
    this.devices = const [],
    this.selectedId,
    this.views = const {},
    this.latest = const {},
    this.histories = const {},
    this.historyLoading = const {},
    this.events = const {},
    this.commands = const {},
    this.loadingDevices = false,
    this.deviceListError,
    this.detailLoading = const {},
    this.detailErrors = const {},
    this.eventsLoading = const {},
    this.commandQuery = '',
  });

  final List<m.DeviceSummary> devices;
  final String? selectedId;
  final Map<String, m.DeviceView> views;
  final Map<String, List<m.TelemetryLatest>> latest;
  final Map<String, Map<String, m.TelemetryHistory>> histories;
  final Set<String> historyLoading;
  final Map<String, List<m.DeviceEvent>> events;
  final Map<String, List<m.CommandDto>> commands;
  final bool loadingDevices;
  final String? deviceListError;
  final Set<String> detailLoading;
  final Map<String, String> detailErrors;
  final Set<String> eventsLoading;
  final String commandQuery;

  m.DeviceSummary? summaryFor(String id) {
    for (final d in devices) {
      if (d.deviceId == id) return d;
    }
    return views[id]?.summary;
  }

  m.DeviceView? viewFor(String id) => views[id];
  List<m.TelemetryLatest> latestFor(String id) => latest[id] ?? const [];

  m.TelemetryHistory? historyFor(String id, String metric) =>
      histories[id]?[metric];

  List<m.DeviceEvent> eventsFor(String id) => events[id] ?? const [];
  List<m.CommandDto> commandsFor(String id) => commands[id] ?? const [];
  String historyKey(String id, String metric) => '$id|$metric';
  bool isHistoryLoading(String id, String metric) =>
      historyLoading.contains(historyKey(id, metric));

  DevicesState copyWith({
    List<m.DeviceSummary>? devices,
    Object? selectedId = _unsetDevices,
    Map<String, m.DeviceView>? views,
    Map<String, List<m.TelemetryLatest>>? latest,
    Map<String, Map<String, m.TelemetryHistory>>? histories,
    Set<String>? historyLoading,
    Map<String, List<m.DeviceEvent>>? events,
    Map<String, List<m.CommandDto>>? commands,
    bool? loadingDevices,
    Object? deviceListError = _unsetDevices,
    Set<String>? detailLoading,
    Map<String, String>? detailErrors,
    Set<String>? eventsLoading,
    String? commandQuery,
  }) => DevicesState(
    devices: devices ?? this.devices,
    selectedId: identical(selectedId, _unsetDevices)
        ? this.selectedId
        : selectedId as String?,
    views: views ?? this.views,
    latest: latest ?? this.latest,
    histories: histories ?? this.histories,
    historyLoading: historyLoading ?? this.historyLoading,
    events: events ?? this.events,
    commands: commands ?? this.commands,
    loadingDevices: loadingDevices ?? this.loadingDevices,
    deviceListError: identical(deviceListError, _unsetDevices)
        ? this.deviceListError
        : deviceListError as String?,
    detailLoading: detailLoading ?? this.detailLoading,
    detailErrors: detailErrors ?? this.detailErrors,
    eventsLoading: eventsLoading ?? this.eventsLoading,
    commandQuery: commandQuery ?? this.commandQuery,
  );
}

final devicesProvider = NotifierProvider<DeviceController, DevicesState>(
  DeviceController.new,
);

class DeviceController extends Notifier<DevicesState> {
  StreamSubscription<WsEvent>? _eventSub;
  Timer? _pollTimer;
  int _epoch = 0;
  bool _refreshing = false;
  final Map<String, int> _detailRequest = {};
  final Map<String, int> _historyRequest = {};

  @override
  DevicesState build() {
    ref.listen<SessionState>(sessionProvider, (previous, next) {
      final previousKey = previous?.isAuthenticated == true
          ? '${previous!.serverUrl}|${previous.token}'
          : '';
      final nextKey = next.isAuthenticated
          ? '${next.serverUrl}|${next.token}'
          : '';
      if (previousKey == nextKey) return;
      _epoch++;
      _eventSub?.cancel();
      _eventSub = null;
      _refreshing = false;
      _detailRequest.clear();
      _historyRequest.clear();
      if (nextKey.isEmpty) {
        state = const DevicesState();
        return;
      }
      state = const DevicesState(loadingDevices: true);
      _bindEvents();
      unawaited(loadDevices());
      _startPolling();
    });
    ref.listen<int>(realtimeProvider.select((s) => s.resyncToken), (
      previous,
      next,
    ) {
      if (previous == null || next <= previous) return;
      if (!ref.read(sessionProvider).isAuthenticated) return;
      unawaited(syncFromSnapshot());
    });
    ref.onDispose(() {
      _epoch++;
      _eventSub?.cancel();
      _pollTimer?.cancel();
    });
    Future.microtask(() {
      final session = ref.read(sessionProvider);
      if (!session.isAuthenticated || _eventSub != null) return;
      state = const DevicesState(loadingDevices: true);
      _bindEvents();
      unawaited(loadDevices());
      _startPolling();
    });
    return const DevicesState();
  }

  void _bindEvents() {
    _eventSub = ref.read(realtimeProvider.notifier).events.listen(_onEvent);
  }

  void _startPolling() {
    _pollTimer?.cancel();
    // A conservative fallback for environments where the socket cannot be
    // established: visibility/state stay fresh without spamming the server.
    _pollTimer = Timer.periodic(const Duration(seconds: 25), (_) {
      if (!ref.read(sessionProvider).isAuthenticated) return;
      if (ref.read(realtimeProvider).connected) return;
      final id = state.selectedId;
      if (id != null) unawaited(loadDetail(id, silent: true));
    });
  }

  void _maybeExpire(Object error) {
    if (isSessionExpired(error)) {
      ref.read(sessionProvider.notifier).expireSession(friendlyError(error));
    }
  }

  Future<void> loadDevices({bool showBusy = true}) async {
    final epoch = _epoch;
    if (!ref.read(sessionProvider).isAuthenticated) return;
    if (showBusy && !state.loadingDevices) {
      state = state.copyWith(loadingDevices: true, deviceListError: null);
    }
    try {
      final list = await ref.read(apiProvider).getDevices();
      if (epoch != _epoch) return;
      var selected = state.selectedId;
      if (selected == null || !list.any((d) => d.deviceId == selected)) {
        selected = list.isEmpty ? null : list.first.deviceId;
      }
      state = state.copyWith(
        devices: list,
        selectedId: selected,
        loadingDevices: false,
        deviceListError: null,
      );
      if (selected != null) {
        await loadDetail(selected, silent: state.views.containsKey(selected));
      }
    } catch (error) {
      if (epoch != _epoch) return;
      _maybeExpire(error);
      state = state.copyWith(
        loadingDevices: false,
        deviceListError: friendlyError(error),
      );
    }
  }

  Future<void> syncFromSnapshot() async {
    if (_refreshing) return;
    _refreshing = true;
    try {
      await loadDevices(showBusy: false);
    } finally {
      _refreshing = false;
    }
  }

  Future<void> selectDevice(String id) async {
    state = state.copyWith(selectedId: id);
    await loadDetail(id, silent: state.views.containsKey(id));
  }

  Future<m.DeviceBinding> bindDevice(String sn) async {
    final epoch = _epoch;
    final binding = await ref.read(apiProvider).bindDevice(sn);
    if (epoch != _epoch) return binding;
    await loadDevices(showBusy: false);
    if (epoch != _epoch) return binding;
    await selectDevice(binding.deviceId);
    return binding;
  }

  Future<void> unbindDevice(String deviceId) async {
    final epoch = _epoch;
    await ref.read(apiProvider).unbindDevice(deviceId);
    if (epoch != _epoch) return;
    if (state.selectedId == deviceId) {
      state = state.copyWith(selectedId: null);
    }
    await loadDevices(showBusy: false);
  }

  Future<void> loadDetail(String id, {bool silent = false}) async {
    final epoch = _epoch;
    final request = (_detailRequest[id] ?? 0) + 1;
    _detailRequest[id] = request;
    if (!silent) {
      state = state.copyWith(
        detailLoading: {...state.detailLoading, id},
        detailErrors: {...state.detailErrors}..remove(id),
      );
    }
    final api = ref.read(apiProvider);
    try {
      final results = await Future.wait<Object>([
        api.getDevice(id),
        api.getLatestTelemetry(id),
        api.getEvents(id, page: 1, size: 30),
        api.getCommands(deviceId: id, page: 1, size: 30),
      ]);
      if (epoch != _epoch || _detailRequest[id] != request) return;
      final view = results[0] as m.DeviceView;
      final latest = results[1] as List<m.TelemetryLatest>;
      final eventPage = results[2] as m.PageResult<m.DeviceEvent>;
      final commandPage = results[3] as m.PageResult<m.CommandDto>;
      state = state.copyWith(
        views: {...state.views, id: view},
        latest: {...state.latest, id: latest},
        events: {...state.events, id: eventPage.items},
        commands: {...state.commands, id: commandPage.items},
        detailLoading: {...state.detailLoading}..remove(id),
        detailErrors: {...state.detailErrors}..remove(id),
      );
      // Keep the list summary in sync with the richer view.
      final updated = state.devices
          .map((d) => d.deviceId == id ? view.summary : d)
          .toList(growable: false);
      state = state.copyWith(devices: updated);
    } catch (error) {
      if (epoch != _epoch || _detailRequest[id] != request) return;
      _maybeExpire(error);
      state = state.copyWith(
        detailLoading: {...state.detailLoading}..remove(id),
        detailErrors: {...state.detailErrors, id: friendlyError(error)},
      );
    }
  }

  Future<void> loadHistory(
    String deviceId,
    String metric, {
    required String interval,
    required DateTime from,
    required DateTime to,
  }) async {
    final epoch = _epoch;
    final key = state.historyKey(deviceId, metric);
    final request = (_historyRequest[key] ?? 0) + 1;
    _historyRequest[key] = request;
    state = state.copyWith(
      historyLoading: {...state.historyLoading, key},
      detailErrors: {...state.detailErrors}..remove(deviceId),
    );
    try {
      final history = await ref
          .read(apiProvider)
          .getHistory(
            deviceId: deviceId,
            metric: metric,
            interval: interval,
            from: from,
            to: to,
          );
      if (epoch != _epoch || _historyRequest[key] != request) return;
      state = state.copyWith(
        histories: {
          ...state.histories,
          deviceId: {
            ...(state.histories[deviceId] ??
                const <String, m.TelemetryHistory>{}),
            metric: history,
          },
        },
        historyLoading: {...state.historyLoading}..remove(key),
      );
    } catch (error) {
      if (epoch != _epoch || _historyRequest[key] != request) return;
      _maybeExpire(error);
      state = state.copyWith(
        historyLoading: {...state.historyLoading}..remove(key),
        detailErrors: {...state.detailErrors, deviceId: friendlyError(error)},
      );
    }
  }

  Future<void> loadEvents(String id) async {
    final epoch = _epoch;
    state = state.copyWith(eventsLoading: {...state.eventsLoading, id});
    try {
      final page = await ref.read(apiProvider).getEvents(id, page: 1, size: 30);
      if (epoch != _epoch) return;
      state = state.copyWith(
        events: {...state.events, id: page.items},
        eventsLoading: {...state.eventsLoading}..remove(id),
      );
    } catch (error) {
      if (epoch != _epoch) return;
      _maybeExpire(error);
      state = state.copyWith(
        eventsLoading: {...state.eventsLoading}..remove(id),
      );
    }
  }

  Future<void> loadCommands(String id) async {
    final epoch = _epoch;
    try {
      final page = await ref
          .read(apiProvider)
          .getCommands(deviceId: id, page: 1, size: 30);
      if (epoch != _epoch) return;
      state = state.copyWith(commands: {...state.commands, id: page.items});
    } catch (error) {
      _maybeExpire(error);
    }
  }

  /// Commands are created through the REST command service; the returned
  /// object is only the pending acknowledgement. Final state always arrives
  /// via `command.status` or a re-read, never from a button tap.
  Future<m.CommandDto> sendCommand({
    required String deviceId,
    required String component,
    required String action,
    required Map<String, dynamic> params,
    int? timeoutMs,
  }) async {
    final command = await ref
        .read(apiProvider)
        .createCommand(
          deviceId,
          component: component,
          action: action,
          params: params,
          timeoutMs: timeoutMs,
        );
    _upsertCommand(command);
    return command;
  }

  void _upsertCommand(m.CommandDto command) {
    final current = state.commands[command.deviceId] ?? const <m.CommandDto>[];
    final existing = current.indexWhere(
      (c) => c.commandId == command.commandId,
    );
    final next = [...current];
    if (existing >= 0) {
      next[existing] = command;
    } else {
      next.insert(0, command);
    }
    next.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    state = state.copyWith(
      commands: {...state.commands, command.deviceId: next},
    );
  }

  void _onEvent(WsEvent event) {
    final id = event.deviceId.isEmpty
        ? event.data['deviceId']?.toString() ?? ''
        : event.deviceId;
    if (id.isEmpty) return;
    switch (event.type) {
      case 'telemetry.reading':
        try {
          _applyTelemetry(TelemetryReadingPush.fromEvent(event));
        } catch (_) {
          // Malformed push: the next REST snapshot repairs the projection.
        }
      case 'device.state':
        try {
          _applyState(DeviceStatePush.fromEvent(event));
        } catch (_) {}
      case 'device.availability':
        try {
          _applyAvailability(AvailabilityPush.fromEvent(event));
        } catch (_) {}
      case 'command.status':
        try {
          _upsertCommand(m.CommandDto.fromJson(event.data));
        } catch (_) {}
      case 'device.event':
        if (state.events.containsKey(id)) unawaited(loadEvents(id));
      case 'config.status':
        if (state.views.containsKey(id)) {
          unawaited(loadDetail(id, silent: true));
        }
    }
  }

  void _applyTelemetry(TelemetryReadingPush push) {
    final id = push.deviceId;
    final map = <String, m.TelemetryLatest>{
      for (final item in state.latest[id] ?? const <m.TelemetryLatest>[])
        item.metric: item,
    };
    for (final point in push.points) {
      map[point.metric] = m.TelemetryLatest(
        deviceId: id,
        metric: point.metric,
        value: point.value,
        unit: point.unit,
        recordedAt: push.recordedAt,
        receivedAt: push.receivedAt,
      );
    }
    final sorted = map.values.toList()
      ..sort((a, b) => a.metric.compareTo(b.metric));
    state = state.copyWith(latest: {...state.latest, id: sorted});
  }

  void _applyState(DeviceStatePush push) {
    final view = state.views[push.deviceId];
    if (view == null) return;
    final summary = view.summary.copyWith(stateReportedAt: push.reportedAt);
    state = state.copyWith(
      views: {
        ...state.views,
        push.deviceId: view.copyWith(
          summary: summary,
          state: push.state,
          stateReceivedAt: push.receivedAt,
        ),
      },
      devices: state.devices
          .map((d) => d.deviceId == push.deviceId ? summary : d)
          .toList(growable: false),
    );
  }

  void _applyAvailability(AvailabilityPush push) {
    final id = push.deviceId;
    state = state.copyWith(
      devices: state.devices
          .map(
            (d) => d.deviceId == id
                ? d.copyWith(
                    availability: push.availability,
                    online: push.online,
                    lastSeenAt: push.lastSeenAt,
                    availabilityChangedAt: push.availabilityChangedAt,
                  )
                : d,
          )
          .toList(growable: false),
      views: state.views.containsKey(id)
          ? {
              ...state.views,
              id: state.views[id]!.copyWith(
                summary: state.views[id]!.summary.copyWith(
                  availability: push.availability,
                  online: push.online,
                  lastSeenAt: push.lastSeenAt,
                  availabilityChangedAt: push.availabilityChangedAt,
                ),
              ),
            }
          : state.views,
    );
  }
}
