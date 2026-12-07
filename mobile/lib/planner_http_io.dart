import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'planner_http.dart';

// Native-only transport. Select through a conditional import later.
// Each request owns its client: no stale pooled connection is reused.
class PlannerIoHttpTransport implements PlannerHttpTransport {
  final Set<HttpClient> _activeClients = <HttpClient>{};
  bool _closed = false;

  PlannerHttpFailure _connectionFailure(
    PlannerHttpFailureKind kind,
  ) {
    return PlannerHttpFailure(
      _closed ? PlannerHttpFailureKind.closed : kind,
    );
  }

  @override
  Future<PlannerHttpResponse> send(
    PlannerHttpRequest request,
  ) async {
    if (_closed) {
      throw const PlannerHttpFailure(
        PlannerHttpFailureKind.closed,
      );
    }

    final client = HttpClient()
      ..connectionTimeout = request.timeout
      ..maxConnectionsPerHost = 1
      ..autoUncompress = true
      ..userAgent = null;

    _activeClients.add(client);

    try {
      return await _sendOnce(client, request).timeout(
        request.timeout,
        onTimeout: () {
          client.close(force: true);

          throw const PlannerHttpFailure(
            PlannerHttpFailureKind.timeout,
          );
        },
      );
    } on PlannerHttpFailure {
      rethrow;
    } on TimeoutException {
      throw _connectionFailure(
        PlannerHttpFailureKind.timeout,
      );
    } on TlsException {
      // Default certificate verification is never bypassed.
      throw _connectionFailure(
        PlannerHttpFailureKind.tls,
      );
    } on SocketException {
      throw _connectionFailure(
        PlannerHttpFailureKind.network,
      );
    } on HttpException {
      throw _connectionFailure(
        PlannerHttpFailureKind.network,
      );
    } on FormatException {
      throw _connectionFailure(
        PlannerHttpFailureKind.invalidResponse,
      );
    } catch (_) {
      // Native exception messages can contain private URLs.
      throw _connectionFailure(
        PlannerHttpFailureKind.network,
      );
    } finally {
      _activeClients.remove(client);
      client.close(force: true);
    }
  }

  Future<PlannerHttpResponse> _sendOnce(
    HttpClient client,
    PlannerHttpRequest request,
  ) async {
    final outgoing = await client.openUrl(
      request.method,
      request.uri,
    );

    outgoing.followRedirects = false;
    outgoing.maxRedirects = 0;
    outgoing.persistentConnection = false;

    for (final entry in request.headers.entries) {
      outgoing.headers.set(entry.key, entry.value);
    }

    final body = request.body;

    if (body != null) {
      outgoing.contentLength = body.length;
      outgoing.add(body);
    } else if (request.method != 'GET') {
      outgoing.contentLength = 0;
    }

    final incoming = await outgoing.close();

    if (incoming.contentLength > plannerHttpMaxBodyBytes) {
      throw const PlannerHttpFailure(
        PlannerHttpFailureKind.bodyTooLarge,
      );
    }

    final headers = <String, String>{};

    incoming.headers.forEach((name, values) {
      // No cookie jar and no cookie-based authentication.
      if (name.toLowerCase() != 'set-cookie') {
        headers[name.toLowerCase()] = values.join(', ');
      }
    });

    final bytes = BytesBuilder(copy: true);
    var total = 0;

    // The size limit also applies to the decompressed stream.
    await for (final chunk in incoming) {
      total += chunk.length;

      if (total > plannerHttpMaxBodyBytes) {
        throw const PlannerHttpFailure(
          PlannerHttpFailureKind.bodyTooLarge,
        );
      }

      bytes.add(chunk);
    }

    if (_closed) {
      throw const PlannerHttpFailure(
        PlannerHttpFailureKind.closed,
      );
    }

    return PlannerHttpResponse(
      statusCode: incoming.statusCode,
      headers: headers,
      body: bytes.takeBytes(),
    );
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;

    final clients = List<HttpClient>.of(_activeClients);
    _activeClients.clear();

    for (final client in clients) {
      client.close(force: true);
    }
  }
}