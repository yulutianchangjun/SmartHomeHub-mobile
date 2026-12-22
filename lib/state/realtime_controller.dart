import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../core/network/server_url.dart';
import '../core/websocket/stomp_codec.dart';
import '../core/websocket/ws_event.dart';
import '../data/models.dart' show asMap;
import 'session_controller.dart';

enum RealtimePhase { idle, connecting, connected, reconnecting, authFailed }

const Object _realtimeUnset = Object();

class RealtimeState {
  const RealtimeState({
    required this.phase,
    required this.attempt,
    required this.resyncToken,
    this.epoch,
    this.lastSequence = 0,
    this.lastError,
    this.protocolUnsupported = false,
  });

  final RealtimePhase phase;
  final int attempt;

  /// Incremented on every (re)connect and on every sequence gap. Data
  /// controllers treat this as "fetch an authoritative REST snapshot".
  final int resyncToken;
  final String? epoch;
  final int lastSequence;
  final String? lastError;
  final bool protocolUnsupported;

  bool get connected => phase == RealtimePhase.connected;

  RealtimeState copyWith({
    RealtimePhase? phase,
    int? attempt,
    int? resyncToken,
    Object? epoch = _realtimeUnset,
    int? lastSequence,
    Object? lastError = _realtimeUnset,
    bool? protocolUnsupported,
  }) => RealtimeState(
    phase: phase ?? this.phase,
    attempt: attempt ?? this.attempt,
    resyncToken: resyncToken ?? this.resyncToken,
    epoch: identical(epoch, _realtimeUnset) ? this.epoch : epoch as String?,
    lastSequence: lastSequence ?? this.lastSequence,
    lastError: identical(lastError, _realtimeUnset)
        ? this.lastError
        : lastError as String?,
    protocolUnsupported: protocolUnsupported ?? this.protocolUnsupported,
  );
}

/// Exponential backoff schedule from the recovery contract: 1,2,4,8,16,30
/// seconds with ±20% jitter on the chosen step. Exposed for unit tests.
Duration nextBackoff(int failedAttempt, [Random? random]) {
  const schedule = [1, 2, 4, 8, 16, 30];
  final index = (failedAttempt - 1).clamp(0, schedule.length - 1);
  final rng = random ?? Random();
  final factor = 0.8 + rng.nextDouble() * 0.4;
  return Duration(milliseconds: (schedule[index] * 1000 * factor).round());
}

final realtimeProvider = NotifierProvider<RealtimeController, RealtimeState>(
  RealtimeController.new,
);

class RealtimeController extends Notifier<RealtimeState> {
  final StreamController<WsEvent> _events =
      StreamController<WsEvent>.broadcast();
  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _socketSub;
  StompFrameParser _parser = StompFrameParser();
  final Random _rng = Random();
  final LinkedHashSet<String> _seenEventIds = LinkedHashSet<String>();
  Timer? _retryTimer;
  Timer? _heartbeatTimer;
  Timer? _watchdogTimer;
  Timer? _connectTimer;

  String _credentialsKey = '';
  int _generation = 0;
  int _attempt = 0;
  String? _currentEpoch;
  int _lastSeq = 0;
  DateTime _lastFrameAt = DateTime.now();
  bool _disposed = false;
  bool _started = false;

  Stream<WsEvent> get events => _events.stream;

  @override
  RealtimeState build() {
    ref.listen<SessionState>(sessionProvider, (_, next) => _syncSession(next));
    ref.onDispose(_dispose);
    Future.microtask(() {
      if (!_disposed) _syncSession(ref.read(sessionProvider));
    });
    return const RealtimeState(
      phase: RealtimePhase.idle,
      attempt: 0,
      resyncToken: 0,
    );
  }

  String _keyFor(SessionState session) =>
      session.isAuthenticated ? '${session.serverUrl}|${session.token}' : '';

  void _syncSession(SessionState session) {
    if (_disposed) return;
    final key = _keyFor(session);
    if (key == _credentialsKey && _started) return;
    _credentialsKey = key;
    _started = true;
    _dropTransport();
    if (key.isEmpty) {
      _attempt = 0;
      _currentEpoch = null;
      _lastSeq = 0;
      _seenEventIds.clear();
      state = state.copyWith(
        phase: RealtimePhase.idle,
        attempt: 0,
        lastSequence: 0,
        epoch: null,
        lastError: null,
        protocolUnsupported: false,
      );
      return;
    }
    _attempt = 0;
    _currentEpoch = null;
    _lastSeq = 0;
    _seenEventIds.clear();
    _beginConnect(error: null);
  }

