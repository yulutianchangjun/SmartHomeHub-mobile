import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/error/app_exception.dart';
import '../data/models.dart';
import 'session_controller.dart';

class OperationLogState {
  const OperationLogState({
    this.items = const [],
    this.loading = false,
    this.loadingMore = false,
    this.error,
    this.page = 0,
    this.totalPages = 0,
    this.total = 0,
    this.action,
    this.resourceType,
    this.result,
  });

  final List<OperationLog> items;
  final bool loading;
  final bool loadingMore;
  final String? error;
  final int page;
  final int totalPages;
  final int total;
  final String? action;
  final String? resourceType;
  final String? result;

  bool get hasMore => page < totalPages;
  bool get hasFilter =>
      (action ?? '').isNotEmpty ||
      (resourceType ?? '').isNotEmpty ||
      (result ?? '').isNotEmpty;

  OperationLogState copyWith({
    List<OperationLog>? items,
    bool? loading,
    bool? loadingMore,
    Object? error = _unset,
    int? page,
    int? totalPages,
    int? total,
    Object? action = _unset,
    Object? resourceType = _unset,
    Object? result = _unset,
  }) => OperationLogState(
    items: items ?? this.items,
    loading: loading ?? this.loading,
    loadingMore: loadingMore ?? this.loadingMore,
    error: identical(error, _unset) ? this.error : error as String?,
    page: page ?? this.page,
    totalPages: totalPages ?? this.totalPages,
    total: total ?? this.total,
    action: identical(action, _unset) ? this.action : action as String?,
    resourceType: identical(resourceType, _unset)
        ? this.resourceType
        : resourceType as String?,
    result: identical(result, _unset) ? this.result : result as String?,
  );
}

const Object _unset = Object();

final operationLogProvider =
    NotifierProvider<OperationLogController, OperationLogState>(
      OperationLogController.new,
    );

class OperationLogController extends Notifier<OperationLogState> {
  int _epoch = 0;
  int _request = 0;

  @override
  OperationLogState build() {
    ref.listen<SessionState>(sessionProvider, (previous, next) {
      if (previous?.isAuthenticated == next.isAuthenticated) return;
      _epoch++;
      _request++;
      state = const OperationLogState();
      if (next.isAuthenticated && next.isAdmin) unawaited(load());
    });
    Future.microtask(() {
      final s = ref.read(sessionProvider);
      if (s.isAuthenticated && s.isAdmin) unawaited(load());
    });
    return const OperationLogState();
  }

  Future<void> setFilters({
    String? action,
    String? resourceType,
    String? result,
  }) async {
    state = state.copyWith(
      action: action,
      resourceType: resourceType,
      result: result,
    );
    await load();
  }

  Future<void> clearFilters() => setFilters();

  Future<void> load() async {
    final epoch = _epoch;
    final request = ++_request;
    state = state.copyWith(loading: true, error: null, items: const []);
    try {
      final page = await ref
          .read(apiProvider)
          .getOperationLogs(
            action: state.action,
            resourceType: state.resourceType,
            result: state.result,
            page: 1,
            size: 50,
          );
      if (epoch != _epoch || request != _request) return;
      state = state.copyWith(
        items: page.items,
        loading: false,
        error: null,
        page: page.page,
        totalPages: page.totalPages,
        total: page.total,
      );
    } catch (error) {
      if (epoch != _epoch || request != _request) return;
      if (isSessionExpired(error)) {
        ref.read(sessionProvider.notifier).expireSession(friendlyError(error));
      }
      state = state.copyWith(loading: false, error: friendlyError(error));
    }
  }

  Future<void> loadMore() async {
    if (state.loading || state.loadingMore || !state.hasMore) return;
    final epoch = _epoch;
    final request = _request;
    state = state.copyWith(loadingMore: true, error: null);
    try {
      final page = await ref
          .read(apiProvider)
          .getOperationLogs(
            action: state.action,
            resourceType: state.resourceType,
            result: state.result,
            page: state.page + 1,
            size: 50,
          );
      if (epoch != _epoch || request != _request) return;
      state = state.copyWith(
        items: [
          ...state.items,
          ...page.items.where(
            (item) => !state.items.any((old) => old.id == item.id),
          ),
        ],
        loadingMore: false,
        page: page.page,
        totalPages: page.totalPages,
        total: page.total,
      );
    } catch (error) {
      if (epoch != _epoch || request != _request) return;
      state = state.copyWith(loadingMore: false, error: friendlyError(error));
    }
  }
}
