import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_home_hub_mobile/core/network/server_url.dart';
import 'package:smart_home_hub_mobile/core/storage/session_store.dart';
import 'package:smart_home_hub_mobile/data/models.dart';
import 'package:smart_home_hub_mobile/state/session_controller.dart';

const _user = AppUser(
  id: 'u-1',
  username: 'alice',
  displayName: 'Alice',
  role: 'USER',
  enabled: true,
);

Map<String, dynamic> _userJson({String displayName = 'Alice'}) => {
  'id': 'u-1',
  'username': 'alice',
  'displayName': displayName,
  'role': 'USER',
  'enabled': true,
};

Map<String, dynamic> _envelope(
  Object? data, {
  String code = 'OK',
  String message = 'success',
  bool success = true,
}) => {
  'success': success,
  'code': code,
  'message': message,
  'data': data,
  'timestamp': '2026-12-22T10:00:00.000Z',
  'requestId': 'test-request',
};

/// Minimal loopback auth backend used to exercise the real Dio/SmartApi path
/// without touching any external network or the shared thesis database.
class _AuthBackend {
  _AuthBackend._(this._server) {
    _subscription = _server.listen(_handle);
  }

  final HttpServer _server;
  late final StreamSubscription<HttpRequest> _subscription;
  int loginRequests = 0;
  int meRequests = 0;
  String? lastLoginBody;
  String? lastMeAuthorization;
  bool rejectMe = false;
  String displayName = 'Alice';

  String get baseUrl => 'http://${_server.address.address}:${_server.port}';

  static Future<_AuthBackend> start() async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    return _AuthBackend._(server);
  }

  Future<void> close() async {
    await _subscription.cancel();
    await _server.close(force: true);
  }

  Future<void> _write(
    HttpResponse response,
    int status,
    Map<String, dynamic> body,
  ) async {
    response.statusCode = status;
    response.headers.contentType = ContentType.json;
    response.write(jsonEncode(body));
    await response.close();
  }

  Future<void> _handle(HttpRequest request) async {
    try {
      final rawBody = await utf8.decoder.bind(request).join();
      if (request.uri.path == '/api/v1/auth/login' &&
          request.method == 'POST') {
        loginRequests++;
        lastLoginBody = rawBody;
        final body = jsonDecode(rawBody) as Map<String, dynamic>;
        if (body['username'] == 'alice' && body['password'] == 'secret') {
          await _write(
            request.response,
            200,
            _envelope({
              'accessToken': 'access-1',
              'tokenType': 'Bearer',
              'expiresAt': DateTime.now()
                  .toUtc()
                  .add(const Duration(hours: 1))
                  .toIso8601String(),
              'user': _userJson(displayName: displayName),
            }),
          );
        } else {
          await _write(
            request.response,
            401,
            _envelope(
              null,
              success: false,
              code: 'AUTH_INVALID_CREDENTIALS',
              message: 'bad credentials',
            ),
          );
        }
        return;
      }
      if (request.uri.path == '/api/v1/auth/me' && request.method == 'GET') {
        meRequests++;
        lastMeAuthorization = request.headers.value('authorization');
        if (!rejectMe && lastMeAuthorization == 'Bearer access-1') {
          await _write(
            request.response,
            200,
            _envelope(_userJson(displayName: displayName)),
          );
        } else {
          await _write(
            request.response,
            401,
            _envelope(
              null,
              success: false,
              code: 'AUTH_TOKEN_INVALID',
              message: 'invalid token',
            ),
          );
        }
        return;
      }
      await _write(
        request.response,
        404,
        _envelope(
          null,
          success: false,
          code: 'NOT_FOUND',
          message: 'not found',
        ),
      );
    } catch (_) {
      try {
        await _write(
          request.response,
          500,
          _envelope(null, success: false, code: 'TEST_ERROR', message: 'error'),
        );
      } catch (_) {
        // The client may have already closed the connection.
      }
    }
  }
}

