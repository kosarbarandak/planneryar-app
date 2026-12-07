import 'dart:async';
import 'dart:convert';
import 'dart:io';

// Public rates only. No account, holding, token or private information is sent.
Future<String> fetchAssetPrices45() async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
  try {
    return await (() async {
      final request = await client.getUrl(Uri.parse('https://nerkh.jahankhahan.shop/data/live.json'));
      request.followRedirects = false;
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      final response = await request.close();
      if (response.statusCode != 200) throw const HttpException('دریافت قیمت از منبع ممکن نشد.');
      final bytes = <int>[];
      await for (final chunk in response) {
        if (bytes.length + chunk.length > 262144) throw const FormatException('پاسخ قیمت بیش از اندازه است.');
        bytes.addAll(chunk);
      }
      return utf8.decode(bytes);
    })().timeout(const Duration(seconds: 15));
  } finally {
    client.close(force: true);
  }
}
