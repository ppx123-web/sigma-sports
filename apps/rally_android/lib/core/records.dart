import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:sports_sigma_app/training.dart';

import 'core.dart';

part 'workout_media.dart';

/// Only completed workouts contribute to totals. A clip or report is evidence,
/// never an additional workout. Keys distinguish device entries and ICU IDs.
class TrainingLog extends ChangeNotifier {
  TrainingLog(this.directory);
  final Directory directory;
  final Map<String, ActivitySummary> entries = {};
  final Map<String, WellnessEntry> body = {};
  int skipped = 0;
  final _albums = <String, WorkoutAlbum>{};
  Directory get mediaRoot => Directory('${directory.path}/media');

  // A manual record survives account changes. Remote IDs only identify a
  // workout within its own athlete account, regardless of sync or title edits.
  WorkoutAlbum album(ActivitySummary a, String? athlete) {
    final scope = local(a) ? 'device' : 'icu:$athlete';
    if (!local(a) && (athlete == null || athlete.isEmpty)) {
      throw const Problem('请先连接训练账户');
    }
    final key = base64Url.encode(utf8.encode(jsonEncode([scope, a.id])));
    return _albums.putIfAbsent(
      key,
      () => WorkoutAlbum._(Directory('${mediaRoot.path}/$key')),
    );
  }

  @override
  void dispose() {
    for (final album in _albums.values) {
      album.dispose();
    }
    super.dispose();
  }

  Directory sportDir(SportType type) =>
      Directory('${directory.path}/${type.name}');
  File _file(ActivitySummary a) =>
      File('${sportDir(a.sport).path}/sessions/${a.id}.json');
  File _body(String date) => File('${directory.path}/wellness/$date.json');

  Future<void> load() async {
    Future<void> read(
      Directory folder,
      void Function(Json row, File file) add,
    ) async {
      if (!await folder.exists()) return;
      await for (final file in folder.list(followLinks: false)) {
        if (file is! File || !file.path.endsWith('.json')) continue;
        try {
          add(jsonDecode(await file.readAsString()), file);
        } catch (_) {
          skipped++;
        }
      }
    }

    if (await mediaRoot.exists()) {
      await for (final folder in mediaRoot.list(followLinks: false)) {
        if (folder is! Directory) continue;
        final key = folder.uri.pathSegments.reversed.firstWhere(
          (s) => s.isNotEmpty,
        );
        final album = _albums.putIfAbsent(key, () => WorkoutAlbum._(folder));
        try {
          await album._load();
        } catch (_) {
          album.unreadable = true;
          skipped++;
        }
      }
    }
    for (final type in SportType.values) {
      await read(Directory('${sportDir(type).path}/sessions'), (row, f) {
        final a = ActivitySummary.fromJson(row);
        if (!local(a) ||
            _file(a).path != f.path ||
            DateTime.tryParse(a.date) == null) {
          throw const FormatException();
        }
        entries[a.id] = a;
      });
    }
    await read(Directory('${directory.path}/wellness'), (row, f) {
      final b = WellnessEntry.fromJson(row);
      if (_body(b.date).path != f.path || DateTime.tryParse(b.date) == null) {
        throw const FormatException();
      }
      body[b.date] = b;
    });
    notifyListeners();
  }

  static bool local(ActivitySummary a) =>
      RegExp(r'^manual[0-9]+$').hasMatch(a.id);
  static Future<void> write(File file, Json value) async {
    await file.parent.create(recursive: true);
    final tmp = File('${file.path}.part');
    await tmp.writeAsString(jsonEncode(value), flush: true);
    await tmp.rename(file.path);
  }

  Future<void> save(ActivitySummary a) async {
    if (!local(a)) throw ArgumentError('仅能在本机编辑手动记录');
    await write(_file(a), a.toJson()..remove('intervals_url'));
    entries[a.id] = a;
    notifyListeners();
  }

  Future<void> remove(ActivitySummary a) async {
    if (!local(a)) throw ArgumentError('仅能移除本机手动记录');
    final attached = album(a, null);
    if (attached.unreadable || attached.busy) {
      throw const Problem('附件正在使用或无法读取');
    }
    await _file(a).delete();
    entries.remove(a.id);
    notifyListeners();
    await attached._clear();
  }

  Future<void> saveBody(WellnessEntry b) async {
    if (!RegExp(r'^\d{4}-\d\d-\d\d$').hasMatch(b.date)) {
      throw const FormatException();
    }
    await write(_body(b.date), b.toJson());
    body[b.date] = b;
    notifyListeners();
  }

  List<ActivitySummary> activities(Iterable<WeekSummary> weeks) {
    final all = {...entries};
    for (final w in weeks.where((w) => !w.isPlaceholder)) {
      for (final a in w.days.expand((d) => d.activities)) {
        all['icu:${a.id}'] = a;
      }
    }
    return all.values.toList()..sort((a, b) {
      final order = b.date.compareTo(a.date);
      return order != 0 ? order : b.id.compareTo(a.id);
    });
  }

  WellnessEntry wellness(String date, Iterable<WeekSummary> weeks) {
    final remote = weeks
        .expand((w) => w.days)
        .where((d) => d.date == date)
        .firstOrNull
        ?.wellness;
    final manual = body[date];
    return WellnessEntry(
      date: date,
      weightKg: manual?.weightKg ?? remote?.weightKg,
      hrvMs: manual?.hrvMs ?? remote?.hrvMs,
      restingHr: manual?.restingHr ?? remote?.restingHr,
      sleepHours: manual?.sleepHours ?? remote?.sleepHours,
    );
  }
}

class Totals {
  Totals(this.activities);
  final List<ActivitySummary> activities;
  int get count => activities.length;
  int get seconds => activities.fold(0, (n, a) => n + a.durationSeconds);
  double get distance => activities.fold(0, (n, a) => n + a.distanceKm);
  int get loadCount => activities.where((a) => a.hasTrainingLoad).length;
  int get calorieCount =>
      activities.where((a) => a.caloriesKcal != null).length;
  int? get load => loadCount == 0
      ? null
      : activities
            .where((a) => a.hasTrainingLoad)
            .fold<int>(0, (n, a) => n + a.trainingLoad);
  int? get kcal => calorieCount == 0
      ? null
      : activities.fold<int>(0, (n, a) => n + (a.caloriesKcal ?? 0));
  Totals between(DateTime from, DateTime until) {
    final first = isoDay(from), last = isoDay(until);
    return Totals(
      activities
          .where(
            (a) => a.date.compareTo(first) >= 0 && a.date.compareTo(last) < 0,
          )
          .toList(),
    );
  }

  Totals week(DateTime monday) =>
      between(monday, monday.add(const Duration(days: 7)));
  Totals day(DateTime d) => between(d, d.add(const Duration(days: 1)));
  Totals sport(SportType type) =>
      Totals(activities.where((a) => a.sport == type).toList());
}

String compactDuration(int sec) {
  final hours = sec ~/ 3600, mins = sec % 3600 ~/ 60;
  return hours > 0 ? '${hours}h ${mins}m' : '${mins}m';
}

String shortDate(DateTime d) =>
    '${d.month}.${d.day.toString().padLeft(2, "0")}';
String metric(num? n) =>
    n == null ? '—' : SigmaFormatters.wholeMetric(n, '').trim();
String dateRange(DateTime monday) =>
    '${shortDate(monday)} – ${shortDate(monday.add(const Duration(days: 6)))}';
