import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../models/trends.dart';
import 'intervals_models.dart';

class IntervalsApiException implements Exception {
  const IntervalsApiException(this.message, {this.statusCode, this.retryAfter});

  final String message;
  final int? statusCode;
  final Duration? retryAfter;

  @override
  String toString() => message;
}

/// Authenticated Intervals.icu REST transport. Mutations are attempted once.
class IntervalsClient {
  IntervalsClient({
    required String apiKey,
    required String athleteId,
    Uri? baseUri,
  }) : athleteId = athleteId.trim().isEmpty ? '0' : athleteId.trim(),
       _authorization =
           'Basic ${base64Encode(utf8.encode('API_KEY:${apiKey.trim()}'))}',
       _baseUri = baseUri ?? Uri.https('intervals.icu', '/api/v1'),
       _http = HttpClient()
         ..connectionTimeout = const Duration(seconds: 12)
         ..maxConnectionsPerHost = 4 {
    if (apiKey.trim().isEmpty) {
      throw const IntervalsApiException('请在设置中配置 Intervals.icu API Key。');
    }
  }

  final String athleteId;
  final String _authorization;
  final Uri _baseUri;
  final HttpClient _http;

  static const _requestTimeout = Duration(seconds: 25);
  static const maxActivityFileBytes = 16 * 1024 * 1024;
  static const _retryableStatuses = {429, 502, 503, 504};
  static const _unreadable = 'Intervals.icu 返回了无法识别的数据。';
  static const _unknownWrite = 'Intervals.icu 未确认写入结果，请先刷新记录再重试。';

  List<String> get _athlete => ['athlete', athleteId];

  Future<Map<String, dynamic>> athlete() => _object('GET', _athlete);

  Future<List<Map<String, dynamic>>> activities(String oldest, String newest) =>
      _list(
        [..._athlete, 'activities'],
        {
          'oldest': oldest,
          // Include every timestamp on the final local day.
          'newest': newest.contains('T') ? newest : '${newest}T23:59:59.999',
          'fields': _activityListFields,
        },
      );

  Future<Map<String, dynamic>> activity(
    String activityId, {
    bool includeIntervals = true,
  }) => _object(
    'GET',
    ['activity', activityId],
    query: {'intervals': '$includeIntervals'},
  );

  Future<List<Map<String, dynamic>>> streams(String activityId) => _list(
    ['activity', activityId, 'streams'],
    {'types': 'time,watts,heartrate,cadence,altitude,velocity_smooth'},
  );

  Future<Uint8List> originalActivityFile(String activityId) async =>
      await _request('GET', ['activity', activityId, 'file'], readBinary: true)
          as Uint8List;

  Future<List<Map<String, dynamic>>> wellness(String oldest, String newest) =>
      _list([..._athlete, 'wellness'], {'oldest': oldest, 'newest': newest});

  Future<List<Map<String, dynamic>>> events(String oldest, String newest) =>
      _list([..._athlete, 'events'], {'oldest': oldest, 'newest': newest});

  Future<Map<String, dynamic>> event(String eventId) =>
      _object('GET', [..._athlete, 'events', _eventId(eventId)]);

  Future<Map<String, dynamic>> updateActivity(
    String activityId,
    Map<String, dynamic> patch,
  ) => _object('PUT', ['activity', activityId], body: patch, allowEmpty: true);

  Future<Map<String, dynamic>> upsertWellness(
    String date,
    Map<String, dynamic> patch,
  ) => _object(
    'PUT',
    [..._athlete, 'wellness', date],
    body: patch,
    allowEmpty: true,
  );

  Future<Map<String, dynamic>> createEvent(Map<String, dynamic> payload) =>
      _object(
        'POST',
        [..._athlete, 'events'],
        query: {'upsertOnUid': 'false'},
        body: payload,
      );

  Future<Map<String, dynamic>> updateEvent(
    String eventId,
    Map<String, dynamic> patch,
  ) => _object(
    'PUT',
    [..._athlete, 'events', _eventId(eventId)],
    body: patch,
    allowEmpty: true,
  );

  Future<void> deleteEvent(String eventId) async {
    await _request(
      'DELETE',
      [..._athlete, 'events', _eventId(eventId)],
      query: {'others': 'false'},
      parseResponse: false,
    );
  }

  Future<Map<int, CapabilityCurves>> capabilityCurves() async {
    final payloads = await Future.wait([
      _curves('power', 'Ride', 'secs'),
      _curves('hr', 'Ride', 'secs'),
      _curves('pace', 'Run', 'distance'),
    ]);
    return IntervalsModels.capabilityCurves(
      power: payloads[0],
      heartRate: payloads[1],
      pace: payloads[2],
    );
  }

  Future<Map<String, dynamic>> _curves(
    String metric,
    String sport,
    String axis,
  ) async {
    try {
      return await _object(
        'GET',
        [..._athlete, '$metric-curves.json'],
        query: {
          'curves': '42d,90d,1y',
          'type': sport,
          'fields': 'list.id,list.$axis,list.values',
        },
      );
    } on IntervalsApiException catch (error) {
      if (error.statusCode == 404) return {};
      rethrow;
    }
  }

  Future<List<Map<String, dynamic>>> _list(
    List<String> path,
    Map<String, String> query,
  ) async {
    final data = await _request('GET', path, query: query);
    if (data is List<dynamic> &&
        data.every((entry) => entry is Map<String, dynamic>)) {
      return data.cast<Map<String, dynamic>>();
    }
    throw const IntervalsApiException(_unreadable);
  }

