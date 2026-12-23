import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

/// Generates a PKCE verifier/challenge pair (S256).
///
/// [randomBytes] is injectable for the RFC 7636 test vector.
({String verifier, String challenge}) generatePkcePair({
  List<int> Function(int n)? randomBytes,
}) {
  final rng = randomBytes ??
      (n) => List<int>.generate(n, (_) => Random.secure().nextInt(256));
  String b64(List<int> bytes) =>
      base64UrlEncode(bytes).replaceAll('=', '');
  final verifier = b64(rng(32));
  final digest = sha256.convert(utf8.encode(verifier)).bytes;
  return (verifier: verifier, challenge: b64(digest));
}

/// Headless auth URL: OpenRouter shows the code on-page for the user to
/// copy back (documented variant for mobile/headless apps).
String buildOpenRouterAuthUrl(String challenge) {
  return 'https://openrouter.ai/auth'
      '?code_challenge=${Uri.encodeQueryComponent(challenge)}'
      '&code_challenge_method=S256'
      '&key_label=${Uri.encodeQueryComponent('LemonTrack')}';
}

/// Exchanges an authorization [code] + PKCE [verifier] for an API key.
Future<String> exchangeOpenRouterCode({
  required String code,
  required String verifier,
  http.Client? client,
}) async {
  final ownsClient = client == null;
  final c = client ?? http.Client();
  try {
    final response = await c.post(
      Uri.parse('https://openrouter.ai/api/v1/auth/keys'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'code': code,
        'code_verifier': verifier,
        'code_challenge_method': 'S256',
      }),
    );
    if (response.statusCode != 200) {
      throw Exception(
        'OpenRouter exchange failed (${response.statusCode}): ${response.body}',
      );
    }
    final decoded = jsonDecode(response.body) as Map<String, dynamic>;
    final key = decoded['key'] as String?;
    if (key == null || key.isEmpty) {
      throw Exception('OpenRouter exchange returned no key');
    }
    return key;
  } finally {
    if (ownsClient) c.close();
  }
}

/// Opens a URL in the external browser. Overridable in tests.
final openRouterAuthLauncherProvider =
    Provider<Future<bool> Function(Uri)>((ref) {
  return (uri) => launchUrl(uri, mode: LaunchMode.externalApplication);
});

/// Code exchange step. Overridable in tests.
final openRouterCodeExchangeProvider = Provider<
    Future<String> Function({required String code, required String verifier})>(
  (ref) {
    return ({required code, required verifier}) => exchangeOpenRouterCode(
          code: code,
          verifier: verifier,
        );
  },
);
