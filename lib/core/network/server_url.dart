/// Parsing and normalisation of the configurable backend address.
///
/// No production IP is baked in. The Android emulator default is supplied at
/// build time via `--dart-define=API_BASE_URL=...` and can always be edited on
/// the login screen.
const String kDefaultServerUrl = String.fromEnvironment(
  'API_BASE_URL',
  defaultValue: 'http://10.0.2.2:8080',
);

String normalizeServerUrl(String raw) {
  var value = raw.trim();
  if (value.isEmpty) return value;
  if (!value.contains('://')) value = 'http://$value';
  while (value.endsWith('/')) {
    value = value.substring(0, value.length - 1);
  }
  // Accept a pasted API base as well as the bare origin.
  if (value.endsWith('/api/v1')) {
    value = value.substring(0, value.length - 7);
  }
  return value;
}

bool isValidServerUrl(String raw) {
  final value = normalizeServerUrl(raw);
  if (value.isEmpty) return false;
  final uri = Uri.tryParse(value);
  return uri != null &&
      (uri.scheme == 'http' || uri.scheme == 'https') &&
      uri.host.isNotEmpty;
}

String apiBaseFor(String serverUrl) =>
    '${normalizeServerUrl(serverUrl)}/api/v1';

String wsUrlFor(String serverUrl) {
  final uri = Uri.parse(normalizeServerUrl(serverUrl));
  final basePath = uri.path.isEmpty
      ? ''
      : uri.path.replaceFirst(RegExp(r'/+$'), '');
  return uri
      .replace(
        scheme: uri.scheme == 'https' ? 'wss' : 'ws',
        path: '$basePath/ws/v1',
        query: null,
        fragment: null,
      )
      .toString();
}
