import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:mais_coop_app/core/network/auth_session.dart';

void main() {
  test('staging JWT selects staging API even when saved flag is false', () {
    final payload = base64Url
        .encode(utf8.encode(jsonEncode({'aud': 'mais-coop-staging'})))
        .replaceAll('=', '');
    final token = 'header.$payload.signature';

    expect(isStagingSession(token, false), isTrue);
  });

  test('normal JWT does not select staging API', () {
    final payload = base64Url
        .encode(utf8.encode(jsonEncode({'aud': 'mais-coop-app'})))
        .replaceAll('=', '');
    final token = 'header.$payload.signature';

    expect(isStagingSession(token, false), isFalse);
  });
}
