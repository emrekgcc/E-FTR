import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb;
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';
import '../domain/models.dart';

class ApiFailure implements Exception {
  const ApiFailure(this.message, [this.status]);
  final String message;
  final int? status;
  @override
  String toString() => message;
}

String mutationId() {
  final random = Random.secure();
  final bytes = List.generate(16, (_) => random.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  final hex = bytes
      .map((value) => value.toRadixString(16).padLeft(2, '0'))
      .join();
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
}

class Api {
  Api({http.Client? client, String? baseUrl})
    : _client =
          client ??
          (kIsWeb
              ? http.Client()
              : IOClient(
                  HttpClient()..idleTimeout = const Duration(seconds: 3),
                )),
      baseUrl =
          baseUrl ??
          const String.fromEnvironment(
            'API_BASE_URL',
            defaultValue: 'http://127.0.0.1:8765',
          );
  final http.Client _client;
  final String baseUrl;
  String? token;
  Uri _url(String path) {
    final uri = Uri.parse('$baseUrl$path');
    if (uri.scheme != 'https' &&
        !['127.0.0.1', 'localhost', '10.0.2.2'].contains(uri.host)) {
      throw const ApiFailure('Uzak sunucu bağlantısı HTTPS kullanmalıdır.');
    }
    return uri;
  }

  Map<String, String> get _headers => {
    'X-EFTR-Platform': kIsWeb ? 'web' : defaultTargetPlatform.name,
    if (token != null) 'Authorization': 'Bearer $token',
  };
  Uri libraryMediaUri(String id) => _url('/v1/library-media/$id');
  Map<String, String> get mediaHeaders => Map.unmodifiable(_headers);
  dynamic _decode(http.Response response) {
    if (response.statusCode == 204) return null;
    dynamic body;
    try {
      body = jsonDecode(utf8.decode(response.bodyBytes));
    } catch (_) {
      if (response.statusCode < 400) {
        throw const ApiFailure(
          'Sunucudan geçerli uygulama yanıtı alınamadı. Bağlantınızı kontrol edip tekrar deneyin.',
        );
      }
      body = null;
    }
    if (response.statusCode >= 400) {
      final detail = body is Map ? body['detail'] : null;
      throw ApiFailure(
        detail is String
            ? detail
            : response.statusCode == 422
            ? 'Bilgileri kontrol edin. Eksik veya geçersiz alan var.'
            : 'İşlem tamamlanamadı. Tekrar deneyin.',
        response.statusCode,
      );
    }
    return body;
  }

  Uint8List _binary(http.Response response, Set<String> types) {
    final mime = response.headers['content-type']
        ?.split(';')
        .first
        .trim()
        .toLowerCase();
    if (response.bodyBytes.isEmpty || !types.contains(mime)) {
      throw const ApiFailure(
        'Beklenen dosya sunucudan alınamadı. Bağlantınızı kontrol edip tekrar deneyin.',
      );
    }
    return response.bodyBytes;
  }

  Future<dynamic> request(
    String method,
    String path, {
    Json? body,
    String? key,
    bool asBytes = false,
  }) async {
    final timeout = Duration(seconds: asBytes ? 90 : 20);
    final url = _url(path);
    final headers = {
      ..._headers,
      'Content-Type': 'application/json',
      'Idempotency-Key': ?key,
    };
    final encoded = body == null ? null : jsonEncode(body);
    final canRetry =
        method == 'GET' ||
        (method == 'POST' && path.endsWith('/messages') && key != null);
    for (var attempt = 0; ; attempt++) {
      try {
        final request = http.Request(method, url)..headers.addAll(headers);
        if (encoded != null) request.body = encoded;
        final response = await http.Response.fromStream(
          await _client.send(request).timeout(timeout),
        ).timeout(timeout);
        if (asBytes && response.statusCode < 400) {
          return _binary(response, {
            'application/zip',
            'application/octet-stream',
          });
        }
        return _decode(response);
      } on TimeoutException {
        throw const ApiFailure(
          'Sunucuya ulaşılamadı. Bağlantınızı kontrol edip tekrar deneyin.',
        );
      } on http.ClientException {
        if (canRetry && attempt == 0) continue;
        throw const ApiFailure(
          'Sunucu bağlantısı kurulamadı. İnternet bağlantınızı ve servis erişimini kontrol edin.',
        );
      }
    }
  }

  Future<String> waitForMessageUpdate(
    String? cursor,
    Future<void> abort,
  ) async {
    final url = _url(
      '/v1/message-updates',
    ).replace(queryParameters: cursor == null ? null : {'cursor': cursor});
    final request = http.AbortableRequest('GET', url, abortTrigger: abort)
      ..headers.addAll(_headers)
      ..followRedirects = false;
    final response = await _client
        .send(request)
        .then(http.Response.fromStream)
        .timeout(const Duration(seconds: 30));
    final body = _decode(response);
    if (body is! Map || body['cursor'] is! String) {
      throw const ApiFailure('Mesaj güncellemesi alınamadı.');
    }
    return body['cursor'] as String;
  }

  Future<Json> upload(
    String careId,
    String filename,
    Uint8List bytes, {
    bool profilePhoto = false,
    bool library = false,
  }) async {
    if (bytes.length > 25 * 1024 * 1024) {
      throw const ApiFailure('Dosya en fazla 25 MB olabilir.');
    }
    final request = http.MultipartRequest(
      'POST',
      _url(
        profilePhoto
            ? '/v1/profile-photo'
            : library
            ? '/v1/clinics/$careId/media'
            : '/v1/relationships/$careId/attachments',
      ),
    );
    request.headers.addAll(_headers);
    request.files.add(
      http.MultipartFile.fromBytes('file', bytes, filename: filename),
    );
    try {
      final response = await http.Response.fromStream(
        await _client.send(request).timeout(const Duration(seconds: 45)),
      ).timeout(const Duration(seconds: 45));
      return Map<String, dynamic>.from(_decode(response));
    } on TimeoutException {
      throw const ApiFailure(
        'Dosya gönderimi zaman aşımına uğradı. Dosya listesini yenileyin.',
      );
    } on http.ClientException {
      throw const ApiFailure('Dosya gönderilemedi. Bağlantınızı kontrol edin.');
    }
  }

  Future<Uint8List> download(
    String id, {
    bool profilePhoto = false,
    bool library = false,
  }) async {
    try {
      final response = await _client
          .get(
            _url(
              profilePhoto
                  ? '/v1/profile-photo/$id'
                  : library
                  ? '/v1/library-media/$id'
                  : '/v1/attachments/$id',
            ),
            headers: _headers,
          )
          .timeout(const Duration(seconds: 45));
      if (response.statusCode >= 400) _decode(response);
      return _binary(response, {
        'application/pdf',
        'image/jpeg',
        'image/png',
        'video/mp4',
        'application/octet-stream',
      });
    } on TimeoutException {
      throw const ApiFailure('Dosya indirme zaman aşımına uğradı.');
    } on http.ClientException {
      throw const ApiFailure('Dosya indirilemedi. Bağlantınızı kontrol edin.');
    }
  }

  void close() {
    _client.close();
  }
}
