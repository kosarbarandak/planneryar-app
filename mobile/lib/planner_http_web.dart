import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

import 'planner_http.dart';

// Browser-only transport, selected through a conditional import.
// It uses the platform fetch() call, the same way planner_storage_web.dart
// uses IndexedDB through dart:js_interop. No extra package is required.
//
// Requests are cross-origin to the server, so the server must allow this
// page's origin; the access endpoints and the mobile endpoints already do.
// Response headers that the browser does not expose stay invisible, which is
// why nothing here depends on reading, say, Set-Cookie.

@JS('fetch')
external JSPromise<JSObject> _plannerFetch(JSString input, JSObject init);

class PlannerWebHttpTransport implements PlannerHttpTransport {
  bool _closed = false;

  PlannerHttpFailure _connectionFailure(PlannerHttpFailureKind kind) =>
      PlannerHttpFailure(
        _closed ? PlannerHttpFailureKind.closed : kind,
      );

  @override
  Future<PlannerHttpResponse> send(
    PlannerHttpRequest request,
  ) async {
    if (_closed) {
      throw const PlannerHttpFailure(
        PlannerHttpFailureKind.closed,
      );
    }

    final init = _requestInit(request);
    final JSObject response;

    try {
      response = await _plannerFetch(
        request.uri.toString().toJS,
        init,
      ).toDart.timeout(
        request.timeout,
        onTimeout: () => throw _connectionFailure(
          PlannerHttpFailureKind.timeout,
        ),
      );
    } on PlannerHttpFailure {
      rethrow;
    } on TimeoutException {
      throw _connectionFailure(PlannerHttpFailureKind.timeout);
    } catch (_) {
      // A rejected fetch is a network-level failure: the server was not
      // reached, or the browser refused the request.
      throw _connectionFailure(PlannerHttpFailureKind.network);
    }

    final status = response.getProperty<JSNumber?>('status'.toJS);

    final List<int> body;

    try {
      final buffer = await response
          .callMethod<JSPromise<JSAny?>>('arrayBuffer'.toJS)
          .toDart
          .timeout(
            request.timeout,
            onTimeout: () => throw _connectionFailure(
              PlannerHttpFailureKind.timeout,
            ),
          );

      body = buffer == null
          ? const <int>[]
          : (buffer as JSArrayBuffer).toDart.asUint8List();
    } on PlannerHttpFailure {
      rethrow;
    } catch (_) {
      throw const PlannerHttpFailure(
        PlannerHttpFailureKind.invalidResponse,
      );
    }

    if (body.length > plannerHttpMaxBodyBytes) {
      throw const PlannerHttpFailure(
        PlannerHttpFailureKind.bodyTooLarge,
      );
    }

    return PlannerHttpResponse(
      statusCode: status == null ? 0 : status.toDartInt,
      headers: _responseHeaders(response),
      body: body,
    );
  }

  JSObject _requestInit(
    PlannerHttpRequest request,
  ) {
    final init = JSObject();

    init.setProperty(
      'method'.toJS,
      request.method.toJS,
    );
    init.setProperty(
      'headers'.toJS,
      _headerObject(request.headers),
    );
    init.setProperty('mode'.toJS, 'cors'.toJS);
    init.setProperty('credentials'.toJS, 'omit'.toJS);
    init.setProperty('redirect'.toJS, 'follow'.toJS);

    final body = request.body;

    if (body != null) {
      init.setProperty(
        'body'.toJS,
        Uint8List.fromList(body).toJS,
      );
    }

    return init;
  }

  JSObject _headerObject(
    Map<String, String> headers,
  ) {
    final result = JSObject();

    headers.forEach((name, value) {
      result.setProperty(name.toJS, value.toJS);
    });

    return result;
  }

  Map<String, String> _responseHeaders(
    JSObject response,
  ) {
    final result = <String, String>{};
    final headers = response.getProperty<JSObject?>('headers'.toJS);

    if (headers == null) return result;

    void collect(JSAny? value, JSAny? key, JSAny? parent) {
      if (value == null || key == null) return;

      final name = (key as JSString).toDart.toLowerCase();

      if (name.isEmpty || result.containsKey(name)) return;

      result[name] = (value as JSString).toDart;
    }

    try {
      headers.callMethod<JSAny?>(
        'forEach'.toJS,
        collect.toJS,
      );
    } catch (_) {
      // Unreadable headers must not turn a usable response into a failure.
    }

    return result;
  }

  @override
  Future<void> close() async {
    _closed = true;
  }
}
