/// Minimal STOMP 1.2 frame codec (no SockJS, no socket.io).
///
/// The server accepts only CONNECT + SUBSCRIBE on `/topic/events`; this codec
/// is deliberately tiny and side-effect-free so its escaping and fragmented
/// input behaviour are unit-testable without a socket.
class StompFrame {
  const StompFrame(this.command, this.headers, this.body);

  final String command;
  final Map<String, String> headers;
  final String body;

  String? header(String name) {
    final lower = name.toLowerCase();
    for (final entry in headers.entries) {
      if (entry.key.toLowerCase() == lower) return entry.value;
    }
    return null;
  }
}

class StompCodec {
  StompCodec._();

  static String encode(
    String command, {
    Map<String, String?> headers = const {},
    String body = '',
  }) {
    final buffer = StringBuffer(command)..write('\n');
    headers.forEach((key, value) {
      if (value == null) return;
      buffer
        ..write(escapeHeader(key))
        ..write(':')
        ..write(escapeHeader(value))
        ..write('\n');
    });
    buffer
      ..write('\n')
      ..write(body)
      ..write('\u0000');
    return buffer.toString();
  }

  static String escapeHeader(String value) => value
      .replaceAll(r'\', r'\\')
      .replaceAll('\r', r'\r')
      .replaceAll('\n', r'\n')
      .replaceAll(':', r'\c');

  static String unescapeHeader(String value) {
    final out = StringBuffer();
    for (var i = 0; i < value.length; i++) {
      final ch = value[i];
      if (ch != r'\' || i + 1 >= value.length) {
        out.write(ch);
        continue;
      }
      final next = value[++i];
      switch (next) {
        case 'n':
          out.write('\n');
        case 'r':
          out.write('\r');
        case 'c':
          out.write(':');
        case r'\':
          out.write(r'\');
        default:
          out
            ..write(r'\')
            ..write(next);
      }
    }
    return out.toString();
  }

  static StompFrame decode(String raw) {
    final normalised = raw.replaceAll('\r\n', '\n');
    final firstBreak = normalised.indexOf('\n');
    if (firstBreak <= 0) {
      throw const FormatException('STOMP frame has no command line');
    }
    final command = normalised.substring(0, firstBreak).trim();
    var cursor = firstBreak + 1;
    final headers = <String, String>{};
    while (true) {
      final next = normalised.indexOf('\n', cursor);
      if (next < 0) {
        throw const FormatException('STOMP frame has no header terminator');
      }
      final line = normalised.substring(cursor, next);
      cursor = next + 1;
      if (line.isEmpty) break;
      final separator = line.indexOf(':');
      if (separator <= 0) {
        throw const FormatException('STOMP header line has no colon');
      }
      final key = unescapeHeader(line.substring(0, separator));
      final value = unescapeHeader(line.substring(separator + 1));
      headers[key] = value;
      // Repeated header names are valid in STOMP 1.2; first value wins for
      // the fields we consume (there are none repeated here from Spring).
      headers.putIfAbsent(key, () => value);
    }
    return StompFrame(command, headers, normalised.substring(cursor));
  }
}

/// Incremental parser that tolerates arbitrary TCP/WS chunk boundaries and
/// server heart-beats interleaved between frames.
class StompFrameParser {
  String _buffer = '';

  List<StompFrame> addChunk(String chunk) {
    _buffer += chunk;
    final frames = <StompFrame>[];
    while (true) {
      // A bare LF/CRLF between frames is a heart-beat, not a frame.
      while (_buffer.startsWith('\n') || _buffer.startsWith('\r\n')) {
        _buffer = _buffer.startsWith('\r\n')
            ? _buffer.substring(2)
            : _buffer.substring(1);
      }
      final terminator = _buffer.indexOf('\u0000');
      if (terminator < 0) break;
      final raw = _buffer.substring(0, terminator);
      _buffer = _buffer.substring(terminator + 1);
      if (raw.trim().isEmpty) continue;
      frames.add(StompCodec.decode(raw));
    }
    return frames;
  }

  String get pending => _buffer;
}
