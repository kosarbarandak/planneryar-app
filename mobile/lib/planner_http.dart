import 'dart:convert';

const int plannerHttpMaxBodyBytes = 16 * 1024 * 1024;

enum PlannerHttpFailureKind {
  timeout,
  network,
  tls,
  bodyTooLarge,
  invalidResponse,
  closed,
}

class PlannerHttpFailure implements Exception {
  final PlannerHttpFailureKind kind;

  const PlannerHttpFailure(this.kind);

  @override
  String toString() => 'PlannerHttpFailure(${kind.name})';
}

List<int> _checkedBytes(List<int> bytes) {
  if (bytes.length > plannerHttpMaxBodyBytes) {
    throw const PlannerHttpFailure(
      PlannerHttpFailureKind.bodyTooLarge,
    );
  }

  if (bytes.any((value) => value < 0 || value > 255)) {
    throw const FormatException('Invalid HTTP body bytes.');
  }

  return List<int>.unmodifiable(bytes);
}

Map<String, String> _checkedHeaders(
  Map<String, String> headers, {
  required bool request,
}) {
  final result = <String, String>{};
  final token = RegExp(r"^[!#$%&'*+.^_`|~0-9A-Za-z-]+$");

  for (final entry in headers.entries) {
    final name = entry.key.toLowerCase();
    final value = entry.value;

    if (!token.hasMatch(name) ||
        value.codeUnits.any(
          (unit) => unit == 127 || (unit < 32 && unit != 9),
        )) {
      throw const FormatException('Invalid HTTP header.');
    }

    if (request &&
        const {
          'host',
          'content-length',
          'transfer-encoding',
          'connection',
          'cookie',
          'set-cookie',
          'origin',
          'referer',
        }.contains(name)) {
      throw const FormatException('Unsupported request header.');
    }

    if (result.containsKey(name)) {
      throw const FormatException('Duplicate HTTP header name.');
    }

    result[name] = value;
  }

  return Map<String, String>.unmodifiable(result);
}

class PlannerHttpRequest {
  final String method;
  final Uri uri;
  final Map<String, String> headers;
  final List<int>? body;
  final Duration timeout;

  PlannerHttpRequest({
    required String method,
    required this.uri,
    Map<String, String> headers = const {},
    List<int>? body,
    this.timeout = const Duration(seconds: 30),
    bool allowInsecureLocalhost = false,
  }) : method = method.toUpperCase(),
       headers = _checkedHeaders(headers, request: true),
       body = body == null ? null : _checkedBytes(body) {
    if (!const {
      'GET',
      'POST',
      'PUT',
      'PATCH',
      'DELETE',
    }.contains(this.method)) {
      throw const FormatException('Unsupported HTTP method.');
    }

    if (!uri.hasAuthority ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasFragment) {
      throw const FormatException('Invalid server URI.');
    }

    final localHttp = allowInsecureLocalhost &&
        uri.scheme == 'http' &&
        const {
          'localhost',
          '127.0.0.1',
          '::1',
        }.contains(uri.host.toLowerCase());

    if (uri.scheme != 'https' && !localHttp) {
      throw const FormatException(
        'HTTPS is required for the server.',
      );
    }

    if (timeout <= Duration.zero ||
        timeout > const Duration(minutes: 5)) {
      throw const FormatException('Invalid HTTP timeout.');
    }

    if (this.method == 'GET' && body != null) {
      throw const FormatException(
        'GET requests cannot have a body.',
      );
    }
  }

  factory PlannerHttpRequest.json({
    required String method,
    required Uri uri,
    required Object? data,
    Map<String, String> headers = const {},
    Duration timeout = const Duration(seconds: 30),
    bool allowInsecureLocalhost = false,
  }) {
    final normalized = _checkedHeaders(
      headers,
      request: true,
    );

    final merged = <String, String>{
      ...normalized,
      'content-type': 'application/json; charset=utf-8',
    };

    merged.putIfAbsent('accept', () => 'application/json');

    return PlannerHttpRequest(
      method: method,
      uri: uri,
      headers: merged,
      body: utf8.encode(jsonEncode(data)),
      timeout: timeout,
      allowInsecureLocalhost: allowInsecureLocalhost,
    );
  }

  // Never print URLs, headers, tokens or request bodies.
  @override
  String toString() => 'PlannerHttpRequest($method, redacted)';
}

class PlannerHttpResponse {
  final int statusCode;
  final Map<String, String> headers;
  final List<int> body;

  PlannerHttpResponse({
    required this.statusCode,
    Map<String, String> headers = const {},
    required List<int> body,
  }) : headers = _checkedHeaders(headers, request: false),
       body = _checkedBytes(body) {
    if (statusCode < 100 || statusCode > 599) {
      throw const PlannerHttpFailure(
        PlannerHttpFailureKind.invalidResponse,
      );
    }
  }

  bool get isSuccess => statusCode >= 200 && statusCode < 300;

  Object? decodeJson() {
    if (body.isEmpty) return null;

    try {
      return jsonDecode(
        utf8.decode(body, allowMalformed: false),
      );
    } on FormatException {
      throw const PlannerHttpFailure(
        PlannerHttpFailureKind.invalidResponse,
      );
    }
  }

  @override
  String toString() {
    return 'PlannerHttpResponse($statusCode, redacted)';
  }
}

// Implementations must enforce the response size limit while streaming,
// use the request timeout for the entire operation, and never auto-retry
// or follow redirects. Authentication uses explicit headers, not cookies.
//
// A network error does not prove that the server rejected a write.
// Non-2xx responses are returned unchanged for the API layer to handle.
abstract interface class PlannerHttpTransport {
  Future<PlannerHttpResponse> send(PlannerHttpRequest request);

  Future<void> close();
}