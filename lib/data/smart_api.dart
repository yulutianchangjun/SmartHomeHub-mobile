import 'package:dio/dio.dart';

import '../core/network/api_client.dart';
import 'models.dart';

/// Typed facade for every backend endpoint used by the mobile application.
///
/// DTO parsing stays in one place and pages/controllers only speak in model
/// types. No MQTT topic or socket payload is constructed here.
class SmartApi {
  SmartApi({required this.serverUrl, this.token, Dio? dio})
    : _client = ApiClient(serverUrl: serverUrl, token: token, dio: dio);

  final String serverUrl;
  final String? token;
  final ApiClient _client;

  // ---------------------------------------------------------------- auth
  Future<LoginResult> login(String username, String password) async {
    final data = await _client.post(
      '/auth/login',
      body: {'username': username, 'password': password},
    );
    return LoginResult.fromJson(asMap(data));
  }

  Future<AppUser> me() async =>
      AppUser.fromJson(asMap(await _client.get('/auth/me')));

  // -------------------------------------------------------------- devices
  Future<List<DeviceSummary>> getDevices() async {
    final data = await _client.get('/devices');
    return asList(data).map((e) => DeviceSummary.fromJson(asMap(e))).toList();
  }

  /// Claims a device using the SN printed on its label. The server is the
  /// authority; binding is idempotent and returns the bound device id.
  Future<DeviceBinding> bindDevice(String sn) async {
    final data = await _client.post('/devices/bind', body: {'sn': sn});
    return DeviceBinding.fromJson(asMap(data));
  }

  /// Removes the current user's binding. Administrators keep read access to
  /// every device; regular users lose access immediately.
  Future<void> unbindDevice(String deviceId) async {
    await _client.delete('/devices/${Uri.encodeComponent(deviceId)}/binding');
  }

  Future<DeviceView> getDevice(String deviceId) async => DeviceView.fromJson(
    asMap(await _client.get('/devices/${Uri.encodeComponent(deviceId)}')),
  );

  Future<List<TelemetryLatest>> getLatestTelemetry(String deviceId) async {
    final data = await _client.get('/devices/$deviceId/telemetry/latest');
    return asList(data).map((e) => TelemetryLatest.fromJson(asMap(e))).toList();
  }

  Future<TelemetryHistory> getHistory({
    required String deviceId,
    required String metric,
    required String interval,
    required DateTime from,
    required DateTime to,
  }) async {
    final data = await _client.get(
      '/devices/$deviceId/telemetry/history',
      query: {
        'metric': metric,
        'interval': interval,
        'from': dateToJson(from),
        'to': dateToJson(to),
      },
    );
    return TelemetryHistory.fromJson(asMap(data));
  }

  Future<PageResult<DeviceEvent>> getEvents(
    String deviceId, {
    int page = 1,
    int size = 20,
    String? eventType,
    String? severity,
    DateTime? from,
    DateTime? to,
  }) async {
    final data = await _client.get(
      '/devices/$deviceId/events',
      query: {
        'page': page,
        'size': size,
        'eventType': eventType,
        'severity': severity,
        'from': from == null ? null : dateToJson(from),
        'to': to == null ? null : dateToJson(to),
      },
    );
    return PageResult<DeviceEvent>.fromJson(asMap(data), DeviceEvent.fromJson);
  }

  // ------------------------------------------------------------- commands
  Future<CommandDto> createCommand(
    String deviceId, {
    required String component,
    required String action,
    required Map<String, dynamic> params,
    int? timeoutMs,
  }) async {
    final data = await _client.post(
      '/devices/$deviceId/commands',
      body: {
        'component': component,
        'action': action,
        'params': params,
        'source': 'MOBILE',
        'timeoutMs': ?timeoutMs,
      },
    );
    return CommandDto.fromJson(asMap(data));
  }

  Future<CommandDto> getCommand(String commandId) async =>
      CommandDto.fromJson(asMap(await _client.get('/commands/$commandId')));

  Future<PageResult<CommandDto>> getCommands({
    String? deviceId,
    String? status,
    int page = 1,
    int size = 20,
  }) async {
    final data = await _client.get(
      '/commands',
      query: {
        'deviceId': deviceId,
        'status': status,
        'page': page,
        'size': size,
      },
    );
    return PageResult<CommandDto>.fromJson(asMap(data), CommandDto.fromJson);
  }

  // ----------------------------------------------------------- automation
  Future<PageResult<AutomationRule>> getRules({
    String? deviceId,
    String? engine,
    bool? enabled,
    int page = 1,
    int size = 100,
  }) async {
    final data = await _client.get(
      '/automation/rules',
      query: {
        'deviceId': deviceId,
        'engine': engine,
        'enabled': enabled,
        'page': page,
        'size': size,
      },
    );
    return PageResult<AutomationRule>.fromJson(
      asMap(data),
      AutomationRule.fromJson,
    );
  }

  Future<AutomationRule> createRule(Map<String, dynamic> body) async =>
      AutomationRule.fromJson(
        asMap(await _client.post('/automation/rules', body: body)),
      );

  Future<AutomationRule> updateRule(
    String ruleId,
    Map<String, dynamic> body,
  ) async => AutomationRule.fromJson(
    asMap(await _client.put('/automation/rules/$ruleId', body: body)),
  );

  Future<AutomationRule> setRuleEnabled(
    String ruleId, {
    required bool enabled,
    required int version,
  }) async => AutomationRule.fromJson(
    asMap(
      await _client.patch(
        '/automation/rules/$ruleId/enabled',
        body: {'enabled': enabled, 'version': version},
      ),
    ),
  );

  Future<void> deleteRule(String ruleId, int version) async {
    await _client.delete(
      '/automation/rules/$ruleId',
      query: {'version': version},
    );
  }

  Future<PageResult<AutomationLog>> getAutomationLogs({
    String? deviceId,
    String? ruleId,
    String? engine,
    bool? success,
    int page = 1,
    int size = 50,
  }) async {
    final data = await _client.get(
      '/automation/logs',
      query: {
        'deviceId': deviceId,
        'ruleId': ruleId,
        'engine': engine,
        'success': success,
        'page': page,
        'size': size,
      },
    );
    return PageResult<AutomationLog>.fromJson(
      asMap(data),
      AutomationLog.fromJson,
    );
  }

  // --------------------------------------------------------- operation log
  Future<PageResult<OperationLog>> getOperationLogs({
    String? action,
    String? resourceType,
    String? result,
    String? userId,
    int page = 1,
    int size = 50,
  }) async {
    final data = await _client.get(
      '/operation-logs',
      query: {
        'action': action,
        'resourceType': resourceType,
        'result': result,
        'userId': userId,
        'page': page,
        'size': size,
      },
    );
    return PageResult<OperationLog>.fromJson(
      asMap(data),
      OperationLog.fromJson,
    );
  }
}
