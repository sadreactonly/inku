import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

typedef Json = Map<String, dynamic>;
typedef Request = Future<Json> Function(Json body);

String nonce() {
  final random = Random.secure();
  return List.generate(
    16,
    (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();
}

class BridgeError implements Exception {
  const BridgeError(this.message);
  final String message;
}

class Bridge {
  Bridge({this.directory});
  final String? directory;
  HttpClient? _client;
  void close() => _client?.close(force: true);

  Future<Json> request(Json body) async {
    final dirs = directory != null
        ? [directory!]
        : [
            for (final root in ['/mnt/us', '/mnt/us/.adds'])
              '$root/koreader/plugins/codex.koplugin',
            if (Platform.isMacOS)
              '${Platform.environment["HOME"]}/Library/Application Support/Kindle Finder/Codex/codex.koplugin',
          ];
    final path = dirs
        .where(
          (p) =>
              File('$p/pairing.json').existsSync() &&
              File('$p/bridge.pem').existsSync(),
        )
        .firstOrNull;
    if (path == null)
      throw const BridgeError('Pair Codex in Kindle Finder first.');
    late Uri url;
    late String token;
    late String pin;
    try {
      final pair = jsonDecode(File('$path/pairing.json').readAsStringSync());
      url = Uri.parse(pair['url']);
      token = pair['token'];
      if (url.scheme != 'https' ||
          url.path != '/chat' ||
          url.userInfo.isNotEmpty ||
          url.host.isEmpty ||
          token.isEmpty)
        throw const FormatException();
      final pem = File('$path/bridge.pem').readAsStringSync();
      pin = pem
          .replaceAll('-----BEGIN CERTIFICATE-----', '')
          .replaceAll('-----END CERTIFICATE-----', '')
          .replaceAll(RegExp(r'\s'), '');
      if (base64Decode(pin).isEmpty) throw const FormatException();
    } catch (_) {
      throw const BridgeError('Invalid pairing. Pair again in Kindle Finder.');
    }
    final client = HttpClient(context: SecurityContext(withTrustedRoots: false))
      // Kindle Finder generates a self-signed leaf for this paired address.
      ..badCertificateCallback = (cert, host, port) {
        final now = DateTime.now();
        return host == url.host &&
            port == url.port &&
            !now.isBefore(cert.startValidity) &&
            now.isBefore(cert.endValidity) &&
            base64Encode(cert.der) == pin;
      }
      ..connectionTimeout = const Duration(seconds: 7)
      ..findProxy = (_) => 'DIRECT';
    _client = client;
    Future<Json> post() async {
      final req = await client.postUrl(url);
      req.followRedirects = false;
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      req.headers.contentType = ContentType.json;
      req.add(utf8.encode(jsonEncode(body)));
      final response = await req.close();
      if (response.statusCode == 403)
        throw const BridgeError('Pair Codex again in Kindle Finder.');
      final bytes = BytesBuilder(copy: false);
      await for (final chunk in response) {
        if (bytes.length + chunk.length > 4194304)
          throw const BridgeError('History too large for this reader.');
        bytes.add(chunk);
      }
      final data = jsonDecode(utf8.decode(bytes.takeBytes())) as Json;
      if (response.statusCode != 200 || data['error'] != null)
        throw BridgeError(data['error'] ?? 'Bridge request failed.');
      return data;
    }

    try {
      return await post().timeout(const Duration(seconds: 35));
    } on BridgeError {
      rethrow;
    } on HandshakeException {
      throw const BridgeError(
        'Check the clock and pair again in Kindle Finder.',
      );
    } catch (_) {
      throw const BridgeError(
        'Check Wi-Fi and open Kindle Finder on your Mac.',
      );
    } finally {
      client.close(force: true);
      if (identical(client, _client)) _client = null;
    }
  }
}
