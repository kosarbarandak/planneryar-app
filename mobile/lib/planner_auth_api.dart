import 'planner_api_client.dart';
import 'planner_http.dart';

enum PlannerAuthFailureKind {
  invalidCredentials,
  accountUnavailable,
  rateLimited,
  serverUnavailable,
  invalidResponse,
}

class PlannerAuthFailure implements Exception {
  final PlannerAuthFailureKind kind;

  const PlannerAuthFailure(this.kind);

  @override
  String toString() => 'PlannerAuthFailure(${kind.name})';
}

// A validated online response, not a local account or purchase license.
// Account data and credentials are saved separately by the coordinator.
class PlannerVerifiedLogin {
  final String serverUserId;
  final String username;
  final String displayName;
  final String? birthday;
  final DateTime verifiedAtUtc;
  final String accessToken;
  final DateTime tokenExpiresAtUtc;

  const PlannerVerifiedLogin._({
    required this.serverUserId,
    required this.username,
    required this.displayName,
    required this.birthday,
    required this.verifiedAtUtc,
    required this.accessToken,
    required this.tokenExpiresAtUtc,
  });

  @override
  String toString() => 'PlannerVerifiedLogin(redacted)';
}

class PlannerAuthApi {
  final PlannerApiClient client;
  final List<String> loginPath;

  PlannerAuthApi({
    required this.client,
    List<String> loginPath = const [
      'mobile',
      'v1',
      'auth',
      'login',
    ],
  }) : loginPath = List<String>.unmodifiable(loginPath) {
    if (loginPath.isEmpty) {
      throw const FormatException(
        'The login endpoint is required.',
      );
    }
  }

  static String _username(String value) {
    final normalized = value.trim().toLowerCase();

    if (!RegExp(
      r'^[a-z0-9][a-z0-9_.@-]{0,159}$',
    ).hasMatch(normalized)) {
      throw const FormatException(
        'Invalid English username.',
      );
    }

    return normalized;
  }

  static Never _invalid() {
    throw const PlannerAuthFailure(
      PlannerAuthFailureKind.invalidResponse,
    );
  }

  static Map<String, Object?> _map(Object? value) {
    if (value is! Map ||
        value.keys.any((key) => key is! String)) {
      _invalid();
    }

    return Map<String, Object?>.from(value);
  }

  static String _text(
    Object? value,
    int maximum, {
    bool empty = false,
  }) {
    if (value is! String ||
        (!empty && value.isEmpty) ||
        value.length > maximum ||
        value.contains('\u0000')) {
      _invalid();
    }

    return value;
  }

  static DateTime _utc(Object? value) {
    final text = _text(value, 40);

    final match = RegExp(
      r'^(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2}):(\d{2})(?:\.\d{1,6})?Z$',
    ).firstMatch(text);

    final date = DateTime.tryParse(text);

    if (match == null || date == null || !date.isUtc) {
      _invalid();
    }

    final parts = [
      date.year,
      date.month,
      date.day,
      date.hour,
      date.minute,
      date.second,
    ];

    for (var i = 0; i < parts.length; i++) {
      if (parts[i] != int.parse(match.group(i + 1)!)) {
        _invalid();
      }
    }

    return date;
  }

  Future<PlannerVerifiedLogin> login({
    required String username,
    required String password,
  }) async {
    final normalized = _username(username);

    // Spaces can be part of the password. Do not trim it.
    if (password.isEmpty ||
        password.length > 4096 ||
        password.contains('\u0000')) {
      throw const FormatException(
        'Invalid password input.',
      );
    }

    final response = await client.requestJson(
      method: 'POST',
      path: loginPath,
      data: {
        'schema': 1,
        'username': normalized,
        'password': password,
      },
    );

    switch (response.statusCode) {
      case 200:
        break;

      case 401:
        throw const PlannerAuthFailure(
          PlannerAuthFailureKind.invalidCredentials,
        );

      case 403:
      case 423:
        throw const PlannerAuthFailure(
          PlannerAuthFailureKind.accountUnavailable,
        );

      case 429:
        throw const PlannerAuthFailure(
          PlannerAuthFailureKind.rateLimited,
        );

      default:
        if (response.statusCode >= 500) {
          throw const PlannerAuthFailure(
            PlannerAuthFailureKind.serverUnavailable,
          );
        }

        _invalid();
    }

    final Object? decoded;

    try {
      decoded = response.decodeJson();
    } on PlannerHttpFailure {
      _invalid();
    }

    final root = _map(decoded);

    if (root['schema'] is! int ||
        root['schema'] != 1 ||
        root['verified'] != true) {
      _invalid();
    }

    final account = _map(root['account']);
    final session = _map(root['session']);

    final id = _text(account['id'], 160);

    if (!RegExp(
      r'^[A-Za-z0-9][A-Za-z0-9_.:-]{0,159}$',
    ).hasMatch(id)) {
      _invalid();
    }

    final returnedUsername = _text(
      account['username'],
      160,
    );

    if (returnedUsername != normalized) {
      _invalid();
    }

    final displayName = _text(
      account['display_name'],
      512,
      empty: true,
    );

    final birthday = account['birthday'] == null
        ? null
        : _text(
            account['birthday'],
            64,
            empty: true,
          );

    final token = _text(
      session['access_token'],
      32768,
    );

    if (!RegExp(
      r'^[A-Za-z0-9._~+/-]+=*$',
    ).hasMatch(token)) {
      _invalid();
    }

    final verifiedAt = _utc(root['verified_at']);
    final expiresAt = _utc(session['expires_at']);

    if (!expiresAt.isAfter(verifiedAt)) {
      _invalid();
    }

    return PlannerVerifiedLogin._(
      serverUserId: id,
      username: returnedUsername,
      displayName: displayName,
      birthday: birthday,
      verifiedAtUtc: verifiedAt,
      accessToken: token,
      tokenExpiresAtUtc: expiresAt,
    );
  }
}