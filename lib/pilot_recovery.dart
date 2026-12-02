import 'dart:convert';

import 'package:http/http.dart' as http;

enum PilotRecoveryIssue { invalidCode, weakPassword, unavailable }

class PilotRecoveryException implements Exception {
  const PilotRecoveryException(this.issue);

  final PilotRecoveryIssue issue;
}

class PilotRecovery {
  PilotRecovery(this._project, this._publishableKey);

  final Uri _project;
  final String _publishableKey;

  // Keep the recovery token out of the SDK's signed-in state and Web broadcast.
  Future<http.Response> _request(
    String method,
    String path,
    Map<String, String> body, {
    String? token,
  }) async {
    final client = http.Client();
    try {
      final request = http.Request(method, _project.resolve('/auth/v1/$path'))
        ..followRedirects = false
        ..headers.addAll({
          'apikey': _publishableKey,
          'Content-Type': 'application/json',
          if (token != null) 'Authorization': 'Bearer $token',
        })
        ..body = jsonEncode(body);
      return await client
          .send(request)
          .then(http.Response.fromStream)
          .timeout(const Duration(seconds: 10));
    } catch (_) {
      throw const PilotRecoveryException(PilotRecoveryIssue.unavailable);
    } finally {
      client.close();
    }
  }

  Future<void> sendCode(String email) async {
    final response = await _request('POST', 'recover', {'email': email});
    // Return the same result for account-specific responses, including limits.
    final category = response.statusCode ~/ 100;
    if (category != 2 && category != 4) {
      throw const PilotRecoveryException(PilotRecoveryIssue.unavailable);
    }
  }

  Future<void> resetPassword(String email, String code, String password) async {
    final verified = await _request('POST', 'verify', {
      'email': email,
      'token': code,
      'type': 'recovery',
    });
    if (verified.statusCode == 400 ||
        verified.statusCode == 403 ||
        verified.statusCode == 422) {
      throw const PilotRecoveryException(PilotRecoveryIssue.invalidCode);
    }
    if (verified.statusCode != 200) {
      throw const PilotRecoveryException(PilotRecoveryIssue.unavailable);
    }
    final token = _object(verified)['access_token'];
    if (token is! String || token.isEmpty) {
      throw const PilotRecoveryException(PilotRecoveryIssue.unavailable);
    }
    final updated = await _request('PUT', 'user', {
      'password': password,
    }, token: token);
    if (updated.statusCode != 200) {
      final details = _object(updated);
      final error = details['error_code'] ?? details['code'];
      throw PilotRecoveryException(
        error == 'weak_password' || error == 'same_password'
            ? PilotRecoveryIssue.weakPassword
            : PilotRecoveryIssue.unavailable,
      );
    }
    // Auth revokes other sessions after a password change. Close the remaining
    // recovery session as well. The pilot API rejects recovery tokens.
    try {
      await _request('POST', 'logout?scope=local', {}, token: token);
    } on PilotRecoveryException catch (_) {
      // The password change has already succeeded. Discard the token.
    }
  }

  Map<String, dynamic> _object(http.Response response) {
    try {
      final json = jsonDecode(response.body);
      return json is Map<String, dynamic> ? json : const {};
    } on FormatException {
      return const {};
    }
  }
}
