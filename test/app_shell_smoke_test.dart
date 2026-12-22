import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_home_hub_mobile/core/websocket/ws_event.dart';
import 'package:smart_home_hub_mobile/data/models.dart';
import 'package:smart_home_hub_mobile/data/smart_api.dart';
import 'package:smart_home_hub_mobile/main.dart';
import 'package:smart_home_hub_mobile/state/realtime_controller.dart';
import 'package:smart_home_hub_mobile/state/session_controller.dart';

class _SignedInSession extends SessionController {
  @override
  SessionState build() => SessionState(
    phase: SessionPhase.signedIn,
    serverUrl: 'http://fake.local',
    token: 'test-token',
    expiresAt: DateTime.now().toUtc().add(const Duration(hours: 1)),
    user: const AppUser(
      id: 'u1',
      username: 'alice',
      displayName: 'Alice',
      role: 'USER',
      enabled: true,
    ),
  );
}

class _ConnectedRealtime extends RealtimeController {
  final _events = StreamController<WsEvent>.broadcast();

  @override
  Stream<WsEvent> get events => _events.stream;

  @override
  RealtimeState build() {
    ref.onDispose(_events.close);
    return const RealtimeState(
      phase: RealtimePhase.connected,
      attempt: 0,
      resyncToken: 0,
    );
  }
}

/// In-memory API used only to exercise the signed-in shell. An empty device
/// list keeps every screen on its empty state without any network access.
class _EmptyApi extends SmartApi {
  _EmptyApi() : super(serverUrl: 'http://fake.local', token: 'test-token');

  @override
  Future<List<DeviceSummary>> getDevices() async => const [];

  @override
  Future<PageResult<AutomationRule>> getRules({
    String? deviceId,
    String? engine,
    bool? enabled,
    int page = 1,
    int size = 100,
  }) async => const PageResult<AutomationRule>(
    items: [],
    page: 1,
    size: 100,
    total: 0,
    totalPages: 0,
  );

  @override
  Future<PageResult<AutomationLog>> getAutomationLogs({
    String? deviceId,
    String? ruleId,
    String? engine,
    bool? success,
    int page = 1,
    int size = 50,
  }) async => const PageResult<AutomationLog>(
    items: [],
    page: 1,
    size: 50,
    total: 0,
    totalPages: 0,
  );
}

void main() {
  testWidgets('signed-in app shell renders every primary destination', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionProvider.overrideWith(_SignedInSession.new),
          apiProvider.overrideWithValue(_EmptyApi()),
          realtimeProvider.overrideWith(_ConnectedRealtime.new),
        ],
        child: const SmartHomeHubApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('SmartHomeHub · 总览'), findsOneWidget);
    expect(find.byType(NavigationBar), findsOneWidget);

    const destinations = {
      '环境': 'SmartHomeHub · 环境',
      '控制': 'SmartHomeHub · 控制',
      '自动化': 'SmartHomeHub · 自动化',
      '设置': 'SmartHomeHub · 设置',
    };
    for (final entry in destinations.entries) {
      await tester.tap(find.text(entry.key).last);
      await tester.pumpAndSettle();
      expect(find.text(entry.value), findsOneWidget, reason: entry.key);
      expect(tester.takeException(), isNull, reason: entry.key);
    }

    // Dispose the ProviderScope so polling timers and stream subscriptions
    // are cancelled before the test ends.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });
}
