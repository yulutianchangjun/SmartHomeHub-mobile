import 'package:flutter_test/flutter_test.dart';
import 'package:smart_home_hub_mobile/core/websocket/stomp_codec.dart';

void main() {
  group('StompCodec', () {
    test('escapes header values and round-trips a frame', () {
      const token = 'Bearer a:b\nline\\tail\r!';
      final raw = StompCodec.encode(
        'CONNECT',
        headers: {
          'Authorization': token,
          'accept-version': '1.2',
          'null-header': null,
        },
        body: '{"hello":"世界"}',
      );
      expect(raw.endsWith('\u0000'), isTrue);
      expect(raw.contains('null-header'), isFalse);

      final frame = StompFrameParser().addChunk(raw).single;
      expect(frame.command, 'CONNECT');
      expect(frame.header('authorization'), token);
      expect(frame.header('ACCEPT-VERSION'), '1.2');
      expect(frame.body, '{"hello":"世界"}');
    });

    test(
      'header escaping covers colon, newline, carriage return and slash',
      () {
        final escaped = StompCodec.escapeHeader('a:b\nc\\d\r');
        expect(escaped, r'a\cb\nc\\d\r');
        expect(StompCodec.unescapeHeader(escaped), 'a:b\nc\\d\r');
      },
    );

    test('decodes CRLF frames', () {
      final frame = StompCodec.decode(
        'MESSAGE\r\n'
        'subscription:sub-0\r\n'
        'message-id:m-1\r\n'
        'destination:/topic/events\r\n'
        '\r\n'
        '{"type":"telemetry.reading"}',
      );
      expect(frame.command, 'MESSAGE');
      expect(frame.header('Message-Id'), 'm-1');
      expect(frame.header('destination'), '/topic/events');
      expect(frame.body, '{"type":"telemetry.reading"}');
    });

    test('rejects malformed frames', () {
      expect(
        () => StompCodec.decode('no command terminator'),
        throwsFormatException,
      );
      expect(
        () => StompCodec.decode('MESSAGE\nbroken-header\n\nbody'),
        throwsFormatException,
      );
      expect(
        () => StompCodec.decode('MESSAGE\nno-blank-line'),
        throwsFormatException,
      );
    });
  });

  group('StompFrameParser', () {
    test('handles arbitrary chunks, multiple frames and heart-beats', () {
      final connected = StompCodec.encode(
        'CONNECTED',
        headers: {'version': '1.2', 'heart-beat': '10000,10000'},
      );
      final message = StompCodec.encode(
        'MESSAGE',
        headers: {'destination': '/topic/events', 'message-id': 'm-1'},
        body: '{"eventId":"e-1","text":"你好"}',
      );
      final raw = '\n$connected\r\n$message\n\n';
      final parser = StompFrameParser();
      final frames = <StompFrame>[];
      for (var offset = 0; offset < raw.length; offset += 3) {
        final end = (offset + 3).clamp(0, raw.length);
        frames.addAll(parser.addChunk(raw.substring(offset, end)));
      }
      expect(frames.map((frame) => frame.command), ['CONNECTED', 'MESSAGE']);
      expect(frames.last.body, '{"eventId":"e-1","text":"你好"}');
      expect(parser.pending, isEmpty);
    });

    test('keeps an incomplete frame buffered until the null terminator', () {
      final raw = StompCodec.encode(
        'MESSAGE',
        headers: {'destination': '/topic/events'},
        body: '{"eventId":"e-2"}',
      );
      final parser = StompFrameParser();
      expect(parser.addChunk(raw.substring(0, raw.length - 1)), isEmpty);
      expect(parser.pending, isNotEmpty);
      final frames = parser.addChunk(raw.substring(raw.length - 1));
      expect(frames, hasLength(1));
      expect(frames.single.body, '{"eventId":"e-2"}');
    });
  });
}
