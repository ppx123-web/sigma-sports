import 'dart:io';
import 'dart:typed_data';

import 'package:fit_sdk/fit_sdk.dart' as fit;

import '../models/activity.dart';
import 'intervals_client.dart';

/// FIT protocol timestamps are seconds from 1989-12-31 00:00:00 UTC.
const _fitEpochUnixSeconds = 631065600;

Future<FitActivitySplits?> decodeOriginalFit(
  ({Uint8List bytes, DateTime? activityStart}) input,
) async {
  try {
    final data = await _fitBytes(input.bytes);
    if (data == null) return null;

    final sessions = <fit.Mesg>[];
    final laps = <fit.Mesg>[];
    final timerEvents = <fit.Mesg>[];
    final decoder = fit.Decode()
      ..onMesg = (message) {
        switch (message.num) {
          case fit.MesgNum.session:
            sessions.add(message);
          case fit.MesgNum.lap:
            laps.add(message);
          case fit.MesgNum.event:
            if (_integer(message, fit.EventMesg.fieldEvent) ==
                fit.Event.timer) {
              timerEvents.add(message);
            }
        }
      };
    decoder.read(data);
    final session = _selectSession(sessions, input.activityStart);
    if (sessions.length > 1 && session == null) return null;

    final sessionStart = _integer(session, fit.SessionMesg.fieldStartTime);
    final sessionEnd = _integer(session, fit.SessionMesg.fieldTimestamp);
    if (sessions.length > 1) {
      final first = _integer(session, fit.SessionMesg.fieldFirstLapIndex);
      final count = _integer(session, fit.SessionMesg.fieldNumLaps);
      laps.retainWhere((lap) {
        final index = _integer(lap, fit.LapMesg.fieldMessageIndex);
        if (first != null && count != null && index != null) {
          final lapIndex = index & 0x0fff;
          return lapIndex >= first && lapIndex < first + count;
        }
        final start = _integer(lap, fit.LapMesg.fieldStartTime);
        return start != null &&
            sessionStart != null &&
            sessionEnd != null &&
            start >= sessionStart &&
            start < sessionEnd;
      });
    }
    if (laps.isEmpty) return null;

    final origin =
        sessionStart ?? _integer(laps.first, fit.LapMesg.fieldStartTime);
    final pauses = origin == null
        ? const <FitTimerPause>[]
        : _timerPauses(timerEvents, origin, sessionEnd, session);
    final intervals = <ActivityInterval>[];
    var pauseIndex = 0;
    for (final lap in laps) {
      final timer = _number(lap, fit.LapMesg.fieldTotalTimerTime);
      final elapsed = _number(lap, fit.LapMesg.fieldTotalElapsedTime);
      final distance = _number(lap, fit.LapMesg.fieldTotalDistance);
      final absoluteStart = _integer(lap, fit.LapMesg.fieldStartTime);
      final absoluteEnd = _integer(lap, fit.LapMesg.fieldTimestamp);
      final start = origin == null || absoluteStart == null
          ? null
          : absoluteStart - origin;
      final end = origin == null || absoluteEnd == null
          ? null
          : absoluteEnd - origin;
      int? pauseBefore;
      if (start != null && end != null) {
        // Lap and timer events are stamped at whole seconds and can differ
        // slightly at the same button press.
        while (pauseIndex < pauses.length &&
            pauses[pauseIndex].endSeconds < start - 2) {
          pauseIndex++;
        }
        if (pauseIndex < pauses.length) {
          final pause = pauses[pauseIndex];
          if (pause.startSeconds <= start + 2 && pause.endSeconds < end) {
            pauseBefore = pause.endSeconds - pause.startSeconds;
            pauseIndex++;
          }
        }
      }
      final intensity = _integer(lap, fit.LapMesg.fieldIntensity);
      final trigger = _integer(lap, fit.LapMesg.fieldLapTrigger);
      final pace =
          timer != null && timer > 0 && distance != null && distance > 0
          ? (timer * 1000 / distance).round()
          : null;
      intervals.add(
        ActivityInterval(
          index: intervals.length + 1,
          label: switch (intensity) {
            fit.Intensity.warmup => '热身圈',
            fit.Intensity.cooldown => '冷身圈',
            fit.Intensity.rest || fit.Intensity.recovery => '恢复圈',
            fit.Intensity.interval => '间歇圈',
            _ => trigger == fit.LapTrigger.manual ? '手动圈' : '计时圈',
          },
          durationSeconds: timer?.round() ?? 0,
          zone: null,
          distanceMeters: distance,
          sourceType: switch (intensity) {
            fit.Intensity.active => 'active',
            fit.Intensity.rest => 'rest',
            fit.Intensity.warmup => 'warmup',
            fit.Intensity.cooldown => 'cooldown',
            fit.Intensity.recovery => 'recovery',
            fit.Intensity.interval => 'interval',
            _ => null,
          },
          startElapsedSeconds: start,
          endElapsedSeconds: end,
          timerSeconds: timer,
          elapsedSeconds: elapsed,
          pauseBeforeSeconds: pauseBefore,
          lapTrigger: switch (trigger) {
            fit.LapTrigger.manual => 'manual',
            fit.LapTrigger.time => 'time',
            fit.LapTrigger.distance => 'distance',
            fit.LapTrigger.sessionEnd => 'session_end',
            _ => null,
          },
          workoutStepIndex: _integer(lap, fit.LapMesg.fieldWktStepIndex),
          avgPowerW: _integer(lap, fit.LapMesg.fieldAvgPower),
          avgHr: _integer(lap, fit.LapMesg.fieldAvgHeartRate),
          maxHr: _integer(lap, fit.LapMesg.fieldMaxHeartRate),
          avgPaceSecPerKm: pace,
          avgCadence: _integer(lap, fit.LapMesg.fieldAvgCadence),
        ),
      );
    }
    if (!intervals.any((lap) => lap.timerSeconds != null)) return null;
    return FitActivitySplits(
      laps: intervals,
      pauses: pauses,
      elapsedSeconds: _number(session, fit.SessionMesg.fieldTotalElapsedTime),
      timerSeconds: _number(session, fit.SessionMesg.fieldTotalTimerTime),
    );
  } catch (_) {
    // Missing or malformed originals leave the Intervals.icu splits usable.
    return null;
  }
}

