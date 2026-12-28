import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

/// PKCE (RFC 7636) verifier/challenge pair for the Authorization Code flow.
///
/// The verifier stays on this device; only [challenge] travels in the browser
/// URL. SHA-256 (`S256`) is what Discord expects for a public client.
class PkcePair {
  const PkcePair({required this.verifier, required this.challenge});

  final String verifier;
  final String challenge;

  static const int _verifierBytes = 32;
  static final _random = Random.secure();

  /// Generates a 43-character verifier and its S256 challenge.
  factory PkcePair.generate([Random? random]) {
    final source = random ?? _random;
    final bytes = List<int>.generate(
      _verifierBytes,
      (_) => source.nextInt(256),
    );
    final verifier = _base64Url(bytes);
    return PkcePair(verifier: verifier, challenge: challengeFor(verifier));
  }

  /// SHA-256 base64url without padding, as required by RFC 7636.
  static String challengeFor(String verifier) =>
      _base64Url(sha256.convert(utf8.encode(verifier)).bytes);

  /// Whether [verifier] matches this challenge (constant-time comparison).
  bool matches(String verifier) {
    final expected = challengeFor(verifier);
    if (expected.length != challenge.length) return false;
    var difference = 0;
    for (var i = 0; i < expected.length; i++) {
      difference |= expected.codeUnitAt(i) ^ challenge.codeUnitAt(i);
    }
    return difference == 0;
  }

  static String _base64Url(List<int> bytes) =>
      base64UrlEncode(bytes).replaceAll('=', '');
}

/// Random opaque `state` used to reject forged callbacks.
String randomOAuthState([int bytes = 32, Random? random]) {
  final source = random ?? Random.secure();
  return PkcePair._base64Url(
    List<int>.generate(bytes, (_) => source.nextInt(256)),
  );
}
