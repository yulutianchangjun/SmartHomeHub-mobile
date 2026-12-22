import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/error/app_exception.dart';
import '../core/websocket/ws_event.dart';
import '../data/models.dart';
import 'realtime_controller.dart';
import 'session_controller.dart';

class AutomationState {
  const AutomationState({
    this.rules = const [],
    this.logs = const [],
    this.loadingRules = false,
    this.loadingLogs = false,
    this.mutating = false,
    this.rulesError,
    this.logsError,
    this.logTotal = 0,
    this.logPage = 0,
    this.logTotalPages = 0,
    this.mutationError,
  });

  final List<AutomationRule> rules;
  final List<AutomationLog> logs;
  final bool loadingRules;
  final bool loadingLogs;
  final bool mutating;
  final String? rulesError;
  final String? logsError;
  final int logTotal;
  final int logPage;
  final int logTotalPages;
  final String? mutationError;

  bool get hasMoreLogs => logPage < logTotalPages;

  AutomationState copyWith({
    List<AutomationRule>? rules,
    List<AutomationLog>? logs,
    bool? loadingRules,
    bool? loadingLogs,
    bool? mutating,
    Object? rulesError = _unset,
    Object? logsError = _unset,
    int? logTotal,
    int? logPage,
    int? logTotalPages,
    Object? mutationError = _unset,
  }) => AutomationState(
    rules: rules ?? this.rules,
    logs: logs ?? this.logs,
    loadingRules: loadingRules ?? this.loadingRules,
    loadingLogs: loadingLogs ?? this.loadingLogs,
    mutating: mutating ?? this.mutating,
    rulesError: identical(rulesError, _unset)
        ? this.rulesError
        : rulesError as String?,
    logsError: identical(logsError, _unset)
        ? this.logsError
        : logsError as String?,
    logTotal: logTotal ?? this.logTotal,
    logPage: logPage ?? this.logPage,
    logTotalPages: logTotalPages ?? this.logTotalPages,
    mutationError: identical(mutationError, _unset)
        ? this.mutationError
        : mutationError as String?,
  );
}

const Object _unset = Object();

final automationProvider =
    NotifierProvider<AutomationController, AutomationState>(
      AutomationController.new,
    );

class AutomationController extends Notifier<AutomationState> {
  StreamSubscription<WsEvent>? _eventSub;
  int _epoch = 0;
  String _sessionKey = '';

  @override
  AutomationState build() {
    ref.listen<SessionState>(sessionProvider, (_, next) {
      final key = next.isAuthenticated ? '${next.serverUrl}|${next.token}' : '';
      if (key == _sessionKey) return;
      _sessionKey = key;
      _epoch++;
      _eventSub?.cancel();
      _eventSub = null;
      if (key.isEmpty) {
        state = const AutomationState();
        return;
      }
      state = const AutomationState(loadingRules: true, loadingLogs: true);
      _bindEvents();
      unawaited(refresh());
    });
    ref.listen<int>(realtimeProvider.select((s) => s.resyncToken), (
      previous,
      next,
    ) {
      if (previous != null &&
          next > previous &&
          ref.read(sessionProvider).isAuthenticated) {
        unawaited(refresh(silent: true));
      }
    });
    ref.onDispose(() => _eventSub?.cancel());
    Future.microtask(() {
      final s = ref.read(sessionProvider);
      final key = s.isAuthenticated ? '${s.serverUrl}|${s.token}' : '';
      if (key.isEmpty || key == _sessionKey) return;
      _sessionKey = key;
      state = const AutomationState(loadingRules: true, loadingLogs: true);
      _bindEvents();
      unawaited(refresh());
    });
    return const AutomationState();
  }

  void _bindEvents() {
    _eventSub = ref
        .read(realtimeProvider.notifier)
        .events
        .listen((event) => _onEvent(event));
  }

