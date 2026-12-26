import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rally_review/core/core.dart';
import 'package:rally_review/core/records.dart';
import 'package:rally_review/weekly/studio.dart';
import 'package:rally_review/weekly/storyboard.dart';
import 'package:sports_sigma_app/training.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late Directory sandbox;
  late TrainingLog log;
  final local = ActivitySummary.fromJson({
    'id': 'manual11',
    'date': '2026-12-26',
    'sport': 'badminton',
    'title': '训练',
    'training_load': 53,
    'duration_seconds': 3600,
    'calories_kcal': 420,
  });
  final remote = ActivitySummary.fromJson({...local.toJson(), 'id': 'icu/abc'});
  const review = {'id': 'phone13', 'status': 'done', 'duration': 8.4};
  setUp(() async {
    sandbox = await Directory.systemTemp.createTemp('sports_album');
    log = TrainingLog(Directory('${sandbox.path}/files/sports'));
    await log.save(local);
    final folder = await Directory('${sandbox.path}/files/phone13').create();
    await File('${folder.path}/video.mp4').writeAsString('original review');
    await File('${folder.path}/cover.jpg').writeAsString('original cover');
  });
  tearDown(() async {
    messenger.setMockMethodCallHandler(device, null);
    log.dispose();
    await sandbox.delete(recursive: true);
  });

  void picker({bool incomplete = false}) {
    messenger.setMockMethodCallHandler(device, (call) async {
      expect(call.method, 'mediaPick');
      final dir = await Directory(
        '${sandbox.path}/cache/album-${call.arguments["id"]}',
      ).create(recursive: true);
      for (final n in ['m0', 'm0.jpg', 'm1', if (!incomplete) 'm1.jpg']) {
        await File('${dir.path}/$n').writeAsString('media-$n');
      }
      return jsonEncode({
        'directory': dir.path,
        'items': [
          {'n': 0, 'video': false, 'duration': 0, 'start': 0},
          {'n': 1, 'video': true, 'duration': 4020, 'start': 900},
        ],
      });
    });
  }

  test(
    'local photo, video, linked review survive restart without extra workouts',
    () async {
      picker();
      final album = log.album(local, null);
      await album.pick();
      await album.link(review);
      await album.link(review);
      expect(album.items.length, 3);
      final restored = TrainingLog(log.directory);
      addTearDown(restored.dispose);
      await restored.load();
      final same = restored.album(local, 'otherAccount');
      expect(same.items.map((m) => m.kind), ['照片', '视频', '羽球复盘']);
      final totals = Totals(restored.activities([]));
      expect([totals.count, totals.load, totals.kcal], [1, 53, 420]);
      expect(await same.items[0].file.readAsString(), 'media-m0');
      expect(await same.items[1].thumbnail.readAsString(), 'media-m1.jpg');
      expect(await same.items[2].file.readAsString(), 'original review');
      await same.remove(same.items.last);
      expect(
        await File('${sandbox.path}/files/phone13/video.mp4').exists(),
        isTrue,
      );
      await restored.remove(local);
      expect(await same.folder.exists(), isFalse);
      expect(
        await File('${sandbox.path}/files/phone13/cover.jpg').exists(),
        isTrue,
      );
    },
  );

  test(
    'remote IDs are scoped to the account and local workouts remain separate',
    () async {
      picker();
      final album = log.album(remote, 'a');
      await album.pick();
      expect(log.album(remote, 'b').items, isEmpty);
      expect(log.album(local, 'a').items, isEmpty);
      expect(() => log.album(remote, null), throwsA(isA<Problem>()));
      final restored = TrainingLog(log.directory);
      addTearDown(restored.dispose);
      await restored.load();
      final renamed = ActivitySummary.fromJson({
        ...remote.toJson(),
        'date': '2026-12-25',
        'title': '新标题',
      });
      expect(restored.album(renamed, 'a').items.length, 2);
      expect(restored.album(renamed, 'b').items, isEmpty);
    },
  );

  test(
    'failed and cancelled imports leave existing attachments intact',
    () async {
      picker(incomplete: true);
      final album = log.album(local, null);
      await album.link(review);
      await expectLater(album.pick(), throwsA(isA<FileSystemException>()));
      expect(album.busy, isFalse);
      expect(album.items.single.reviewId, 'phone13');
      expect(album.folder.listSync().length, 1);
      messenger.setMockMethodCallHandler(device, (_) async => null);
      await album.pick();
      expect(album.items.single.reviewId, 'phone13');
      await expectLater(
        album.link({...review, 'id': '../bad'}),
        throwsA(isA<Problem>()),
      );
    },
  );

  test(
    'the week draft owns its copy and agent input has no paths or record IDs',
    () async {
      picker();
      final album = log.album(local, null);
      await album.pick();
      await album.link(review);
      final draft = Directory('${sandbox.path}/draft');
      final scenes = await stageAttachments(draft, album.items, 2);
      expect(scenes.map((j) => j['n']), [2, 3, 4]);
      expect(scenes.map((j) => j['video']), [false, true, true]);
      expect(scenes.last['duration'], 8400);
      final request = jsonEncode(brief(Totals([local]), scenes));
      expect(request, isNot(contains('phone13')));
      expect(request, isNot(contains(sandbox.path)));
      await album.remove(album.items.first);
      expect(await File('${draft.path}/m2').readAsString(), 'media-m0');
      await draft.delete(recursive: true);
      expect(await album.items.first.file.exists(), isTrue);
    },
  );
}