  void _beginConnect({required String? error}) {
    if (_disposed) return;
    final session = ref.read(sessionProvider);
    if (!session.isAuthenticated) return;
    _retryTimer?.cancel();
    _generation++;
    final generation = _generation;
    _parser = StompFrameParser();
    state = state.copyWith(
      phase: _attempt == 0
          ? RealtimePhase.connecting
          : RealtimePhase.reconnecting,
      attempt: _attempt,
      lastError: error ?? (_attempt == 0 ? null : state.lastError),
    );
    _connect(generation, session.serverUrl, session.token!);
  }

  Future<void> _connect(int generation, String serverUrl, String token) async {
    try {
      final url = wsUrlFor(serverUrl);
      final channel = WebSocketChannel.connect(Uri.parse(url));
      _channel = channel;
      await channel.ready;
      if (_disposed || generation != _generation) {
        await channel.sink.close();
        return;
      }
      _lastFrameAt = DateTime.now();
      _socketSub = channel.stream.listen(
        (data) => _onRawData(data, generation),
        onDone: () => _handleDrop(generation, '实时连接已断开'),
        onError: (Object error, StackTrace stack) =>
            _handleDrop(generation, '实时连接异常'),
        cancelOnError: false,
      );
      channel.sink.add(
        StompCodec.encode(
          'CONNECT',
          headers: {
            'accept-version': '1.2',
            'host': Uri.parse(url).authority,
            'Authorization': 'Bearer $token',
            'heart-beat': '10000,10000',
          },
        ),
      );
      _connectTimer?.cancel();
      _connectTimer = Timer(
        const Duration(seconds: 12),
        () => _handleDrop(generation, '实时连接超时'),
      );
    } catch (_) {
      if (generation == _generation) {
        _handleDrop(generation, '无法建立实时连接');
      }
    }
  }

  void _onRawData(dynamic data, int generation) {
    if (generation != _generation || _disposed) return;
    final String text;
    if (data is String) {
      text = data;
    } else if (data is List<int>) {
      text = utf8.decode(data, allowMalformed: true);
    } else {
      return;
    }
    _lastFrameAt = DateTime.now();
    List<StompFrame> frames;
    try {
      frames = _parser.addChunk(text);
    } catch (_) {
      _protocolFailure(generation, '实时消息格式错误');
      return;
    }
    for (final frame in frames) {
      _onFrame(frame, generation);
      if (generation != _generation || _disposed) break;
    }
  }

  void _onFrame(StompFrame frame, int generation) {
    switch (frame.command) {
      case 'CONNECTED':
        _onConnected(frame, generation);
      case 'MESSAGE':
        _onMessage(frame);
      case 'ERROR':
        final code = frame.header('code') ?? '';
        final message = frame.header('message') ?? frame.body;
        if (code.startsWith('AUTH_')) {
          _authFailed(generation, code);
        } else {
          _protocolFailure(
            generation,
            message.isEmpty ? '实时连接被服务器拒绝' : message,
          );
        }
      case 'RECEIPT':
        // Receipts are informational only; the contract does not require one.
        break;
      default:
        // Unknown STOMP commands are ignored.
        break;
    }
  }

  void _onConnected(StompFrame frame, int generation) {
    if (generation != _generation) return;
    _connectTimer?.cancel();
    _attempt = 0;
    _currentEpoch = null;
    _lastSeq = 0;
    _seenEventIds.clear();
    final previous = state;
    state = state.copyWith(
      phase: RealtimePhase.connected,
      attempt: 0,
      epoch: null,
      lastSequence: 0,
      lastError: null,
      protocolUnsupported: false,
      resyncToken: previous.resyncToken + 1,
    );
    try {
      _channel?.sink.add(
        StompCodec.encode(
          'SUBSCRIBE',
          headers: {
            'id': 'sub-0',
            'destination': '/topic/events',
            'ack': 'auto',
          },
        ),
      );
    } catch (_) {
      _handleDrop(generation, '订阅实时事件失败');
      return;
    }
    _startHeartbeat(generation);
  }

