import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_home_hub_mobile/core/network/server_url.dart';
import 'package:smart_home_hub_mobile/core/storage/session_store.dart';
import 'package:smart_home_hub_mobile/data/models.dart';
import 'package:smart_home_hub_mobile/main.dart';
import 'package:smart_home_hub_mobile/pages/login_page.dart';
import 'package:smart_home_hub_mobile/state/session_controller.dart';

Widget _appWith(SessionStore store) => ProviderScope(
  overrides: [sessionStoreProvider.overrideWithValue(store)],
  child: const SmartHomeHubApp(),
);

TextField _field(WidgetTester tester, String key) =>
    tester.widget<TextField>(find.byKey(Key(key)));

void main() {
  testWidgets('boots to the login page when no saved session exists', (
    tester,
  ) async {
    await tester.pumpWidget(_appWith(InMemorySessionStore()));
    await tester.pumpAndSettle();

    expect(find.byType(LoginPage), findsOneWidget);
    expect(find.text('SmartHomeHub · 智能家居'), findsOneWidget);
    expect(find.byKey(const Key('login-username-field')), findsOneWidget);
    expect(find.byKey(const Key('login-password-field')), findsOneWidget);
    expect(
      _field(tester, 'login-server-field').controller?.text,
      kDefaultServerUrl,
    );
    expect(find.byKey(const Key('login-submit-button')), findsOneWidget);
  });

  testWidgets('login form validates an unsupported server scheme locally', (
    tester,
  ) async {
    await tester.pumpWidget(_appWith(InMemorySessionStore()));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('login-username-field')),
      'alice',
    );
    await tester.enterText(
      find.byKey(const Key('login-password-field')),
      'secret',
    );
    await tester.enterText(
      find.byKey(const Key('login-server-field')),
      'ftp://invalid.example',
    );
    await tester.ensureVisible(find.byKey(const Key('login-submit-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('login-submit-button')));
    await tester.pump();

    expect(find.text('请输入有效的服务器地址（http:// 或 https://）'), findsOneWidget);
    expect(find.byType(LoginPage), findsOneWidget);
  });

  testWidgets('login form asks for credentials when they are empty', (
    tester,
  ) async {
    await tester.pumpWidget(_appWith(InMemorySessionStore()));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byKey(const Key('login-submit-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('login-submit-button')));
    await tester.pump();

    expect(find.text('请输入用户名和密码'), findsOneWidget);
  });

  testWidgets('an expired cached session shows the re-login notice', (
    tester,
  ) async {
    final store = InMemorySessionStore()
      ..serverUrl = 'http://10.0.0.8:8080'
      ..session = StoredSession(
        serverUrl: 'http://10.0.0.8:8080',
        accessToken: 'expired-token',
        expiresAt: DateTime.now().toUtc().subtract(const Duration(minutes: 1)),
        user: const AppUser(
          id: 'u-1',
          username: 'alice',
          displayName: 'Alice',
          role: 'USER',
          enabled: true,
        ),
      );
    await tester.pumpWidget(_appWith(store));
    await tester.pumpAndSettle();

    expect(find.byType(LoginPage), findsOneWidget);
    expect(find.text('登录已过期，请重新登录'), findsOneWidget);
    expect(
      _field(tester, 'login-server-field').controller?.text,
      'http://10.0.0.8:8080',
    );
    expect(store.session, isNull);
  });
}
