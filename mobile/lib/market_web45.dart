import 'dart:async';
import 'dart:js_interop';

@JS('fetch')
external JSPromise<JSObject> _fetch45(JSString url, JSObject options);
@JS('AbortController')
extension type _Abort45._(JSObject _) implements JSObject {
  external factory _Abort45();
  external JSObject get signal;
  external void abort();
}
@JS()
extension type _Options45._(JSObject _) implements JSObject {
  external factory _Options45({JSObject signal, JSString credentials, JSString cache, JSString redirect});
}
extension type _Response45._(JSObject _) implements JSObject {
  external bool get ok;
  external JSPromise<JSString> text();
}
// Same-origin relay is required: public live.json does not allow browser CORS.
// price_preview45.py provides this route locally, without forwarding private data.
Future<String> fetchAssetPrices45() async {
  final abort = _Abort45();
  final timer = Timer(const Duration(seconds: 15), () { abort.abort(); });
  try {
    final raw = await _fetch45('/api/asset-prices45'.toJS,
      _Options45(signal: abort.signal, credentials: 'omit'.toJS, cache: 'no-store'.toJS, redirect: 'error'.toJS)).toDart.timeout(const Duration(seconds: 16));
    final response = _Response45._(raw);
    if (!response.ok) throw StateError('دریافت قیمت از منبع ممکن نشد.');
    final text = (await response.text().toDart.timeout(const Duration(seconds: 16))).toDart;
    if (text.length > 262144) throw const FormatException('پاسخ قیمت بیش از اندازه است.');
    return text;
  } finally {
    timer.cancel();
    abort.abort();
  }
}