  void _onEvent(WsEvent event) {
    if (event.type == 'automation.log') {
      try {
        final log = AutomationLog.fromJson(event.data);
        if (state.logs.any((item) => item.logId == log.logId)) return;
        state = state.copyWith(
          logs: [log, ...state.logs],
          logTotal: state.logTotal + 1,
        );
      } catch (_) {
        unawaited(loadLogs());
      }
    }
    // automation_applied updates the device's applied version and is consumed
    // by the device detail refresh, not by the rule list projection.
  }

  Future<void> refresh({bool silent = false}) async {
    await Future.wait([loadRules(silent: silent), loadLogs(silent: silent)]);
  }

  Future<void> loadRules({bool silent = false}) async {
    final epoch = _epoch;
    if (!silent) state = state.copyWith(loadingRules: true, rulesError: null);
    try {
      final page = await ref.read(apiProvider).getRules(page: 1, size: 100);
      if (epoch != _epoch) return;
      state = state.copyWith(
        rules: page.items,
        loadingRules: false,
        rulesError: null,
      );
    } catch (error) {
      if (epoch != _epoch) return;
      if (isSessionExpired(error)) {
        ref.read(sessionProvider.notifier).expireSession(friendlyError(error));
      }
      state = state.copyWith(
        loadingRules: false,
        rulesError: friendlyError(error),
      );
    }
  }

  Future<void> loadLogs({bool silent = false, bool append = false}) async {
    final epoch = _epoch;
    if (state.loadingLogs) return;
    final pageNumber = append ? state.logPage + 1 : 1;
    state = state.copyWith(loadingLogs: true, logsError: null);
    try {
      final page = await ref
          .read(apiProvider)
          .getAutomationLogs(page: pageNumber, size: 50);
      if (epoch != _epoch) return;
      final merged = append
          ? [
              ...state.logs,
              ...page.items.where(
                (item) => !state.logs.any((old) => old.logId == item.logId),
              ),
            ]
          : page.items;
      state = state.copyWith(
        logs: merged,
        loadingLogs: false,
        logsError: null,
        logTotal: page.total,
        logPage: page.page,
        logTotalPages: page.totalPages,
      );
    } catch (error) {
      if (epoch != _epoch) return;
      if (isSessionExpired(error)) {
        ref.read(sessionProvider.notifier).expireSession(friendlyError(error));
      }
      state = state.copyWith(
        loadingLogs: false,
        logsError: friendlyError(error),
      );
    }
  }

  Future<void> createRule(Map<String, dynamic> body) async {
    await _mutate(() => ref.read(apiProvider).createRule(body));
  }

  Future<void> updateRule(String ruleId, Map<String, dynamic> body) async {
    await _mutate(() => ref.read(apiProvider).updateRule(ruleId, body));
  }

  Future<void> toggleRule(AutomationRule rule, bool enabled) async {
    await _mutate(
      () => ref
          .read(apiProvider)
          .setRuleEnabled(rule.ruleId, enabled: enabled, version: rule.version),
    );
  }

  Future<void> deleteRule(AutomationRule rule) async {
    await _mutate(() async {
      await ref.read(apiProvider).deleteRule(rule.ruleId, rule.version);
      return null;
    });
  }

  Future<void> _mutate(Future<Object?> Function() action) async {
    state = state.copyWith(mutating: true, mutationError: null);
    try {
      final result = await action();
      final epoch = _epoch;
      if (epoch != _epoch) return;
      if (result is AutomationRule) {
        final exists = state.rules.any((r) => r.ruleId == result.ruleId);
        final next = exists
            ? state.rules
                  .map((r) => r.ruleId == result.ruleId ? result : r)
                  .toList()
            : [result, ...state.rules];
        state = state.copyWith(rules: next, mutating: false);
      } else {
        state = state.copyWith(mutating: false);
      }
      await loadRules(silent: true);
      // Deleting a rule does not delete historical logs.
      await loadLogs(silent: true);
    } catch (error) {
      if (isSessionExpired(error)) {
        ref.read(sessionProvider.notifier).expireSession(friendlyError(error));
      }
      state = state.copyWith(
        mutating: false,
        mutationError: friendlyError(error),
      );
      rethrow;
    }
  }
}
