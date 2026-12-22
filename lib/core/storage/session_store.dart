import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../data/models.dart';

class StoredSession {
  const StoredSession({
    required this.serverUrl,
    required this.accessToken,
    required this.expiresAt,
    required this.user,
  });

  final String serverUrl;
  final String accessToken;
  final DateTime expiresAt;
  final AppUser user;
}

/// Session persistence boundary. JWT and user profile go to secure storage;
/// the non-sensitive server address may live in preferences.
abstract class SessionStore {
  Future<String?> readServerUrl();
  Future<void> writeServerUrl(String value);
  Future<StoredSession?> readSession();
  Future<void> writeSession(StoredSession value);
  Future<void> clearSession();
}

class SecureSessionStore implements SessionStore {
  SecureSessionStore({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  static const _serverUrlKey = 'smartenv.serverUrl';
  static const _tokenKey = 'smartenv.accessToken';
  static const _expiresAtKey = 'smartenv.expiresAt';
  static const _userKey = 'smartenv.user';

  final FlutterSecureStorage _storage;

  Future<SharedPreferences> get _prefs => SharedPreferences.getInstance();

  @override
  Future<String?> readServerUrl() async =>
      (await _prefs).getString(_serverUrlKey);

  @override
  Future<void> writeServerUrl(String value) async {
    (await _prefs).setString(_serverUrlKey, value);
  }

  @override
  Future<StoredSession?> readSession() async {
    final token = await _storage.read(key: _tokenKey);
    final expiresRaw = await _storage.read(key: _expiresAtKey);
    final userRaw = await _storage.read(key: _userKey);
    final serverUrl = await readServerUrl();
    if (token == null ||
        token.isEmpty ||
        userRaw == null ||
        serverUrl == null) {
      return null;
    }
    try {
      return StoredSession(
        serverUrl: serverUrl,
        accessToken: token,
        expiresAt: DateTime.parse(expiresRaw ?? ''),
        user: AppUser.fromJson(asMap(jsonDecode(userRaw))),
      );
    } catch (_) {
      await clearSession();
      return null;
    }
  }

  @override
  Future<void> writeSession(StoredSession value) async {
    await writeServerUrl(value.serverUrl);
    await _storage.write(key: _tokenKey, value: value.accessToken);
    await _storage.write(
      key: _expiresAtKey,
      value: value.expiresAt.toIso8601String(),
    );
    await _storage.write(key: _userKey, value: jsonEncode(value.user.toJson()));
  }

  @override
  Future<void> clearSession() async {
    await _storage.delete(key: _tokenKey);
    await _storage.delete(key: _expiresAtKey);
    await _storage.delete(key: _userKey);
  }
}

/// Used by widget/unit tests and by the in-memory test harness.
class InMemorySessionStore implements SessionStore {
  String? serverUrl;
  StoredSession? session;

  @override
  Future<void> clearSession() async => session = null;

  @override
  Future<String?> readServerUrl() async => serverUrl ?? session?.serverUrl;

  @override
  Future<StoredSession?> readSession() async => session;

  @override
  Future<void> writeServerUrl(String value) async => serverUrl = value;

  @override
  Future<void> writeSession(StoredSession value) async {
    session = value;
    serverUrl = value.serverUrl;
  }
}
