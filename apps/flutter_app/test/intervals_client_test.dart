import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sports_sigma_app/src/models/activity.dart';
import 'package:sports_sigma_app/src/models/calendar_event.dart';
import 'package:sports_sigma_app/src/models/enums.dart';
import 'package:sports_sigma_app/src/models/wellness.dart';
import 'package:sports_sigma_app/src/services/intervals_client.dart';
import 'package:sports_sigma_app/src/services/intervals_models.dart';

void main() {
  test(
    'uses official resource paths, methods, and Basic authentication',
    () async {
      final requests =
          <({String method, Uri uri, String? auth, String body})>[];
      final server = await _serve((request, body) {
        requests.add((
          method: request.method,
          uri: request.uri,
          auth: request.headers.value(HttpHeaders.authorizationHeader),
          body: body,
        ));
        final response = request.response;
        if (request.uri.path.endsWith('/file')) {
          expect(
            request.headers.value(HttpHeaders.acceptHeader),
            'application/octet-stream',
          );
          response.add([0x0e, 0x10, 0xab, 0x00]);
        } else if (request.method == 'DELETE') {
          response.statusCode = HttpStatus.noContent;
        } else if (request.method == 'GET' &&
            request.uri.path.endsWith('/activities')) {
          _json(response, [
            {'id': 'i42'},
          ]);
        } else {
          _json(response, {'id': 42});
        }
      });
      final client = _client(server);

      await client.activities('2026-12-01', '2026-12-07');
      await client.activity('i42');
      await client.updateActivity('i42', {'description': '训练笔记'});
      await client.upsertWellness('2026-12-07', {'sleepSecs': 27000});
      await client.createEvent({'name': 'Ride'});
      await client.updateEvent('42', {'name': 'Plan'});
      await client.deleteEvent('42');
      expect(await client.originalActivityFile('i42'), [
        0x0e,
        0x10,
        0xab,
        0x00,
      ]);

      expect(
        requests.map((request) => '${request.method} ${request.uri.path}'),
        [
          'GET /api/v1/athlete/i42/activities',
          'GET /api/v1/activity/i42',
          'PUT /api/v1/activity/i42',
          'PUT /api/v1/athlete/i42/wellness/2026-12-07',
          'POST /api/v1/athlete/i42/events',
          'PUT /api/v1/athlete/i42/events/42',
          'DELETE /api/v1/athlete/i42/events/42',
          'GET /api/v1/activity/i42/file',
        ],
      );
      expect(
        requests[0].uri.queryParameters['newest'],
        '2026-12-07T23:59:59.999',
      );
      expect(
        requests[0].uri.queryParameters['fields']?.split(','),
        containsAll(['calories', 'total_elevation_gain', 'icu_joules']),
      );
      expect(requests[1].uri.queryParameters['intervals'], 'true');
      expect(jsonDecode(requests[2].body), {'description': '训练笔记'});
      expect(requests[4].uri.queryParameters['upsertOnUid'], 'false');
      expect(requests[6].uri.queryParameters['others'], 'false');
      expect(requests.map((request) => request.auth).toSet(), {
        'Basic ${base64Encode(utf8.encode('API_KEY:fixture-key'))}',
      });
    },
  );

  test(
    'retries a rate-limited read and does not retry a failed write',
    () async {
      var reads = 0;
      var writes = 0;
      final server = await _serve((request, _) {
        final response = request.response;
        if (request.method == 'GET' && ++reads > 1) {
          _json(response, {'id': 'i42'});
          return;
        }
        if (request.method == 'GET') {
          response.statusCode = HttpStatus.tooManyRequests;
        } else {
          writes++;
          response.statusCode = HttpStatus.serviceUnavailable;
        }
        response.headers.set('Retry-After', '0');
        _json(response, {'error': 'sensitive upstream contents'});
      });
      final client = _client(server);

      expect((await client.athlete())['id'], 'i42');
      expect(reads, 2);
      await expectLater(
        client.createEvent({'name': 'Ride'}),
        throwsA(
          isA<IntervalsApiException>()
              .having((ex) => ex.statusCode, 'statusCode', 503)
              .having(
                (ex) => ex.toString(),
                'safe message',
                isNot(contains('sensitive')),
              ),
        ),
      );
      expect(writes, 1);
    },
  );

  test('maps athlete activity, zones, intervals, streams and wellness', () {
    final raw = <String, dynamic>{
      'id': 'i42',
      'type': 'GravelRide',
      'start_date_local': '2026-12-07T08:00:00',
      'name': 'Sample Ride',
      'distance': 24000.0,
      'moving_time': 3600,
      'icu_average_watts': 190,
      'icu_training_load': 64,
      'icu_rpe': 3,
      'feel': 1,
      'icu_zone_times': [
        {'id': 'Z1', 'secs': 500},
        {'id': 'Z2', 'secs': 2900},
        {'id': 'SS', 'secs': 130},
      ],
      'icu_hr_zone_times': [150, 1900, 1550],
      'icu_intervals': [
        {
          'type': 'WORK',
          'group_id': 'short-repeats',
          'moving_time': 44,
          'start_time': 998,
          'end_time': 1042,
          'distance': 193.74,
          'average_speed': 4.40318,
          'average_watts': 230,
          'average_heartrate': 134,
          'max_heartrate': 158,
          'zone': 3,
        },
        {
          'type': 'RECOVERY',
          'moving_time': 1,
          'distance': 0,
          'average_speed': 4.46,
        },
      ],
    };
    final detail = IntervalsModels.activityDetail(raw, [
      {
        'type': 'time',
        'data': [0, 1, 2],
      },
      {
        'type': 'watts',
        'data': [0, 187, 193],
      },
      {
        'type': 'velocity_smooth',
        'data': [0, 4.0, 5.0],
      },
    ]);

    expect(detail.summary.sport, SportType.cycling);
    expect(detail.summary.distanceKm, 24);
    expect(detail.summary.primaryZone, IntensityZone.z2);
    expect(detail.summary.feel, 5);
    final work = detail.intervals.first;
    expect(work.sourceType, 'WORK');
    expect(work.sourceGroup, 'short-repeats');
    expect(work.durationSeconds, 44);
    expect(work.startElapsedSeconds, 998);
    expect(work.endElapsedSeconds, 1042);
    expect(work.distanceMeters, 193.74);
    expect(work.avgPaceSecPerKm, 227);
    expect(work.avgPowerW, 230);
    expect(work.avgHr, 134);
    expect(work.maxHr, 158);
    expect(detail.intervals.last.sourceType, 'RECOVERY');
    expect(detail.intervals.last.avgPaceSecPerKm, isNull);
    expect(detail.powerZones, {IntensityZone.z1: 500, IntensityZone.z2: 2900});
    expect(detail.hrZones[IntensityZone.z3], 1550);
    expect(detail.streams.map((point) => point.powerW), [0, 187, 193]);
    expect(detail.streams.map((point) => point.paceSecPerKm), [null, 250, 200]);
    expect(
      IntervalsModels.activityPatch(
        const ActivityUpdatePatch(feel: 5, notes: ''),
      ),
      {'feel': 1, 'description': ''},
    );
    final wellness = IntervalsModels.wellness({
      'id': '2026-12-07',
      'restingHR': 47,
      'weight': 67.3,
      'sleepSecs': 27720,
    });
    expect(wellness.sleepHours, 7.7);
    expect(
      IntervalsModels.wellnessPatch(
        const WellnessEntry(date: '2026-12-07', sleepHours: 7.7, notes: ''),
      ),
      {'sleepSecs': 27720, 'comments': ''},
    );
  });

  test('writes a native workout step and preserves existing race priority', () {
    const newRun = CalendarEvent(
      id: '',
      date: '2026-12-07',
      type: CalendarEventType.plannedWorkout,
      title: 'Easy run',
      sport: SportType.running,
      plannedDurationSeconds: 1800,
      plannedLoad: 28,
    );
    expect(IntervalsModels.eventPayload(newRun), {
      'start_date_local': '2026-12-07T00:00:00',
      'category': 'WORKOUT',
      'type': 'Run',
      'name': 'Easy run',
      'description': '- 30m Z2 Pace',
      'moving_time': 1800,
      'icu_training_load': 28,
    });

    final race = <String, dynamic>{
      'id': 42,
      'name': 'A race',
      'type': 'TrailRun',
      'category': 'RACE_A',
      'start_date_local': '2026-12-07T00:00:00',
      'end_date_local': '2026-12-08T00:00:00',
    };
    final moved = IntervalsModels.event(race).copyWith(date: '2026-12-09');
    expect(IntervalsModels.eventPayload(moved, previous: race), {
      'start_date_local': '2026-12-09T00:00:00',
      'end_date_local': '2026-12-10T00:00:00',
    });
  });

  test(
    'compares actual durations and converts race distances to per-km pace',
    () {
      final curves = IntervalsModels.capabilityCurves(
        power: {
          'list': [
            {
              'id': '42d',
              'secs': [5, 60],
              'values': [789, 319],
            },
          ],
        },
        heartRate: {},
        pace: {
          'list': [
            {
              'id': '42d',
              'distance': [1000, 5000],
              'values': [242, 1310],
            },
          ],
        },
      );
      expect(curves[42]!.powerCurve.map((point) => point.value), [789, 319]);
      expect(curves[42]!.paceCurve.map((point) => point.value), [242, 262]);
      expect(curves[365]!.powerCurve, isEmpty);
    },
  );
}

Future<HttpServer> _serve(
  void Function(HttpRequest request, String body) respond,
) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  addTearDown(() => server.close(force: true));
  server.listen((request) async {
    respond(request, await utf8.decoder.bind(request).join());
    await request.response.close();
  });
  return server;
}

IntervalsClient _client(HttpServer server) {
  final client = IntervalsClient(
    apiKey: 'fixture-key',
    athleteId: 'i42',
    baseUri: Uri(
      scheme: 'http',
      host: server.address.address,
      port: server.port,
    ),
  );
  addTearDown(client.close);
  return client;
}

void _json(HttpResponse response, Object value) {
  response.headers.contentType = ContentType.json;
  response.add(utf8.encode(jsonEncode(value)));
}