  void _startHeartbeat(int generation) {
    _heartbeatTimer?.cancel();
    _watchdogTimer?.cancel();
    _heartbeatTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      if (generation != _generation || state.phase != RealtimePhase.connected) {
        return;
      }
      try {
        _channel?.sink.add('\n');
      } catch (_) {
        _handleDrop(generation, '实时连接心跳发送失败');
      }
    });
    _watchdogTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (generation != _generation || state.phase != RealtimePhase.connected) {
        return;
      }
      // Two negotiated 10s server heart-beats missed (plus a small grace).
      if (DateTime.now().difference(_lastFrameAt).inMilliseconds > 25000) {
        _handleDrop(generation, '实时连接心跳超时');
      }
    });
  }

  void _onMessage(StompFrame frame) {
    if (state.protocolUnsupported) return;
    final WsEvent event;
    try {
      final decoded = jsonDecode(frame.body);
      event = WsEvent.fromJson(asMap(decoded));
    } catch (_) {
      _protocolFailure(_generation, '实时事件不是合法 JSON');
      return;
    }
    if (event.eventId.isEmpty) return;
    if (!event.supportedSchemaVersion) {
      state = state.copyWith(
        protocolUnsupported: true,
        resyncToken: state.resyncToken + 1,
        lastError: '实时协议版本不兼容，已回退到 REST 轮询',
      );
      return;
    }
    if (!_seenEventIds.add(event.eventId)) return;
    if (_seenEventIds.length > 1000) _seenEventIds.remove(_seenEventIds.first);

    var needsResync = false;
    if (_currentEpoch == null) {
      _currentEpoch = event.epoch;
      _lastSeq = event.sequence;
      needsResync = event.sequence != 1;
    } else if (event.epoch != _currentEpoch) {
      _currentEpoch = event.epoch;
      _lastSeq = event.sequence;
      needsResync = event.sequence != 1;
    } else if (event.sequence <= _lastSeq) {
      // Replayed or reordered older event: never rewind projection state.
      return;
    } else if (event.sequence != _lastSeq + 1) {
      _lastSeq = event.sequence;
      needsResync = true;
    } else {
      _lastSeq = event.sequence;
    }
    state = state.copyWith(
      epoch: _currentEpoch,
      lastSequence: _lastSeq,
      resyncToken: needsResync ? state.resyncToken + 1 : state.resyncToken,
    );
    if (WsEvent.supportedTypes.contains(event.type)) {
      _events.add(event);
    }
  }

  void _protocolFailure(int generation, String message) {
    if (generation != _generation) return;
    _handleDrop(generation, message);
  }

  void _authFailed(int generation, String code) {
    if (generation != _generation) return;
    _dropTransport();
    state = state.copyWith(
      phase: RealtimePhase.authFailed,
      lastError: '实时连接认证失败',
    );
    ref.read(sessionProvider.notifier).expireSession('登录已过期，请重新登录');
  }

  void _handleDrop(int generation, String reason) {
    if (generation != _generation || _disposed) return;
    _dropTransport();
    _attempt++;
    final delay = nextBackoff(_attempt, _rng);
    state = state.copyWith(
      phase: RealtimePhase.reconnecting,
      attempt: _attempt,
      lastError: reason,
    );
    _retryTimer?.cancel();
    _retryTimer = Timer(delay, () => _beginConnect(error: state.lastError));
  }

  void _dropTransport() {
    _connectTimer?.cancel();
    _heartbeatTimer?.cancel();
    _watchdogTimer?.cancel();
    _retryTimer?.cancel();
    _socketSub?.cancel();
    _socketSub = null;
    try {
      _channel?.sink.close();
    } catch (_) {
      // Socket already closed.
    }
    _channel = null;
  }

  /// User-triggered retry from the realtime status pill/menu.
  void reconnectNow() {
    if (_disposed) return;
    final session = ref.read(sessionProvider);
    if (!session.isAuthenticated) return;
    _generation++;
    _dropTransport();
    _attempt = 0;
    _currentEpoch = null;
    _lastSeq = 0;
    _seenEventIds.clear();
    _beginConnect(error: null);
  }

  void _dispose() {
    _disposed = true;
    _generation++;
    _dropTransport();
    _events.close();
  }
}