  Future<Map<String, dynamic>> _object(
    String method,
    List<String> path, {
    Map<String, String> query = const {},
    Map<String, dynamic>? body,
    bool allowEmpty = false,
  }) async {
    final data = await _request(method, path, query: query, body: body);
    if (data == null && allowEmpty) return {};
    if (data is Map<String, dynamic>) return data;
    throw IntervalsApiException(method == 'GET' ? _unreadable : _unknownWrite);
  }

  Future<Object?> _request(
    String method,
    List<String> path, {
    Map<String, String> query = const {},
    Map<String, dynamic>? body,
    bool parseResponse = true,
    bool readBinary = false,
  }) async {
    final basePath = _baseUri.pathSegments.where((part) => part.isNotEmpty);
    final uri = _baseUri.replace(
      pathSegments: [
        if (basePath.isEmpty) ...['api', 'v1'] else ...basePath,
        ...path,
      ],
      queryParameters: query,
    );

    for (int attempt = 0; ; attempt++) {
      try {
        return await _send(method, uri, body, parseResponse, readBinary);
      } on IntervalsApiException catch (error) {
        if (method != 'GET' ||
            attempt >= 2 ||
            !_retryableStatuses.contains(error.statusCode)) {
          rethrow;
        }
        final delay =
            error.retryAfter ?? Duration(milliseconds: 400 * (1 << attempt));
        if (delay > const Duration(seconds: 8)) rethrow;
        await Future<void>.delayed(delay);
      }
    }
  }

  Future<Object?> _send(
    String method,
    Uri uri,
    Map<String, dynamic>? body,
    bool parseResponse,
    bool readBinary,
  ) async {
    HttpClientRequest? pending;
    Future<Object?> send() async {
      final request = await _http.openUrl(method, uri);
      pending = request;
      request.followRedirects = false;
      request.headers.set(HttpHeaders.authorizationHeader, _authorization);
      request.headers.set(
        HttpHeaders.acceptHeader,
        readBinary ? 'application/octet-stream' : 'application/json',
      );
      if (body != null) {
        request.headers.contentType = ContentType.json;
        request.add(utf8.encode(jsonEncode(body)));
      }
      final response = await request.close();
      final status = response.statusCode;
      if (status < 200 || status >= 300) {
        final retryAfter = _retryDelay(response.headers.value('retry-after'));
        // Cancel the response without collecting potentially sensitive content.
        await response.listen(null).cancel();
        throw IntervalsApiException(
          _statusMessage(status, method),
          statusCode: status,
          retryAfter: retryAfter,
        );
      }
      if (!parseResponse) {
        await response.drain<void>();
        return null;
      }
      if (readBinary) {
        final bytes = BytesBuilder(copy: false);
        await for (final part in response.timeout(_requestTimeout)) {
          if (bytes.length + part.length > maxActivityFileBytes) {
            throw const IntervalsApiException('原始活动文件超过读取上限。');
          }
          bytes.add(part);
        }
        return bytes.takeBytes();
      }
      final payload = await response
          .timeout(_requestTimeout)
          .transform(utf8.decoder)
          .join();
      return payload.trim().isEmpty ? null : jsonDecode(payload);
    }

    try {
      return await send().timeout(_requestTimeout);
    } on TimeoutException {
      pending?.abort();
      throw IntervalsApiException(
        method == 'GET'
            ? 'Intervals.icu 请求超时，请重试。'
            : 'Intervals.icu 未及时确认写入。请先刷新记录，确认结果后再重试。',
      );
    } on IOException {
      throw IntervalsApiException(
        method == 'GET'
            ? '无法连接 Intervals.icu，请检查网络后重试。'
            : '与 Intervals.icu 的连接中断。请先刷新记录，确认写入结果。',
      );
    } on FormatException {
      throw IntervalsApiException(
        method == 'GET' ? _unreadable : _unknownWrite,
      );
    }
  }

  static String _eventId(String value) {
    final id = int.tryParse(value);
    if (id == null || id <= 0) {
      throw const IntervalsApiException('此日历事件没有有效的 Intervals.icu ID。');
    }
    return '$id';
  }

  static String _statusMessage(int status, String method) => switch (status) {
    400 || 422 => 'Intervals.icu 无法接受本次修改，请检查输入。',
    401 => 'Intervals.icu API Key 无效，请在设置中检查。',
    403 => 'Intervals.icu 拒绝访问，请检查运动员 ID 和操作权限。',
    404 => 'Intervals.icu 找不到此记录或运动员。',
    409 => 'Intervals.icu 中的记录已有变更，请先刷新。',
    429 => 'Intervals.icu 请求频率受限，请稍后重试。',
    >= 500 => method == 'GET' ? 'Intervals.icu 服务暂不可用，请稍后重试。' : _unknownWrite,
    _ => 'Intervals.icu 请求失败（HTTP $status）。',
  };

  static Duration? _retryDelay(String? value) {
    if (value == null) return null;
    final seconds = int.tryParse(value);
    if (seconds != null && seconds >= 0) return Duration(seconds: seconds);
    try {
      final delay = HttpDate.parse(value).difference(DateTime.now());
      return delay.isNegative ? Duration.zero : delay;
    } on HttpException {
      return null;
    }
  }

  void close() => _http.close(force: true);

  static const _activityListFields =
      'id,name,type,start_date_local,start_date,moving_time,elapsed_time,'
      'distance,icu_distance,icu_training_load,calories,total_elevation_gain,'
      'icu_joules,average_heartrate,'
      'icu_average_watts,average_speed,pace,decoupling,icu_rpe,feel,tags,'
      'description,icu_zone_times,icu_hr_zone_times,pace_zone_times,'
      'icu_ctl,icu_atl,analyzed,source,paired_event_id';
}
