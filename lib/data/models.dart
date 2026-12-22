// Data transfer models mirroring the public REST / WebSocket contract.
// The API is treated as the source of truth: missing optional values are
// represented explicitly instead of inventing device state.

Map<String, dynamic> asMap(Object? value) {
  if (value is Map<String, dynamic>) return value;
  if (value is Map) {
    return value.map((key, val) => MapEntry(key.toString(), val));
  }
  return <String, dynamic>{};
}

List<dynamic> asList(Object? value) =>
    value is List ? value : const <dynamic>[];

String asString(Object? value, [String fallback = '']) =>
    value == null ? fallback : value.toString();

String? asStringOrNull(Object? value) {
  if (value == null) return null;
  final text = value.toString();
  return text.isEmpty ? null : text;
}

int? asInt(Object? value) {
  if (value is int) return value;
  if (value is num) return value.round();
  if (value is String) return int.tryParse(value);
  return null;
}

double? asDouble(Object? value) {
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value);
  return null;
}

bool asBool(Object? value, [bool fallback = false]) =>
    value is bool ? value : fallback;

DateTime? asDate(Object? value) {
  if (value is String) return DateTime.tryParse(value);
  if (value is num) {
    return DateTime.fromMillisecondsSinceEpoch(value.toInt(), isUtc: true);
  }
  return null;
}

DateTime asRequiredDate(Object? value) =>
    asDate(value) ?? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);

String dateToJson(DateTime value) => value.toUtc().toIso8601String();

