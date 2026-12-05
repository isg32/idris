import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:idris/platform/net.dart';

void main() {
  test('falls back to a normal connection when IPv6 fails', () async {
    // Listening on IPv4 only: the preferred (IPv6) ::1 is refused.
    final v6 = await InternetAddress.lookup(
      'localhost',
      type: InternetAddressType.IPv6,
    );
    expect(v6, isNotEmpty, reason: 'the IPv6 attempt has to happen');
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen(
      (req) => req.response
        ..write('hello')
        ..close(),
    );
    final client = youtubeHttpClient(
      family: () async => InternetAddressType.IPv6,
    );
    try {
      final req = await client.getUrl(
        Uri.parse('http://localhost:${server.port}/'),
      );
      final res = await req.close();
      expect(await res.transform(utf8.decoder).join(), 'hello');
    } finally {
      client.close(force: true);
      await server.close(force: true);
    }
  });
}
