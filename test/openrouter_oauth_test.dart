import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lemontrackai/features/settings/data/openrouter_oauth.dart';

void main() {
  test('PKCE challenge matches RFC 7636 test vector', () {
    // RFC 7636 Appendix B: verifier -> S256 challenge.
    const verifier = 'dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk';
    final bytes = base64Url.decode(base64Url.normalize(verifier));
    final pair = generatePkcePair(randomBytes: (_) => bytes);
    expect(pair.verifier, verifier);
    expect(pair.challenge, 'E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM');
  });

  test('auth URL is headless with challenge, method, and label', () {
    final url = buildOpenRouterAuthUrl('abc123');
    final uri = Uri.parse(url);
    expect(uri.scheme, 'https');
    expect(uri.host, 'openrouter.ai');
    expect(uri.path, '/auth');
    expect(uri.queryParameters['code_challenge'], 'abc123');
    expect(uri.queryParameters['code_challenge_method'], 'S256');
    expect(uri.queryParameters['key_label'], 'LemonTrack');
    expect(uri.queryParameters.containsKey('callback_url'), isFalse);
  });

  test('exchange returns key on 200', () async {
    final client = MockClient((request) async {
      expect(request.url.toString(), 'https://openrouter.ai/api/v1/auth/keys');
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      expect(body['code'], 'the-code');
      expect(body['code_verifier'], 'the-verifier');
      expect(body['code_challenge_method'], 'S256');
      return http.Response(
        jsonEncode({'key': 'sk-or-v1-test', 'user_id': 'user_1'}),
        200,
        headers: {'content-type': 'application/json'},
      );
    });
    final key = await exchangeOpenRouterCode(
      code: 'the-code',
      verifier: 'the-verifier',
      client: client,
    );
    expect(key, 'sk-or-v1-test');
  });

  test('exchange failure surfaces server message', () async {
    final client = MockClient(
      (_) async => http.Response('{"error":"Invalid code"}', 403),
    );
    await expectLater(
      exchangeOpenRouterCode(
        code: 'bad',
        verifier: 'v',
        client: client,
      ),
      throwsA(
        predicate(
          (e) => e.toString().contains('403') && e.toString().contains('Invalid code'),
        ),
      ),
    );
  });
}