class AppUser {
  const AppUser({
    required this.id,
    required this.username,
    required this.displayName,
    required this.role,
    required this.enabled,
    this.lastLoginAt,
    this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String username;
  final String displayName;
  final String role;
  final bool enabled;
  final DateTime? lastLoginAt;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  bool get isAdmin => role == 'ADMIN';

  factory AppUser.fromJson(Map<String, dynamic> json) => AppUser(
    id: asString(json['id']),
    username: asString(json['username']),
    displayName: asString(json['displayName']),
    role: asString(json['role'], 'USER'),
    enabled: asBool(json['enabled'], true),
    lastLoginAt: asDate(json['lastLoginAt']),
    createdAt: asDate(json['createdAt']),
    updatedAt: asDate(json['updatedAt']),
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'username': username,
    'displayName': displayName,
    'role': role,
    'enabled': enabled,
    'lastLoginAt': lastLoginAt == null ? null : dateToJson(lastLoginAt!),
    'createdAt': createdAt == null ? null : dateToJson(createdAt!),
    'updatedAt': updatedAt == null ? null : dateToJson(updatedAt!),
  };
}

class LoginResult {
  const LoginResult({
    required this.accessToken,
    required this.tokenType,
    required this.expiresAt,
    required this.user,
  });

  final String accessToken;
  final String tokenType;
  final DateTime expiresAt;
  final AppUser user;

  factory LoginResult.fromJson(Map<String, dynamic> json) => LoginResult(
    accessToken: asString(json['accessToken']),
    tokenType: asString(json['tokenType'], 'Bearer'),
    expiresAt: asRequiredDate(json['expiresAt']),
    user: AppUser.fromJson(asMap(json['user'])),
  );
}

class DeviceSummary {
  const DeviceSummary({
    required this.deviceId,
    this.sn = '',
    required this.name,
    required this.model,
    this.firmwareVersion,
    required this.availability,
    required this.online,
    this.lastSeenAt,
    this.availabilityChangedAt,
    required this.configVersion,
    this.appliedVersion,
    required this.automationVersion,
    this.automationAppliedVersion,
    this.stateReportedAt,
    this.updatedAt,
  });

  final String deviceId;
  final String sn;
  final String name;
  final String model;
  final String? firmwareVersion;
  final String availability; // UNKNOWN | ONLINE | OFFLINE
  final bool online;
  final DateTime? lastSeenAt;
  final DateTime? availabilityChangedAt;
  final int configVersion;
  final int? appliedVersion;
  final int automationVersion;
  final int? automationAppliedVersion;
  final DateTime? stateReportedAt;
  final DateTime? updatedAt;

  factory DeviceSummary.fromJson(Map<String, dynamic> json) => DeviceSummary(
    deviceId: asString(json['deviceId']),
    sn: asString(json['sn'], ''),
    name: asString(json['name'], '未命名设备'),
    model: asString(json['model']),
    firmwareVersion: asStringOrNull(json['firmwareVersion']),
    availability: asString(json['availability'], 'UNKNOWN'),
    online: asBool(json['online']),
    lastSeenAt: asDate(json['lastSeenAt']),
    availabilityChangedAt: asDate(json['availabilityChangedAt']),
    configVersion: asInt(json['configVersion']) ?? 0,
    appliedVersion: asInt(json['appliedVersion']),
    automationVersion: asInt(json['automationVersion']) ?? 0,
    automationAppliedVersion: asInt(json['automationAppliedVersion']),
    stateReportedAt: asDate(json['stateReportedAt']),
    updatedAt: asDate(json['updatedAt']),
  );

  DeviceSummary copyWith({
    String? sn,
    String? availability,
    bool? online,
    DateTime? lastSeenAt,
    DateTime? availabilityChangedAt,
    int? configVersion,
    int? appliedVersion,
    int? automationVersion,
    int? automationAppliedVersion,
    DateTime? stateReportedAt,
    DateTime? updatedAt,
    String? firmwareVersion,
  }) => DeviceSummary(
    deviceId: deviceId,
    sn: sn ?? this.sn,
    name: name,
    model: model,
    firmwareVersion: firmwareVersion ?? this.firmwareVersion,
    availability: availability ?? this.availability,
    online: online ?? this.online,
    lastSeenAt: lastSeenAt ?? this.lastSeenAt,
    availabilityChangedAt: availabilityChangedAt ?? this.availabilityChangedAt,
    configVersion: configVersion ?? this.configVersion,
    appliedVersion: appliedVersion ?? this.appliedVersion,
    automationVersion: automationVersion ?? this.automationVersion,
    automationAppliedVersion:
        automationAppliedVersion ?? this.automationAppliedVersion,
    stateReportedAt: stateReportedAt ?? this.stateReportedAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );
}

/// A user-to-device binding created by claiming the device's printed SN.
class DeviceBinding {
  const DeviceBinding({required this.deviceId, required this.sn, this.boundAt});

  final String deviceId;
  final String sn;
  final DateTime? boundAt;

  factory DeviceBinding.fromJson(Map<String, dynamic> json) => DeviceBinding(
    deviceId: asString(json['deviceId']),
    sn: asString(json['sn']),
    boundAt: asDate(json['boundAt']),
  );
}

class CapabilityInfo {
  const CapabilityInfo({
    required this.component,
    required this.action,
    required this.enabled,
    required this.description,
    required this.paramsSchema,
  });

  final String component;
  final String action;
  final bool enabled;
  final String description;
  final Map<String, dynamic> paramsSchema;

  String get key => '$component.$action';

  factory CapabilityInfo.fromJson(Map<String, dynamic> json) => CapabilityInfo(
    component: asString(json['component']),
    action: asString(json['action']),
    enabled: asBool(json['enabled']),
    description: asString(json['description']),
    paramsSchema: asMap(json['paramsSchema']),
  );
}

class ConfigDto {
  const ConfigDto({
    required this.deviceId,
    required this.configVersion,
    this.appliedVersion,
    required this.telemetryIntervalMs,
    required this.heartbeatIntervalMs,
    this.updatedAt,
  });

  final String deviceId;
  final int configVersion;
  final int? appliedVersion;
  final int telemetryIntervalMs;
  final int heartbeatIntervalMs;
  final DateTime? updatedAt;

  factory ConfigDto.fromJson(Map<String, dynamic> json) => ConfigDto(
    deviceId: asString(json['deviceId']),
    configVersion: asInt(json['configVersion']) ?? 0,
    appliedVersion: asInt(json['appliedVersion']),
    telemetryIntervalMs: asInt(json['telemetryIntervalMs']) ?? 0,
    heartbeatIntervalMs: asInt(json['heartbeatIntervalMs']) ?? 0,
    updatedAt: asDate(json['updatedAt']),
  );
}

class DeviceState {
  const DeviceState({
    required this.fanPower,
    required this.lightPower,
    required this.lightBrightness,
    required this.lightR,
    required this.lightG,
    required this.lightB,
    required this.buzzerPower,
    required this.displayPower,
    required this.mode,
  });

  final bool fanPower;
  final bool lightPower;
  final int lightBrightness;
  final int lightR;
  final int lightG;
  final int lightB;
  final bool buzzerPower;
  final bool displayPower;
  final String mode; // automatic | manual

  bool get automatic => mode == 'automatic';

  factory DeviceState.fromJson(Map<String, dynamic> json) {
    final fan = asMap(json['fan']);
    final light = asMap(json['ambient_light']);
    final color = asMap(light['color']);
    final buzzer = asMap(json['buzzer']);
    final display = asMap(json['display']);
    return DeviceState(
      fanPower: asBool(fan['power']),
      lightPower: asBool(light['power']),
      lightBrightness: (asInt(light['brightness']) ?? 0).clamp(0, 100),
      lightR: (asInt(color['r']) ?? 0).clamp(0, 255),
      lightG: (asInt(color['g']) ?? 0).clamp(0, 255),
      lightB: (asInt(color['b']) ?? 0).clamp(0, 255),
      buzzerPower: asBool(buzzer['power']),
      displayPower: asBool(display['power']),
      mode: asString(json['mode'], 'automatic') == 'manual'
          ? 'manual'
          : 'automatic',
    );
  }
}

class DeviceView {
  const DeviceView({
    required this.summary,
    this.state,
    this.stateReceivedAt,
    this.stateLastMessageId,
    required this.config,
    required this.capabilities,
  });

  final DeviceSummary summary;
  final DeviceState? state;
  final DateTime? stateReceivedAt;
  final String? stateLastMessageId;
  final ConfigDto config;
  final List<CapabilityInfo> capabilities;

  factory DeviceView.fromJson(Map<String, dynamic> json) => DeviceView(
    summary: DeviceSummary.fromJson(json),
    state: json['state'] == null
        ? null
        : DeviceState.fromJson(asMap(json['state'])),
    stateReceivedAt: asDate(json['stateReceivedAt']),
    stateLastMessageId: asStringOrNull(json['stateLastMessageId']),
    config: ConfigDto.fromJson(asMap(json['config'])),
    capabilities: asList(json['capabilities'])
        .map((item) => CapabilityInfo.fromJson(asMap(item)))
        .toList(growable: false),
  );

  DeviceView copyWith({
    DeviceSummary? summary,
    DeviceState? state,
    DateTime? stateReceivedAt,
    String? stateLastMessageId,
    ConfigDto? config,
    List<CapabilityInfo>? capabilities,
  }) => DeviceView(
    summary: summary ?? this.summary,
    state: state ?? this.state,
    stateReceivedAt: stateReceivedAt ?? this.stateReceivedAt,
    stateLastMessageId: stateLastMessageId ?? this.stateLastMessageId,
    config: config ?? this.config,
    capabilities: capabilities ?? this.capabilities,
  );

  bool capabilityEnabled(String component, String action) => capabilities.any(
    (cap) => cap.component == component && cap.action == action && cap.enabled,
  );
}

class TelemetryLatest {
  const TelemetryLatest({
    required this.deviceId,
    required this.metric,
    required this.value,
    required this.unit,
    required this.recordedAt,
    required this.receivedAt,
  });

  final String deviceId;
  final String metric;
  final Object? value;
  final String unit;
  final DateTime recordedAt;
  final DateTime receivedAt;

  double? get numericValue => value is num ? (value as num).toDouble() : null;
  bool? get booleanValue => value is bool ? value as bool : null;

  factory TelemetryLatest.fromJson(Map<String, dynamic> json) =>
      TelemetryLatest(
        deviceId: asString(json['deviceId']),
        metric: asString(json['metric']),
        value: json['value'],
        unit: asString(json['unit']),
        recordedAt: asRequiredDate(json['recordedAt']),
        receivedAt: asRequiredDate(json['receivedAt']),
      );
}

class TelemetryHistoryPoint {
  const TelemetryHistoryPoint({
    required this.time,
    this.value,
    this.avg,
    this.min,
    this.max,
    this.count,
    this.trueCount,
    this.totalCount,
    this.trueRatio,
  });

  final DateTime time;
  final Object? value; // raw point: number or boolean
  final double? avg;
  final double? min;
  final double? max;
  final int? count;
  final int? trueCount;
  final int? totalCount;
  final double? trueRatio;

  bool get isAggregate => avg != null || trueRatio != null;

  /// Normalised value used only for plotting. Presence is 0..100 (%).
  double? get chartValue {
    if (trueRatio != null) return trueRatio! * 100;
    if (avg != null) return avg;
    final raw = value;
    if (raw is bool) return raw ? 1 : 0;
    if (raw is num) return raw.toDouble();
    return null;
  }

  factory TelemetryHistoryPoint.fromJson(Map<String, dynamic> json) =>
      TelemetryHistoryPoint(
        time: asRequiredDate(json['bucketStart'] ?? json['recordedAt']),
        value: json['value'],
        avg: asDouble(json['avg']),
        min: asDouble(json['min']),
        max: asDouble(json['max']),
        count: asInt(json['count']),
        trueCount: asInt(json['trueCount']),
        totalCount: asInt(json['totalCount']),
        trueRatio: asDouble(json['trueRatio']),
      );
}

class TelemetryHistory {
  const TelemetryHistory({
    required this.deviceId,
    required this.metric,
    required this.unit,
    required this.interval,
    required this.from,
    required this.to,
    required this.points,
  });

  final String deviceId;
  final String metric;
  final String unit;
  final String interval;
  final DateTime from;
  final DateTime to;
  final List<TelemetryHistoryPoint> points;

  factory TelemetryHistory.fromJson(Map<String, dynamic> json) =>
      TelemetryHistory(
        deviceId: asString(json['deviceId']),
        metric: asString(json['metric']),
        unit: asString(json['unit']),
        interval: asString(json['interval']),
        from: asRequiredDate(json['from']),
        to: asRequiredDate(json['to']),
        points: asList(json['points'])
            .map((item) => TelemetryHistoryPoint.fromJson(asMap(item)))
            .toList(growable: false),
      );
}

class DeviceEvent {
  const DeviceEvent({
    required this.eventId,
    required this.deviceId,
    required this.messageId,
    required this.eventType,
    required this.severity,
    required this.occurredAt,
    required this.receivedAt,
    this.data,
  });

  final String eventId;
  final String deviceId;
  final String messageId;
  final String eventType;
  final String severity;
  final DateTime occurredAt;
  final DateTime receivedAt;
  final Object? data;

  factory DeviceEvent.fromJson(Map<String, dynamic> json) => DeviceEvent(
    eventId: asString(json['eventId']),
    deviceId: asString(json['deviceId']),
    messageId: asString(json['messageId']),
    eventType: asString(json['eventType']),
    severity: asString(json['severity'], 'INFO'),
    occurredAt: asRequiredDate(json['occurredAt']),
    receivedAt: asRequiredDate(json['receivedAt']),
    data: json['data'],
  );
}

class Requester {
  const Requester({required this.id, required this.username});
  final String id;
  final String username;

  factory Requester.fromJson(Map<String, dynamic> json) =>
      Requester(id: asString(json['id']), username: asString(json['username']));
}

class CommandResult {
  const CommandResult({
    required this.success,
    this.state,
    this.errorCode,
    this.errorMessage,
    this.reportedAt,
    this.receivedAt,
    this.late = false,
  });

  final bool success;
  final Object? state;
  final String? errorCode;
  final String? errorMessage;
  final DateTime? reportedAt;
  final DateTime? receivedAt;
  final bool late;

  factory CommandResult.fromJson(Map<String, dynamic> json) => CommandResult(
    success: asBool(json['success']),
    state: json['state'],
    errorCode: asStringOrNull(json['errorCode']),
    errorMessage: asStringOrNull(json['errorMessage']),
    reportedAt: asDate(json['reportedAt']),
    receivedAt: asDate(json['receivedAt']),
    late: asBool(json['late']),
  );
}

class CommandDto {
  const CommandDto({
    required this.commandId,
    required this.deviceId,
    required this.component,
    required this.action,
    required this.params,
    required this.status,
    required this.source,
    this.requestedBy,
    this.automationRuleId,
    required this.timeoutMs,
    required this.expiresAt,
    required this.createdAt,
    this.publishedAt,
    this.ackedAt,
    this.executingAt,
    this.finishedAt,
    this.errorCode,
    this.errorMessage,
    this.result,
  });

  final String commandId;
  final String deviceId;
  final String component;
  final String action;
  final Map<String, dynamic> params;
  final String status;
  final String source;
  final Requester? requestedBy;
  final String? automationRuleId;
  final int timeoutMs;
  final DateTime expiresAt;
  final DateTime createdAt;
  final DateTime? publishedAt;
  final DateTime? ackedAt;
  final DateTime? executingAt;
  final DateTime? finishedAt;
  final String? errorCode;
  final String? errorMessage;
  final CommandResult? result;

  bool get isTerminal =>
      status == 'SUCCEEDED' || status == 'FAILED' || status == 'TIMEOUT';

  String get key => '$component.$action';

  factory CommandDto.fromJson(Map<String, dynamic> json) => CommandDto(
    commandId: asString(json['commandId']),
    deviceId: asString(json['deviceId']),
    component: asString(json['component']),
    action: asString(json['action']),
    params: asMap(json['params']),
    status: asString(json['status'], 'CREATED'),
    source: asString(json['source'], 'API'),
    requestedBy: json['requestedBy'] == null
        ? null
        : Requester.fromJson(asMap(json['requestedBy'])),
    automationRuleId: asStringOrNull(json['automationRuleId']),
    timeoutMs: asInt(json['timeoutMs']) ?? 0,
    expiresAt: asRequiredDate(json['expiresAt']),
    createdAt: asRequiredDate(json['createdAt']),
    publishedAt: asDate(json['publishedAt']),
    ackedAt: asDate(json['ackedAt']),
    executingAt: asDate(json['executingAt']),
    finishedAt: asDate(json['finishedAt']),
    errorCode: asStringOrNull(json['errorCode']),
    errorMessage: asStringOrNull(json['errorMessage']),
    result: json['result'] == null
        ? null
        : CommandResult.fromJson(asMap(json['result'])),
  );
}

class AutomationAction {
  const AutomationAction({
    required this.component,
    required this.action,
    required this.params,
  });

  final String component;
  final String action;
  final Map<String, dynamic> params;

  String get key => '$component.$action';

  factory AutomationAction.fromJson(Map<String, dynamic> json) =>
      AutomationAction(
        component: asString(json['component']),
        action: asString(json['action']),
        params: asMap(json['params']),
      );

  Map<String, dynamic> toJson() => {
    'component': component,
    'action': action,
    'params': params,
  };
}

class RuleCondition {
  const RuleCondition({
    required this.operator,
    required this.value,
    this.hysteresis,
  });

  final String operator; // eq ne gt gte lt lte
  final Object? value;
  final num? hysteresis;

  factory RuleCondition.fromJson(Map<String, dynamic> json) => RuleCondition(
    operator: asString(json['operator'], 'eq'),
    value: json['value'],
    hysteresis: json['hysteresis'] is num ? (json['hysteresis'] as num) : null,
  );

  Map<String, dynamic> toJson() => {
    'operator': operator,
    'value': value,
    if (hysteresis != null) 'hysteresis': hysteresis,
  };
}

class AutomationRule {
  const AutomationRule({
    required this.ruleId,
    required this.deviceId,
    required this.name,
    this.description,
    required this.engine,
    required this.enabled,
    required this.version,
    required this.priority,
    required this.trigger,
    required this.condition,
    required this.onTrue,
    required this.onFalse,
    this.cooldownMs,
    this.createdAt,
    this.updatedAt,
    this.automationVersion,
  });

  final String ruleId;
  final String deviceId;
  final String name;
  final String? description;
  final String engine; // DEVICE | BACKEND
  final bool enabled;
  final int version;
  final int priority;
  final Map<String, dynamic> trigger;
  final RuleCondition condition;
  final List<AutomationAction> onTrue;
  final List<AutomationAction> onFalse;
  final int? cooldownMs;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final int? automationVersion;

  String get metric => asString(trigger['metric']);
  String get conditionOperator => condition.operator;

  factory AutomationRule.fromJson(Map<String, dynamic> json) => AutomationRule(
    ruleId: asString(json['ruleId']),
    deviceId: asString(json['deviceId']),
    name: asString(json['name']),
    description: asStringOrNull(json['description']),
    engine: asString(json['engine'], 'BACKEND'),
    enabled: asBool(json['enabled']),
    version: asInt(json['version']) ?? 1,
    priority: asInt(json['priority']) ?? 0,
    trigger: asMap(json['trigger']),
    condition: RuleCondition.fromJson(asMap(json['condition'])),
    onTrue: asList(json['onTrue'])
        .map((item) => AutomationAction.fromJson(asMap(item)))
        .toList(growable: false),
    onFalse: asList(json['onFalse'])
        .map((item) => AutomationAction.fromJson(asMap(item)))
        .toList(growable: false),
    cooldownMs: asInt(json['cooldownMs']),
    createdAt: asDate(json['createdAt']),
    updatedAt: asDate(json['updatedAt']),
    automationVersion: asInt(json['automationVersion']),
  );
}

class AutomationLog {
  const AutomationLog({
    required this.logId,
    required this.ruleId,
    required this.ruleName,
    required this.ruleVersion,
    required this.engine,
    required this.deviceId,
    required this.edge,
    required this.success,
    this.errorCode,
    required this.triggeredAt,
    this.detail,
    this.createdAt,
  });

  final String logId;
  final String ruleId;
  final String ruleName;
  final int ruleVersion;
  final String engine;
  final String deviceId;
  final String edge;
  final bool success;
  final String? errorCode;
  final DateTime triggeredAt;
  final Map<String, dynamic>? detail;
  final DateTime? createdAt;

  factory AutomationLog.fromJson(Map<String, dynamic> json) => AutomationLog(
    logId: asString(json['logId']),
    ruleId: asString(json['ruleId']),
    ruleName: asString(json['ruleName']),
    ruleVersion: asInt(json['ruleVersion']) ?? 0,
    engine: asString(json['engine'], 'BACKEND'),
    deviceId: asString(json['deviceId']),
    edge: asString(json['edge'], 'activated'),
    success: asBool(json['success']),
    errorCode: asStringOrNull(json['errorCode']),
    triggeredAt: asRequiredDate(json['triggeredAt']),
    detail: json['detail'] == null ? null : asMap(json['detail']),
    createdAt: asDate(json['createdAt']),
  );
}

class OperationLog {
  const OperationLog({
    required this.id,
    this.userId,
    required this.username,
    required this.action,
    required this.resourceType,
    this.resourceId,
    this.method,
    this.path,
    this.ipAddress,
    required this.result,
    this.errorCode,
    this.requestId,
    this.detail,
    required this.createdAt,
  });

  final String id;
  final String? userId;
  final String username;
  final String action;
  final String resourceType;
  final String? resourceId;
  final String? method;
  final String? path;
  final String? ipAddress;
  final String result; // SUCCESS | FAILURE
  final String? errorCode;
  final String? requestId;
  final Map<String, dynamic>? detail;
  final DateTime createdAt;

  factory OperationLog.fromJson(Map<String, dynamic> json) => OperationLog(
    id: asString(json['id']),
    userId: asStringOrNull(json['userId']),
    username: asString(json['username']),
    action: asString(json['action']),
    resourceType: asString(json['resourceType']),
    resourceId: asStringOrNull(json['resourceId']),
    method: asStringOrNull(json['method']),
    path: asStringOrNull(json['path']),
    ipAddress: asStringOrNull(json['ipAddress']),
    result: asString(json['result'], 'SUCCESS'),
    errorCode: asStringOrNull(json['errorCode']),
    requestId: asStringOrNull(json['requestId']),
    detail: json['detail'] == null ? null : asMap(json['detail']),
    createdAt: asRequiredDate(json['createdAt']),
  );
}

class PageResult<T> {
  const PageResult({
    required this.items,
    required this.page,
    required this.size,
    required this.total,
    required this.totalPages,
  });

  final List<T> items;
  final int page;
  final int size;
  final int total;
  final int totalPages;

  factory PageResult.fromJson(
    Map<String, dynamic> json,
    T Function(Map<String, dynamic>) parser,
  ) => PageResult<T>(
    items: asList(json['items']).map((item) => parser(asMap(item))).toList(),
    page: asInt(json['page']) ?? 1,
    size: asInt(json['size']) ?? 0,
    total: asInt(json['total']) ?? 0,
    totalPages: asInt(json['totalPages']) ?? 0,
  );
}
