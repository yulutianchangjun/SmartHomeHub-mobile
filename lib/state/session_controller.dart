import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/error/app_exception.dart';
import '../core/network/server_url.dart';
import '../core/storage/session_store.dart';
import '../data/models.dart';
import '../data/smart_api.dart';

enum SessionPhase { booting, signedOut, signedIn }

const Object _unset = Object();

class SessionState {
  const SessionState({
    required this.phase,
    required this.serverUrl,
    this.token,
    this.expiresAt,
    this.user,
    this.busy = false,
    this.errorMessage,
    this.notice,
  });

  final SessionPhase phase;
  final String serverUrl;
  final String? token;
  final DateTime? expiresAt;
  final AppUser? user;
  final bool busy;
  final String? errorMessage;
  final String? notice;

  bool get isAuthenticated =>
      phase == SessionPhase.signedIn && token != null && user != null;

  bool get isAdmin => user?.isAdmin ?? false;

  SessionState copyWith({
    SessionPhase? phase,
    String? serverUrl,
    Object? token = _unset,
    Object? expiresAt = _unset,
    Object? user = _unset,
    bool? busy,
    Object? errorMessage = _unset,
    Object? notice = _unset,
  }) => SessionState(
    phase: phase ?? this.phase,
    serverUrl: serverUrl ?? this.serverUrl,
    token: identical(token, _unset) ? this.token : token as String?,
    expiresAt: identical(expiresAt, _unset)
        ? this.expiresAt
        : expiresAt as DateTime?,
    user: identical(user, _unset) ? this.user : user as AppUser?,
    busy: busy ?? this.busy,
    errorMessage: identical(errorMessage, _unset)
        ? this.errorMessage
        : errorMessage as String?,
    notice: identical(notice, _unset) ? this.notice : notice as String?,
  );
}

final sessionStoreProvider = Provider<SessionStore>(
  (ref) => SecureSessionStore(),
);

final sessionProvider = NotifierProvider<SessionController, SessionState>(
  SessionController.new,
);

/// Typed API for the current credentials. Watching a record of only the
/// credential fields keeps API clients stable across transient UI state.
final apiProvider = Provider<SmartApi>((ref) {
  final auth = ref.watch(
    sessionProvider.select(
      (s) => (s.serverUrl, s.isAuthenticated ? s.token : null),
    ),
  );
  return SmartApi(serverUrl: auth.$1, token: auth.$2);
});

class SessionController extends Notifier<SessionState> {
  SessionStore get _store => ref.read(sessionStoreProvider);

  @override
  SessionState build() {
    Future<void>.microtask(_restore);
    return const SessionState(
      phase: SessionPhase.booting,
      serverUrl: kDefaultServerUrl,
    );
  }

  Future<void> _restore() async {
    try {
      final saved = await _store.readSession();
      final savedUrl = await _store.readServerUrl();
      if (saved == null) {
        state = SessionState(
          phase: SessionPhase.signedOut,
          serverUrl: normalizeServerUrl(savedUrl ?? kDefaultServerUrl),
        );
        return;
      }
      if (!saved.expiresAt.isAfter(DateTime.now().toUtc())) {
        await _store.clearSession();
        state = SessionState(
          phase: SessionPhase.signedOut,
          serverUrl: normalizeServerUrl(saved.serverUrl),
          notice: '登录已过期，请重新登录',
        );
        return;
      }
      final url = normalizeServerUrl(saved.serverUrl);
      state = SessionState(
        phase: SessionPhase.signedIn,
        serverUrl: url,
        token: saved.accessToken,
        expiresAt: saved.expiresAt,
        user: saved.user,
      );
      // Confirm the restored token when the server is reachable. A transport
      // failure keeps the cached session so the app can show a useful offline
      // state rather than throwing the user out.
      try {
        final me = await SmartApi(
          serverUrl: url,
          token: saved.accessToken,
        ).me();
        if (!state.isAuthenticated) return;
        state = state.copyWith(user: me);
        await _store.writeSession(
          StoredSession(
            serverUrl: url,
            accessToken: saved.accessToken,
            expiresAt: saved.expiresAt,
            user: me,
          ),
        );
      } on ApiException catch (error) {
        if (error.isUnauthorized) {
          expireSession(error.friendlyMessage);
        }
      } catch (_) {
        // Keep signed-in cached state while temporarily offline.
      }
    } catch (_) {
      state = const SessionState(
        phase: SessionPhase.signedOut,
        serverUrl: kDefaultServerUrl,
        errorMessage: '读取本地登录状态失败，请重新登录',
      );
    }
  }

  Future<bool> login({
    required String serverUrl,
    required String username,
    required String password,
  }) async {
    final url = normalizeServerUrl(serverUrl);
    if (!isValidServerUrl(url)) {
      state = state.copyWith(errorMessage: '请输入有效的服务器地址（http:// 或 https://）');
      return false;
    }
    if (username.trim().isEmpty || password.isEmpty) {
      state = state.copyWith(errorMessage: '请输入用户名和密码');
      return false;
    }
    state = state.copyWith(
      busy: true,
      errorMessage: null,
      notice: null,
      serverUrl: url,
    );
    try {
      final result = await SmartApi(serverUrl: url)
          .login(username.trim(), password);
      final expires = result.expiresAt.toUtc();
      await _store.writeSession(
        StoredSession(
          serverUrl: url,
          accessToken: result.accessToken,
          expiresAt: expires,
          user: result.user,
        ),
      );
      state = SessionState(
        phase: SessionPhase.signedIn,
        serverUrl: url,
        token: result.accessToken,
        expiresAt: expires,
        user: result.user,
      );
      return true;
    } catch (error) {
      state = state.copyWith(busy: false, errorMessage: friendlyError(error));
      return false;
    }
  }

  Future<void> logout() async {
    await _store.clearSession();
    state = SessionState(
      phase: SessionPhase.signedOut,
      serverUrl: state.serverUrl,
    );
  }

  /// Called by the realtime layer when the server rejects the token. Also a
  /// fallback for REST calls that receive a 401.
  void expireSession([String message = '登录已过期，请重新登录']) {
    if (state.phase != SessionPhase.signedIn) return;
    state = SessionState(
      phase: SessionPhase.signedOut,
      serverUrl: state.serverUrl,
      notice: message,
    );
    unawaited(_store.clearSession());
  }

  Future<void> refreshProfile() async {
    if (!state.isAuthenticated) return;
    try {
      final user = await ref.read(apiProvider).me();
      state = state.copyWith(user: user, errorMessage: null);
      await _store.writeSession(
        StoredSession(
          serverUrl: state.serverUrl,
          accessToken: state.token!,
          expiresAt: state.expiresAt!,
          user: user,
        ),
      );
    } catch (error) {
      if (isSessionExpired(error)) {
        expireSession(friendlyError(error));
      } else {
        state = state.copyWith(errorMessage: friendlyError(error));
      }
    }
  }

  void clearMessages() {
    if (state.errorMessage == null && state.notice == null) return;
    state = state.copyWith(errorMessage: null, notice: null);
  }
}
