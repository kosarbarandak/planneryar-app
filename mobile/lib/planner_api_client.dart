import 'planner_http.dart';

// Shared request builder.
// No endpoint names or account policies are assumed.
class PlannerApiClient {
  final Uri baseUri;
  final PlannerHttpTransport transport;
  final bool allowInsecureLocalhost;
  final bool ownsTransport;

  bool _closed = false;
  Future<void>? _closeFuture;

  PlannerApiClient({
    required this.baseUri,
    required this.transport,
    this.allowInsecureLocalhost = false,
    this.ownsTransport = true,
  }) {
    if (baseUri.hasQuery || baseUri.hasFragment) {
      throw const FormatException(
        'The server base URI cannot have a query or fragment.',
      );
    }

    PlannerHttpRequest(
      method: 'GET',
      uri: baseUri,
      allowInsecureLocalhost: allowInsecureLocalhost,
    );

    for (final segment in baseUri.pathSegments) {
      if (segment.isNotEmpty) {
        _segment(segment);
      }
    }
  }

  static String _segment(String value) {
    if (!RegExp(
          r'^[A-Za-z0-9][A-Za-z0-9_.:~-]{0,159}$',
        ).hasMatch(value) ||
        value == '.' ||
        value == '..') {
      throw const FormatException(
        'Invalid API path segment.',
      );
    }

    return value;
  }

  void _checkOpen() {
    if (_closed) {
      throw const PlannerHttpFailure(
        PlannerHttpFailureKind.closed,
      );
    }
  }

  Uri _uri(
    List<String> path,
    Map<String, String> query,
  ) {
    final segments = List<String>.of(
      baseUri.pathSegments,
    );

    while (segments.isNotEmpty && segments.last.isEmpty) {
      segments.removeLast();
    }

    segments.addAll(path.map(_segment));

    return baseUri.replace(
      pathSegments: segments,
      queryParameters: query.isEmpty
          ? null
          : Map<String, String>.of(query),
    );
  }

  Map<String, String> _headers(String? accessToken) {
    final result = <String, String>{
      'accept': 'application/json',
    };

    if (accessToken != null) {
      if (accessToken.isEmpty ||
          accessToken.length > 32768 ||
          !RegExp(
            r'^[A-Za-z0-9._~+/-]+=*$',
          ).hasMatch(accessToken)) {
        throw const FormatException(
          'Invalid bearer token.',
        );
      }

      result['authorization'] = 'Bearer $accessToken';
    }

    return result;
  }

  Future<PlannerHttpResponse> request({
    required String method,
    required List<String> path,
    Map<String, String> query = const {},
    String? accessToken,
    Duration timeout = const Duration(seconds: 30),
  }) async {
    _checkOpen();

    final request = PlannerHttpRequest(
      method: method,
      uri: _uri(path, query),
      headers: _headers(accessToken),
      timeout: timeout,
      allowInsecureLocalhost: allowInsecureLocalhost,
    );

    final response = await transport.send(request);

    _checkOpen();
    return response;
  }

  Future<PlannerHttpResponse> requestJson({
    required String method,
    required List<String> path,
    required Object? data,
    Map<String, String> query = const {},
    String? accessToken,
    Duration timeout = const Duration(seconds: 30),
  }) async {
    _checkOpen();

    final request = PlannerHttpRequest.json(
      method: method,
      uri: _uri(path, query),
      data: data,
      headers: _headers(accessToken),
      timeout: timeout,
      allowInsecureLocalhost: allowInsecureLocalhost,
    );

    final response = await transport.send(request);

    _checkOpen();
    return response;
  }

  // Status codes, including 401/403/409/423, reach the API service
  // unchanged. This client does not erase local records, expire
  // purchases, retry writes, store tokens, or pretend that a failed
  // network request succeeded.
  Future<void> close() {
    final existing = _closeFuture;

    if (existing != null) {
      return existing;
    }

    _closed = true;

    final result = Future<void>.sync(() async {
      if (ownsTransport) {
        await transport.close();
      }
    });

    _closeFuture = result;
    return result;
  }

  @override
  String toString() => 'PlannerApiClient(redacted)';
}