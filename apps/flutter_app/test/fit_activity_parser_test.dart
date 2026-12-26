import 'dart:io';
import 'dart:typed_data';

import 'package:fit_sdk/fit_sdk.dart' as fit;
import 'package:flutter_test/flutter_test.dart';
import 'package:sports_sigma_app/src/models/activity.dart';
import 'package:sports_sigma_app/src/services/fit_activity_parser.dart';

void main() {
  test(
    'keeps recorded lap time and distance separate from timer pauses',
    () async {
      final data = await decodeOriginalFit((
        bytes: _workout(),
        activityStart: null,
      ));
      expect(data, isNotNull);
      expect(data!.laps, hasLength(2));
      expect(data.elapsedSeconds, 140);
      expect(data.timerSeconds, 90.329);
      expect(data.pauses, [(startSeconds: 44, endSeconds: 94)]);
      expect(data.laps.last.timerSeconds, 46.329);
      expect(data.laps.last.elapsedSeconds, 96);
      expect(data.laps.last.distanceMeters, 200);
      expect(data.laps.last.avgPaceSecPerKm, 232);
      expect(data.laps.last.pauseBeforeSeconds, 50);
      expect(data.laps.last.lapTrigger, 'manual');
      expect(data.laps.last.avgHr, 151);
      expect(data.laps.last.zone, isNull);

      final cached = FitActivitySplits.fromJson(data.toJson());
      expect(cached.toJson(), data.toJson());
    },
  );

  test(
    'accepts a gzip export and rejects truncated or unrelated files',
    () async {
      final bytes = _workout();
      final compressed = Uint8List.fromList(gzip.encode(bytes));
      expect(
        (await decodeOriginalFit((bytes: compressed, activityStart: null)))
            ?.laps,
        hasLength(2),
      );
      expect(
        await decodeOriginalFit((
          bytes: Uint8List.sublistView(bytes, 0, bytes.length - 1),
          activityStart: null,
        )),
        isNull,
      );
      expect(
        await decodeOriginalFit((bytes: Uint8List(30), activityStart: null)),
        isNull,
      );
    },
  );
}

Uint8List _workout() {
  const origin = 1100000000;
  final encoder = fit.Encode()..open();
  void add(fit.Mesg message, Map<int, num> fields) {
    fields.forEach((field, value) => message.setFieldValue(field, value));
    final definition = fit.MesgDefinition.fromMesg(message);
    encoder.writeMesgDefinition(definition);
    encoder.writeMesg(message, definition);
  }

  void event(int time, int kind) => add(fit.EventMesg(), {
    fit.EventMesg.fieldTimestamp: origin + time,
    fit.EventMesg.fieldEvent: fit.Event.timer,
    fit.EventMesg.fieldEventType: kind,
  });
  void lap(int start, int end, double timer) => add(fit.LapMesg(), {
    fit.LapMesg.fieldStartTime: origin + start,
    fit.LapMesg.fieldTimestamp: origin + end,
    fit.LapMesg.fieldTotalElapsedTime: end - start,
    fit.LapMesg.fieldTotalTimerTime: timer,
    fit.LapMesg.fieldTotalDistance: 200,
    fit.LapMesg.fieldLapTrigger: fit.LapTrigger.manual,
    fit.LapMesg.fieldAvgHeartRate: 151,
  });

  add(fit.FileIdMesg(), {fit.FileIdMesg.fieldType: fit.File.activity});
  event(0, fit.EventType.start);
  lap(0, 44, 44);
  event(44, fit.EventType.stop);
  event(94, fit.EventType.start);
  lap(44, 140, 46.329);
  event(140, fit.EventType.stopAll);
  add(fit.SessionMesg(), {
    fit.SessionMesg.fieldStartTime: origin,
    fit.SessionMesg.fieldTimestamp: origin + 140,
    fit.SessionMesg.fieldTotalElapsedTime: 140,
    fit.SessionMesg.fieldTotalTimerTime: 90.329,
  });
  return encoder.close();
}
