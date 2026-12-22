/// Error types shared by the network, state and presentation layers.
///
/// The backend error envelope carries a machine-readable [code]. UI code must
/// branch on that code (or [statusCode]) instead of parsing error text.
class ApiException implements Exception {
  const ApiException({
    required this.code,
    required this.message,
    this.statusCode,
    this.details,
  });

  final String code;
  final String message;
  final int? statusCode;
  final Object? details;

  bool get isUnauthorized =>
      statusCode == 401 ||
      code == 'AUTH_TOKEN_EXPIRED' ||
      code == 'AUTH_TOKEN_INVALID' ||
      code == 'AUTH_TOKEN_MISSING';

  bool get isConflict => statusCode == 409;
  bool get isForbidden => statusCode == 403 || code == 'AUTH_FORBIDDEN';

  String get friendlyMessage {
    switch (code) {
      case 'AUTH_INVALID_CREDENTIALS':
        return '用户名或密码不正确';
      case 'AUTH_ACCOUNT_DISABLED':
        return '该账户已被停用，请联系管理员';
      case 'AUTH_TOKEN_EXPIRED':
        return '登录已过期，请重新登录';
      case 'AUTH_TOKEN_INVALID':
      case 'AUTH_TOKEN_MISSING':
        return '登录状态无效，请重新登录';
      case 'AUTH_FORBIDDEN':
        return '当前账户无权执行此操作';
      case 'COMMAND_DEVICE_OFFLINE':
        return '设备当前离线，无法提交命令';
      case 'COMMAND_CAPABILITY_DISABLED':
        return '该设备能力未启用';
      case 'COMMAND_PARAMS_INVALID':
        return message.isEmpty ? '命令参数不合法' : message;
      case 'RULE_VERSION_CONFLICT':
        return '规则已被其他操作更新，已刷新，请确认后重试';
      case 'CONFIG_VERSION_CONFLICT':
        return '配置版本已变化，已刷新';
      case 'VALIDATION_ERROR':
        return message.isEmpty ? '请求参数不合法' : message;
      case 'NETWORK_UNAVAILABLE':
        return '无法连接服务器，请检查地址与网络';
      case 'NETWORK_TIMEOUT':
        return '请求超时，请稍后重试';
    }
    if (message.isNotEmpty) return message;
    return '请求失败（$code）';
  }

  @override
  String toString() => 'ApiException($statusCode, $code): $message';
}

/// A transport failure where no valid backend envelope was received.
class NetworkException implements Exception {
  const NetworkException(this.message, {this.cause});

  final String message;
  final Object? cause;

  @override
  String toString() => message;
}

/// Human readable message for any failure surfaced by a controller.
String friendlyError(Object error) {
  if (error is ApiException) return error.friendlyMessage;
  if (error is NetworkException) return error.message;
  if (error is FormatException) return '服务器返回了无法识别的数据';
  return '发生未知错误，请稍后重试';
}

/// True for failures that mean the local session can no longer be trusted.
bool isSessionExpired(Object error) =>
    error is ApiException && error.isUnauthorized;
