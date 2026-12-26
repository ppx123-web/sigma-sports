import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// Parsed Server-Sent Event frame.
class SseFrame {
  const SseFrame({
    required this.event,
    required this.data,
    this.id,
  });

  final String event;
  final String data;
  final String? id;

  Map<String, dynamic>? tryDecodeJson() {
    try {
      final decoded = jsonDecode(data);
      if (decoded is Map<String, dynamic>) return decoded;
    } catch (_) {
      // Non-JSON payload
    }
    return null;
  }
}

/// Lightweight native HTTP + SSE client over `dart:io` HttpClient.
///
/// Works on macOS, Linux, and Android without external transport dependencies.
class SseHttpClient {
  SseHttpClient({HttpClient? httpClient}) : _providedClient = httpClient;

  final HttpClient? _providedClient;
  HttpClient? _lazyClient;

  HttpClient get _httpClient {
    if (_providedClient != null) return _providedClient;
    return _lazyClient ??= HttpClient()
      ..connectionTimeout = const Duration(seconds: 4);
  }

  /// Parses an incoming UTF-8 line stream into [SseFrame] events.
  static Stream<SseFrame> parseLines(Stream<String> lines) async* {
    String currentEvent = 'message';
    String? currentId;
    final dataBuffer = StringBuffer();

    await for (final rawLine in lines) {
      final line = rawLine.endsWith('\r')
          ? rawLine.substring(0, rawLine.length - 1)
          : rawLine;
      if (line.isEmpty) {
        if (dataBuffer.isNotEmpty) {
          final payload = dataBuffer.toString();
          yield SseFrame(
            event: currentEvent,
            data: payload.endsWith('\n')
                ? payload.substring(0, payload.length - 1)
                : payload,
            id: currentId,
          );
          currentEvent = 'message';
          currentId = null;
          dataBuffer.clear();
        }
        continue;
      }
      if (line.startsWith(':')) continue;
      if (line.startsWith('event:')) {
        currentEvent = line.substring(6).trim();
      } else if (line.startsWith('id:')) {
        currentId = line.substring(3).trim();
      } else if (line.startsWith('data:')) {
        dataBuffer.writeln(line.substring(5).trimLeft());
      }
    }

    if (dataBuffer.isNotEmpty) {
      final payload = dataBuffer.toString();
      yield SseFrame(
        event: currentEvent,
        data: payload.endsWith('\n')
            ? payload.substring(0, payload.length - 1)
            : payload,
        id: currentId,
      );
    }
  }

  Future<Map<String, dynamic>?> requestJson(
    String method,
    Uri uri, {
    Map<String, dynamic>? body,
    Map<String, String>? headers,
  }) async {
    final request = await _httpClient.openUrl(method, uri);
    request.headers.set(HttpHeaders.acceptHeader, 'application/json');
    headers?.forEach(request.headers.set);
    if (body != null) {
      request.headers.contentType = ContentType.json;
      request.write(jsonEncode(body));
    }
    final response = await request.close();
    final text = await response.transform(utf8.decoder).join();
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw HttpException(
        'HTTP ${response.statusCode}: $text',
        uri: uri,
      );
    }
    if (text.trim().isEmpty) return null;
    final decoded = jsonDecode(text);
    return decoded is Map<String, dynamic>
        ? decoded
        : <String, dynamic>{'data': decoded};
  }

  Stream<SseFrame> openSse(
    String method,
    Uri uri, {
    Map<String, dynamic>? body,
    Map<String, String>? headers,
    bool followRedirects = true,
  }) async* {
    final request = await _httpClient.openUrl(method, uri);
    request.followRedirects = followRedirects;
    request.headers.set(HttpHeaders.acceptHeader, 'text/event-stream');
    request.headers.set(HttpHeaders.cacheControlHeader, 'no-cache');
    headers?.forEach(request.headers.set);
    if (body != null) {
      request.headers.contentType = ContentType.json;
      request.write(jsonEncode(body));
    }
    final response = await request.close();
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw SseHttpException(response.statusCode, uri);
    }
    final lines =
        response.transform(utf8.decoder).transform(const LineSplitter());
    yield* parseLines(lines);
  }

  void close() {
    _lazyClient?.close(force: true);
    _providedClient?.close(force: true);
  }
}

class SseHttpException extends HttpException {
  SseHttpException(this.statusCode, Uri uri)
    : super('SSE HTTP $statusCode', uri: uri);

  final int statusCode;
}