Future<Uint8List?> _fitBytes(Uint8List bytes) async {
  if (bytes.length > IntervalsClient.maxActivityFileBytes) return null;
  if (bytes.length >= 2 && bytes[0] == 0x1f && bytes[1] == 0x8b) {
    final decoded = BytesBuilder(copy: false);
    final chunks = Stream.fromIterable([
      for (var start = 0; start < bytes.length; start += 16384)
        Uint8List.sublistView(
          bytes,
          start,
          (start + 16384).clamp(0, bytes.length),
        ),
    ]);
    await for (final chunk in gzip.decoder.bind(chunks)) {
      if (decoded.length + chunk.length >
          IntervalsClient.maxActivityFileBytes) {
        return null;
      }
      decoded.add(chunk);
    }
    bytes = decoded.takeBytes();
  }
  if (bytes.length < 14 ||
      bytes[8] != 46 ||
      bytes[9] != 70 ||
      bytes[10] != 73 ||
      bytes[11] != 84) {
    return null;
  }
  final headerSize = bytes.first;
  final dataSize = ByteData.sublistView(bytes).getUint32(4, Endian.little);
  return headerSize >= 12 && headerSize + dataSize + 2 == bytes.length
      ? bytes
      : null;
}

fit.Mesg? _selectSession(List<fit.Mesg> sessions, DateTime? activityStart) {
  if (sessions.length <= 1) return sessions.firstOrNull;
  if (activityStart == null) return null;
  final start =
      activityStart.millisecondsSinceEpoch ~/ 1000 - _fitEpochUnixSeconds;
  final matches = sessions.where((session) {
    final time = _integer(session, fit.SessionMesg.fieldStartTime);
    return time != null && (time - start).abs() <= 2;
  }).toList();
  return matches.length == 1 ? matches.single : null;
}

List<FitTimerPause> _timerPauses(
  List<fit.Mesg> events,
  int origin,
  int? sessionEnd,
  fit.Mesg? session,
) {
  final group = _integer(session, fit.SessionMesg.fieldEventGroup);
  final result = <FitTimerPause>[];
  var running = false;
  int? stoppedAt;
  for (final event in events) {
    final timestamp = _integer(event, fit.EventMesg.fieldTimestamp);
    final eventGroup = _integer(event, fit.EventMesg.fieldEventGroup);
    if (timestamp == null ||
        timestamp < origin ||
        (sessionEnd != null && timestamp > sessionEnd + 2) ||
        (group != null && eventGroup != null && group != eventGroup)) {
      continue;
    }
    final time = timestamp - origin;
    switch (_integer(event, fit.EventMesg.fieldEventType)) {
      case fit.EventType.start:
        if (stoppedAt != null && time > stoppedAt) {
          result.add((startSeconds: stoppedAt, endSeconds: time));
        }
        stoppedAt = null;
        running = true;
      case fit.EventType.stop ||
          fit.EventType.stopAll ||
          fit.EventType.stopDisable ||
          fit.EventType.stopDisableAll:
        if (running) stoppedAt = time;
        running = false;
    }
  }
  return result;
}

double? _number(fit.Mesg? message, int field) {
  final value = message?.getFieldValue(field);
  return value is num && value.isFinite && value >= 0 ? value.toDouble() : null;
}

int? _integer(fit.Mesg? message, int field) => _number(message, field)?.toInt();
