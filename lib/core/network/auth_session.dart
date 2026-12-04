import 'dart:convert';

bool isStagingSession(String? token, bool? storedFlag) {
  if (storedFlag == true) return true;
  if (token == null || token == 'staging-token') return storedFlag ?? false;

  final parts = token.split('.');
  if (parts.length != 3) return false;
  try {
    final payload = jsonDecode(
      utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
    );
    if (payload is! Map<String, dynamic>) return false;
    final audience = payload['aud'];
    return payload['staging'] == true ||
        payload['tokenPurpose'] == 'staging' ||
        audience == 'mais-coop-staging' ||
        (audience is List && audience.contains('mais-coop-staging'));
  } on FormatException {
    return false;
  }
}