Future<void> _until(bool Function() condition, {String? reason}) async {
  final stopwatch = Stopwatch()..start();
  while (!condition()) {
    if (stopwatch.elapsed > const Duration(seconds: 5)) {
      fail('Timed out waiting for condition: ${reason ?? 'unnamed'}');
    }
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

ProviderContainer _container(SessionStore store) {
  final container = ProviderContainer(
    overrides: [sessionStoreProvider.overrideWithValue(store)],
  );
  addTearDown(container.dispose);
  return container;
}

void main() {
  test(
    'empty storage restores to signed-out with the default server',
    () async {
      final container = _container(InMemorySessionStore());
      expect(container.read(sessionProvider).phase, SessionPhase.booting);
      await _until(
        () => container.read(sessionProvider).phase == SessionPhase.signedOut,
      );
      final state = container.read(sessionProvider);
      expect(state.serverUrl, kDefaultServerUrl);
      expect(state.isAuthenticated, isFalse);
    },
  );

  test('expired cached session is cleared and shows a notice', () async {
    final store = InMemorySessionStore()
      ..serverUrl = 'http://10.0.0.8:8080'
      ..session = StoredSession(
        serverUrl: 'http://10.0.0.8:8080',
        accessToken: 'expired-token',
        expiresAt: DateTime.now().toUtc().subtract(const Duration(minutes: 1)),
        user: _user,
      );
    final container = _container(store);
    await _until(
      () => container.read(sessionProvider).phase == SessionPhase.signedOut,
    );
    expect(store.session, isNull);
    expect(container.read(sessionProvider).notice, '登录已过期，请重新登录');
    expect(container.read(sessionProvider).serverUrl, 'http://10.0.0.8:8080');
  });

  test('valid cached session is confirmed through /auth/me', () async {
    final backend = await _AuthBackend.start();
    addTearDown(backend.close);
    backend.displayName = 'Alice Updated';
    final store = InMemorySessionStore()
      ..serverUrl = backend.baseUrl
      ..session = StoredSession(
        serverUrl: backend.baseUrl,
        accessToken: 'access-1',
        expiresAt: DateTime.now().toUtc().add(const Duration(hours: 1)),
        user: _user,
      );
    final container = _container(store);
    await _until(
      () =>
          container.read(sessionProvider).phase == SessionPhase.signedIn &&
          container.read(sessionProvider).user?.displayName == 'Alice Updated',
      reason: 'profile refresh from /auth/me',
    );
    expect(backend.meRequests, greaterThanOrEqualTo(1));
    expect(backend.lastMeAuthorization, 'Bearer access-1');
    expect(store.session?.user.displayName, 'Alice Updated');
  });

  test('401 from /auth/me expires the cached session', () async {
    final backend = await _AuthBackend.start();
    addTearDown(backend.close);
    backend.rejectMe = true;
    final store = InMemorySessionStore()
      ..serverUrl = backend.baseUrl
      ..session = StoredSession(
        serverUrl: backend.baseUrl,
        accessToken: 'revoked-token',
        expiresAt: DateTime.now().toUtc().add(const Duration(hours: 1)),
        user: _user,
      );
    final container = _container(store);
    await _until(
      () =>
          container.read(sessionProvider).phase == SessionPhase.signedOut &&
          container.read(sessionProvider).notice == '登录状态无效，请重新登录',
      reason: '401 should expire the session',
    );
    await _until(() => store.session == null);
    expect(backend.meRequests, 1);
  });

  test('login stores the session and logout clears only the session', () async {
    final backend = await _AuthBackend.start();
    addTearDown(backend.close);
    final store = InMemorySessionStore();
    final container = _container(store);
    await _until(
      () => container.read(sessionProvider).phase == SessionPhase.signedOut,
    );

    final ok = await container
        .read(sessionProvider.notifier)
        .login(
          serverUrl: '${backend.baseUrl}/api/v1/',
          username: ' alice ',
          password: 'secret',
        );
    expect(ok, isTrue);
    final signedIn = container.read(sessionProvider);
    expect(signedIn.phase, SessionPhase.signedIn);
    expect(signedIn.token, 'access-1');
    expect(signedIn.user?.username, 'alice');
    expect(signedIn.serverUrl, backend.baseUrl);
    expect(store.session?.accessToken, 'access-1');
    expect(backend.lastLoginBody, '{"username":"alice","password":"secret"}');

    await container.read(sessionProvider.notifier).logout();
    expect(container.read(sessionProvider).phase, SessionPhase.signedOut);
    expect(store.session, isNull);
    expect(container.read(sessionProvider).serverUrl, backend.baseUrl);
  });

  test(
    'bad credentials keep the user signed out and show a friendly error',
    () async {
      final backend = await _AuthBackend.start();
      addTearDown(backend.close);
      final container = _container(InMemorySessionStore());
      await _until(
        () => container.read(sessionProvider).phase == SessionPhase.signedOut,
      );
      final ok = await container
          .read(sessionProvider.notifier)
          .login(
            serverUrl: backend.baseUrl,
            username: 'alice',
            password: 'wrong',
          );
      expect(ok, isFalse);
      final state = container.read(sessionProvider);
      expect(state.phase, SessionPhase.signedOut);
      expect(state.busy, isFalse);
      expect(state.errorMessage, '用户名或密码不正确');
    },
  );

  test('invalid server URL is rejected before any network call', () async {
    final container = _container(InMemorySessionStore());
    await _until(
      () => container.read(sessionProvider).phase == SessionPhase.signedOut,
    );
    final ok = await container
        .read(sessionProvider.notifier)
        .login(
          serverUrl: 'ftp://invalid.example',
          username: 'alice',
          password: 'secret',
        );
    expect(ok, isFalse);
    expect(
      container.read(sessionProvider).errorMessage,
      '请输入有效的服务器地址（http:// 或 https://）',
    );
  });
}
