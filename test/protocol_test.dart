import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:smart_home_hub_mobile/core/network/server_url.dart';
import 'package:smart_home_hub_mobile/core/websocket/ws_event.dart';
import 'package:smart_home_hub_mobile/state/realtime_controller.dart';

Map<String, dynamic> _eventJson({
  String type = 'telemetry.reading',
  Map<String, dynamic> data = const {},
  String schemaVersion = '1.0',
}) => {
  'eventId': 'evt-1',
  'type': type,
  'schemaVersion': schemaVersion,
  'epoch': 'epoch-1',
  'sequence': 7,
  'occurredAt': '2026-12-22T10:00:00.000Z',
  'deviceId': 'dev-1',
  'data': data,
};

void main() {
  group('server address helpers', () {
    test('accepts a bare origin, trailing slash or pasted API base', () {
      expect(
        normalizeServerUrl(' http://192.168.1.8:8080/api/v1/ '),
        'http://192.168.1.8:8080',
      );
      expect(normalizeServerUrl('10.0.2.2:8080'), 'http://10.0.2.2:8080');
      expect(
        normalizeServerUrl('http://10.0.2.2:8080/'),
        'http://10.0.2.2:8080',
      );
      expect(normalizeServerUrl(''), '');
    });

    test('validates only http or https URLs with a host', () {
      expect(isValidServerUrl('http://127.0.0.1:8080'), isTrue);
      expect(isValidServerUrl('https://hub.example.com'), isTrue);
      expect(isValidServerUrl('ftp://hub.example.com'), isFalse);
      expect(isValidServerUrl('http://'), isFalse);
      expect(isValidServerUrl(''), isFalse);
    });

    test('builds REST and STOMP endpoints from the same server address', () {
      expect(
        apiBaseFor('http://192.168.1.8:8080/api/v1'),
        'http://192.168.1.8:8080/api/v1',
      );
      expect(
        wsUrlFor('http://192.168.1.8:8080'),
        'ws://192.168.1.8:8080/ws/v1',
      );
      expect(
        wsUrlFor('https://hub.example.com/prefix/api/v1'),
        'wss://hub.example.com/prefix/ws/v1',
      );
    });
  });

  group('reconnect backoff', () {
    test('grows 1,2,4,8,16,30s with ±20% jitter and caps at 30s', () {
      const bases = [1, 2, 4, 8, 16, 30];
      final random = Random(7);
      for (var attempt = 1; attempt <= bases.length; attempt++) {
        final ms = nextBackoff(attempt, random).inMilliseconds;
        final base = bases[attempt - 1] * 1000;
        expect(ms, inInclusiveRange(base * 0.8, base * 1.2));
      }
      final lateAttempt = nextBackoff(99, random).inMilliseconds;
      expect(lateAttempt, inInclusiveRange(24000, 36000));
      expect(
        nextBackoff(0, random).inMilliseconds,
        inInclusiveRange(800, 1200),
      );
    });
  });

  group('WebSocket event parsing', () {
    test('parses the envelope and schema compatibility', () {
      final event = WsEvent.fromJson(_eventJson());
      expect(event.eventId, 'evt-1');
      expect(event.type, 'telemetry.reading');
      expect(event.sequence, 7);
      expect(event.deviceId, 'dev-1');
      expect(event.supportedSchemaVersion, isTrue);
      expect(
        WsEvent.fromJson(_eventJson(schemaVersion: '2.0'))
            .supportedSchemaVersion,
        isFalse,
      );
      expect(WsEvent.supportedTypes.contains(event.type), isTrue);
    });

    test('telemetry.reading maps every point without local conversion', () {
      final event = WsEvent.fromJson(
        _eventJson(
          data: {
            'messageId': 'msg-1',
            'recordedAt': '2026-12-22T09:59:58.000Z',
            'receivedAt': '2026-12-22T10:00:00.000Z',
            'points': [
              {'metric': 'temperature', 'value': 24.5, 'unit': '°C'},
              {'metric': 'presence', 'value': true, 'unit': ''},
            ],
          },
        ),
      );
      final push = TelemetryReadingPush.fromEvent(event);
      expect(push.deviceId, 'dev-1');
      expect(push.messageId, 'msg-1');
      expect(push.points, hasLength(2));
      expect(push.points.first.metric, 'temperature');
      expect(push.points.first.value, 24.5);
      expect(push.points.last.value, isTrue);
      expect(push.recordedAt.toUtc(), DateTime.utc(2026, 12, 22, 9, 59, 58));
    });

    test('device.state push rebuilds nested state and clamps ranges', () {
      final event = WsEvent.fromJson(
        _eventJson(
          type: 'device.state',
          data: {
            'deviceId': 'dev-1',
            'reportedAt': '2026-12-22T09:59:58.000Z',
            'state': {
              'fan': {'power': true},
              'ambient_light': {
                'power': true,
                'brightness': 170,
                'color': {'r': -2, 'g': 128, 'b': 300},
              },
              'buzzer': {'power': false},
              'display': {'power': true},
              'mode': 'manual',
            },
          },
        ),
      );
      final push = DeviceStatePush.fromEvent(event);
      expect(push.state.fanPower, isTrue);
      expect(push.state.lightBrightness, 100);
      expect(push.state.lightR, 0);
      expect(push.state.lightG, 128);
      expect(push.state.lightB, 255);
      expect(push.state.automatic, isFalse);
    });

    test('availability push keeps unknown or missing fields explicit', () {
      final event = WsEvent.fromJson(
        _eventJson(
          type: 'device.availability',
          data: {
            'deviceId': 'dev-1',
            'availability': 'OFFLINE',
            'online': false,
            'lastSeenAt': '2026-12-22T09:00:00.000Z',
            'offlineThresholdMs': 90000,
          },
        ),
      );
      final push = AvailabilityPush.fromEvent(event);
      expect(push.online, isFalse);
      expect(push.availability, 'OFFLINE');
      expect(push.offlineThresholdMs, 90000);
      expect(push.availabilityChangedAt, isNull);
    });
  });
}
