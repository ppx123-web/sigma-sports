import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:sqflite/sqflite.dart';

import '../models/audit.dart';

enum IntervalsScope { activities, wellness, events }

/// Athlete-scoped SQLite mirror and local mutation history.
class IntervalsCache {
  IntervalsCache({DatabaseFactory? factory, this._path})
    : _factory = factory ?? databaseFactory;

  final DatabaseFactory _factory;
  final String? _path;
  Future<Database>? _database;

  Future<Database> _open() async {
    final path = _path ?? '${await _factory.getDatabasesPath()}/intervals.db';
    return _factory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 2,
        onConfigure: (database) async {
          await database.rawQuery('PRAGMA journal_mode=WAL');
        },
        onUpgrade: (database, from, to) async {
          if (from < 2) {
            // Refresh old activity projections while retaining offline records.
            await database.update(
              'coverage',
              {'refreshed_at': 0},
              where: 'scope = ?',
              whereArgs: [IntervalsScope.activities.name],
            );
          }
        },
        onCreate: (database, _) async {
          final schema = database.batch();
          schema.execute(
            'CREATE TABLE records (athlete TEXT NOT NULL, scope TEXT NOT NULL, '
            'id TEXT NOT NULL, day TEXT NOT NULL, payload TEXT NOT NULL, '
            'PRIMARY KEY (athlete, scope, id))',
          );
          schema.execute(
            'CREATE INDEX record_days ON records(athlete, scope, day)',
          );
          schema.execute(
            'CREATE TABLE coverage (athlete TEXT NOT NULL, scope TEXT NOT NULL, '
            'day TEXT NOT NULL, refreshed_at INTEGER NOT NULL, '
            'PRIMARY KEY (athlete, scope, day))',
          );
          schema.execute(
            'CREATE TABLE extras (athlete TEXT NOT NULL, scope TEXT NOT NULL, '
            'id TEXT NOT NULL, payload BLOB NOT NULL, refreshed_at INTEGER NOT NULL, '
            'PRIMARY KEY (athlete, scope, id))',
          );
          schema.execute(
            'CREATE TABLE audit (id INTEGER PRIMARY KEY AUTOINCREMENT, '
            'athlete TEXT NOT NULL, at INTEGER NOT NULL, actor TEXT NOT NULL, '
            'action TEXT NOT NULL, target TEXT NOT NULL, status TEXT NOT NULL, '
            'summary TEXT NOT NULL, before_json TEXT, after_json TEXT)',
          );
          schema.execute(
            'CREATE INDEX audit_athlete ON audit(athlete, id DESC)',
          );
          await schema.commit(noResult: true);
        },
      ),
    );
  }

  Future<Database> get _db =>
      _database ??= _open().onError((Object error, StackTrace stack) {
        _database = null;
        Error.throwWithStackTrace(error, stack);
      });

  Future<Map<String, int>> coverage(
    String athlete,
    IntervalsScope scope,
    String start,
    String end,
  ) async {
    final rows = await (await _db).query(
      'coverage',
      columns: ['day', 'refreshed_at'],
      where: 'athlete = ? AND scope = ? AND day BETWEEN ? AND ?',
      whereArgs: [athlete, scope.name, start, end],
    );
    return {
      for (final row in rows) row['day'] as String: row['refreshed_at'] as int,
    };
  }

  Future<Set<String>> coveredDays(
    String athlete,
    String start,
    String end,
  ) async {
    final rows = await (await _db).query(
      'coverage',
      distinct: true,
      columns: ['day'],
      where: 'athlete = ? AND day BETWEEN ? AND ?',
      whereArgs: [athlete, start, end],
    );
    return {for (final row in rows) row['day'] as String};
  }

  Future<List<Map<String, dynamic>>> records(
    String athlete,
    IntervalsScope scope,
    String start,
    String end,
  ) async {
    final rows = await (await _db).query(
      'records',
      columns: ['payload'],
      where: 'athlete = ? AND scope = ? AND day BETWEEN ? AND ?',
      whereArgs: [athlete, scope.name, start, end],
      orderBy: 'day, id',
    );
    return [for (final row in rows) _decode(row['payload'])];
  }

  Future<Map<String, dynamic>?> record(
    String athlete,
    IntervalsScope scope,
    String id,
  ) async {
    final rows = await (await _db).query(
      'records',
      columns: ['payload'],
      where: 'athlete = ? AND scope = ? AND id = ?',
      whereArgs: [athlete, scope.name, id],
    );
    return rows.isEmpty ? null : _decode(rows.single['payload']);
  }

  Future<void> replaceRange(
    String athlete,
    IntervalsScope scope,
    List<String> days,
    List<IntervalsRecord> records,
    DateTime now,
  ) async {
    final db = await _db;
    final scopeName = scope.name;
    await db.transaction((tx) async {
      final batch = tx.batch();
      if (scope == IntervalsScope.activities) {
        final existing = await tx.query(
          'records',
          columns: ['id', 'payload'],
          where: 'athlete = ? AND scope = ? AND day BETWEEN ? AND ?',
          whereArgs: [athlete, scopeName, days.first, days.last],
        );
        final oldPayloads = {
          for (final row in existing) row['id'] as String: row['payload'],
        };
        final changed = <String>{
          for (final record in records)
            if (oldPayloads.remove(record.id) != jsonEncode(record.payload))
              record.id,
          ...oldPayloads.keys,
        };
        for (final id in changed) {
          _deleteActivityExtras(batch, athlete, id);
        }
        if (changed.isNotEmpty) {
          batch.delete(
            'extras',
            where: "athlete = ? AND scope = 'curves'",
            whereArgs: [athlete],
          );
        }
      }
      batch.delete(
        'records',
        where: 'athlete = ? AND scope = ? AND day BETWEEN ? AND ?',
        whereArgs: [athlete, scopeName, days.first, days.last],
      );
      for (final record in records) {
        _putRecord(batch, athlete, scope, record);
      }
      for (final day in days) {
        batch.insert('coverage', {
          'athlete': athlete,
          'scope': scopeName,
          'day': day,
          'refreshed_at': now.millisecondsSinceEpoch,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
      await batch.commit(noResult: true);
    });
  }

  Future<({Object? value, DateTime refreshedAt})?> extra(
    String athlete,
    String scope,
    String id,
  ) async {
    final rows = await (await _db).query(
      'extras',
      columns: ['payload', 'refreshed_at'],
      where: 'athlete = ? AND scope = ? AND id = ?',
      whereArgs: [athlete, scope, id],
    );
    if (rows.isEmpty) return null;
    final row = rows.single;
    return (
      value: jsonDecode(utf8.decode(gzip.decode(row['payload'] as List<int>))),
      refreshedAt: DateTime.fromMillisecondsSinceEpoch(
        row['refreshed_at'] as int,
      ),
    );
  }

  Future<void> putExtra(
    String athlete,
    String scope,
    String id,
    Object? value,
    DateTime now,
  ) async {
    await (await _db).insert('extras', {
      'athlete': athlete,
      'scope': scope,
      'id': id,
      'payload': Uint8List.fromList(
        gzip.encode(utf8.encode(jsonEncode(value))),
      ),
      'refreshed_at': now.millisecondsSinceEpoch,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> recordMutation({
    required String athlete,
    required IntervalsScope scope,
    required String actor,
    required String action,
    required String target,
    required String summary,
    required DateTime now,
    required IntervalsRecord? before,
    required IntervalsRecord? after,
    required bool confirmed,
    Iterable<String> affectedDays = const [],
  }) async {
    final db = await _db;
    final batch = db.batch();
    if (after != null) {
      _putRecord(batch, athlete, scope, after);
    } else if (confirmed && before != null) {
      batch.delete(
        'records',
        where: 'athlete = ? AND scope = ? AND id = ?',
        whereArgs: [athlete, scope.name, before.id],
      );
    }
    if (scope == IntervalsScope.activities) {
      final id = after?.id ?? before?.id;
      if (id != null) _deleteActivityExtras(batch, athlete, id);
    }
    if (!confirmed) {
      for (final date in {...affectedDays, ?before?.day, ?after?.day}) {
        batch.delete(
          'coverage',
          where: 'athlete = ? AND scope = ? AND day = ?',
          whereArgs: [athlete, scope.name, date],
        );
      }
    }
    batch.insert('audit', {
      'athlete': athlete,
      'at': now.millisecondsSinceEpoch,
      'actor': actor,
      'action': action,
      'target': target,
      'status': confirmed ? '已同步至 Intervals.icu' : '已提交 · 待回读',
      'summary': summary,
      'before_json': before == null ? null : jsonEncode(before.payload),
      'after_json': after == null ? null : jsonEncode(after.payload),
    });
    await batch.commit(noResult: true);
  }

  Future<List<AuditLogEntry>> audit(String athlete) async {
    final rows = await (await _db).query(
      'audit',
      where: 'athlete = ?',
      whereArgs: [athlete],
      orderBy: 'id DESC',
      limit: 250,
    );
    return [
      for (final row in rows)
        AuditLogEntry(
          id: 'icu_${row['id']}',
          timestamp: DateTime.fromMillisecondsSinceEpoch(row['at'] as int),
          actor: row['actor'] as String,
          action: row['action'] as String,
          target: row['target'] as String,
          status: row['status'] as String,
          summary: row['summary'] as String,
        ),
    ];
  }

  Future<void> close() async {
    final db = _database;
    _database = null;
    if (db != null) await (await db).close();
  }

  static Map<String, dynamic> _decode(Object? source) =>
      jsonDecode(source as String) as Map<String, dynamic>;

  static void _putRecord(
    Batch batch,
    String athlete,
    IntervalsScope scope,
    IntervalsRecord record,
  ) {
    batch.insert('records', {
      'athlete': athlete,
      'scope': scope.name,
      'id': record.id,
      'day': record.day,
      'payload': jsonEncode(record.payload),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  static void _deleteActivityExtras(Batch batch, String athlete, String id) {
    batch.delete(
      'extras',
      where: "athlete = ? AND scope IN ('activity', 'intervals', 'streams') AND id = ?",
      whereArgs: [athlete, id],
    );
  }
}

class IntervalsRecord {
  const IntervalsRecord(this.id, this.day, this.payload);

  final String id;
  final String day;
  final Map<String, dynamic> payload;
}
