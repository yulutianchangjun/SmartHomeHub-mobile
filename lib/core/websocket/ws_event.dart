import '../../data/models.dart';

/// Envelope for every server push on `/topic/events`.
class WsEvent {
  const WsEvent({
    required this.eventId,
    required this.type,
    required this.schemaVersion,
    required this.epoch,
    required this.sequence,
    required this.occurredAt,
    required this.deviceId,
    required this.data,
  });

  final String eventId;
  final String type;
  final String schemaVersion;
  final String epoch;
  final int sequence;
  final DateTime occurredAt;
  final String deviceId;
  final Map<String, dynamic> data;

  bool get supportedSchemaVersion => schemaVersion.startsWith('1.');

  static const supportedTypes = <String>{
    'device.state',
    'device.availability',
    'command.status',
    'telemetry.reading',
    'device.event',
    'automation.log',
    'config.status',
  };

  factory WsEvent.fromJson(Map<String, dynamic> json) => WsEvent(
    eventId: asString(json['eventId']),
    type: asString(json['type']),
    schemaVersion: asString(json['schemaVersion'], '1.0'),
    epoch: asString(json['epoch']),
    sequence: asInt(json['sequence']) ?? 0,
    occurredAt: asRequiredDate(json['occurredAt']),
    deviceId: asString(json['deviceId']),
    data: asMap(json['data']),
  );
}

class TelemetryReadingPoint {
  const TelemetryReadingPoint({
    required this.metric,
    required this.value,
    required this.unit,
  });

  final String metric;
  final Object? value;
  final String unit;
}

class TelemetryReadingPush {
  const TelemetryReadingPush({
    required this.deviceId,
    required this.messageId,
    required this.recordedAt,
    required this.receivedAt,
    required this.points,
  });

  final String deviceId;
  final String messageId;
  final DateTime recordedAt;
  final DateTime receivedAt;
  final List<TelemetryReadingPoint> points;

  factory TelemetryReadingPush.fromEvent(WsEvent event) => TelemetryReadingPush(
    deviceId: asString(event.data['deviceId'], event.deviceId),
    messageId: asString(event.data['messageId']),
    recordedAt: asRequiredDate(event.data['recordedAt']),
    receivedAt: asRequiredDate(event.data['receivedAt'] ?? event.occurredAt),
    points: asList(event.data['points'])
        .map((item) {
          final map = asMap(item);
          return TelemetryReadingPoint(
            metric: asString(map['metric']),
            value: map['value'],
            unit: asString(map['unit']),
          );
        })
        .toList(growable: false),
  );
}

class DeviceStatePush {
  const DeviceStatePush({
    required this.deviceId,
    required this.state,
    required this.reportedAt,
    required this.receivedAt,
  });

  final String deviceId;
  final DeviceState state;
  final DateTime reportedAt;
  final DateTime receivedAt;

  factory DeviceStatePush.fromEvent(WsEvent event) => DeviceStatePush(
    deviceId: asString(event.data['deviceId'], event.deviceId),
    state: DeviceState.fromJson(asMap(event.data['state'])),
    reportedAt: asRequiredDate(event.data['reportedAt']),
    receivedAt: asRequiredDate(event.data['receivedAt'] ?? event.occurredAt),
  );
}

class AvailabilityPush {
  const AvailabilityPush({
    required this.deviceId,
    required this.availability,
    required this.online,
    this.lastSeenAt,
    this.availabilityChangedAt,
    this.offlineThresholdMs,
  });

  final String deviceId;
  final String availability;
  final bool online;
  final DateTime? lastSeenAt;
  final DateTime? availabilityChangedAt;
  final int? offlineThresholdMs;

  factory AvailabilityPush.fromEvent(WsEvent event) => AvailabilityPush(
    deviceId: asString(event.data['deviceId'], event.deviceId),
    availability: asString(event.data['availability'], 'UNKNOWN'),
    online: asBool(event.data['online']),
    lastSeenAt: asDate(event.data['lastSeenAt']),
    availabilityChangedAt: asDate(event.data['availabilityChangedAt']),
    offlineThresholdMs: asInt(event.data['offlineThresholdMs']),
  );
}

class ConfigStatusPush {
  const ConfigStatusPush({
    required this.deviceId,
    required this.configVersion,
    this.appliedVersion,
    required this.telemetryIntervalMs,
    required this.heartbeatIntervalMs,
    this.updatedAt,
    required this.cause,
    this.errorCode,
    this.messageId,
    this.reportedAt,
    this.receivedAt,
  });

  final String deviceId;
  final int configVersion;
  final int? appliedVersion;
  final int telemetryIntervalMs;
  final int heartbeatIntervalMs;
  final DateTime? updatedAt;
  final String cause;
  final String? errorCode;
  final String? messageId;
  final DateTime? reportedAt;
  final DateTime? receivedAt;

  factory ConfigStatusPush.fromEvent(WsEvent event) => ConfigStatusPush(
    deviceId: asString(event.data['deviceId'], event.deviceId),
    configVersion: asInt(event.data['configVersion']) ?? 0,
    appliedVersion: asInt(event.data['appliedVersion']),
    telemetryIntervalMs: asInt(event.data['telemetryIntervalMs']) ?? 0,
    heartbeatIntervalMs: asInt(event.data['heartbeatIntervalMs']) ?? 0,
    updatedAt: asDate(event.data['updatedAt']),
    cause: asString(event.data['cause']),
    errorCode: asStringOrNull(event.data['errorCode']),
    messageId: asStringOrNull(event.data['messageId']),
    reportedAt: asDate(event.data['reportedAt']),
    receivedAt: asDate(event.data['receivedAt']),
  );
}
