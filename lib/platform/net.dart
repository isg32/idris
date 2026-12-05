import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';

/// One network route for everything that talks to YouTube.
///
/// YouTube signs each stream link for the address that asked for it and
/// refuses it (403) from any other. On mobile data, a phone often has IPv6
/// *and* IPv4 behind a carrier NAT whose public address can change from one
/// connection to the next (seen on Airtel: the first 1 MB downloads, the
/// next request is refused). So the request for a link and every download
/// of it leave by the same stable route: IPv6 when the phone has a public
/// IPv6 address (no NAT), else IPv4.
Future<InternetAddressType> preferredFamily() async {
  try {
    final interfaces = await NetworkInterface.list(
      type: InternetAddressType.IPv6,
    );
    for (final i in interfaces) {
      for (final a in i.addresses) {
        if (_isPublicV6(a)) return InternetAddressType.IPv6;
      }
    }
  } on Object {
    // Can't list interfaces: IPv4.
  }
  return InternetAddressType.IPv4;
}

bool _isPublicV6(InternetAddress a) {
  if (a.type != InternetAddressType.IPv6) return false;
  if (a.isLoopback || a.isLinkLocal || a.isMulticast) return false;
  // 2000::/3 is the global unicast range (this also rules out fc00::/7).
  return a.rawAddress.first & 0xe0 == 0x20;
}

/// How long a connection over the preferred family gets before Idris gives
/// up on it and connects normally.
const preferredTry = Duration(seconds: 4);

/// Until when the preferred family is skipped, after it failed where a
/// normal connection worked (a network that hands out IPv6 addresses but
/// doesn't route them): so each request doesn't wait [preferredTry] again.
DateTime _skipPreferredUntil = DateTime(0);

/// An [HttpClient] that connects over [preferredFamily] when the host has
/// an address of that family, and normally otherwise, or when that fails.
HttpClient youtubeHttpClient({
  Future<InternetAddressType> Function() family = preferredFamily,
}) => HttpClient()
  ..connectionFactory = (uri, proxyHost, proxyPort) async {
    final port = uri.hasPort ? uri.port : (uri.scheme == 'https' ? 443 : 80);
    List<InternetAddress> addresses = const [];
    if (DateTime.now().isAfter(_skipPreferredUntil)) {
      try {
        addresses = await InternetAddress.lookup(uri.host, type: await family());
      } on SocketException {
        // None of that family: connect normally below.
      }
    }
    var cancelled = false;
    ConnectionTask<Socket>? current;

    Future<Socket> connect() async {
      for (final a in addresses.take(2)) {
        if (cancelled) break;
        try {
          final task = await Socket.startConnect(a, port);
          current = task;
          return await task.socket.timeout(
            preferredTry,
            onTimeout: () {
              task.cancel();
              throw SocketException('Timed out', address: a, port: port);
            },
          );
        } on SocketException {
          // Try the next, then normally.
        }
      }
      if (cancelled) throw const SocketException('Cancelled');
      final task = await Socket.startConnect(uri.host, port);
      current = task;
      final socket = await task.socket;
      if (addresses.isNotEmpty) {
        _skipPreferredUntil = DateTime.now().add(const Duration(minutes: 10));
      }
      return socket;
    }

    Future<Socket> open() async {
      final s = await connect();
      if (uri.scheme != 'https') return s;
      return SecureSocket.secure(s, host: uri.host);
    }

    return ConnectionTask.fromSocket(open(), () {
      cancelled = true;
      current?.cancel();
    });
  };

/// The same route as a `package:http` client, for youtube_explode.
http.Client youtubeClient() => IOClient(youtubeHttpClient());
