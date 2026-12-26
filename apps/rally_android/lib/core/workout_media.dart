part of 'records.dart';

/// Album paths are derived from validated local IDs, never user filenames.
class WorkoutMedia {
  const WorkoutMedia._(this.album, this.id, this.scene, this.reviewId);
  final WorkoutAlbum album;
  final String id;
  final Json scene;
  final String? reviewId;
  bool get video => scene['video'] == true;
  String get kind => reviewId != null
      ? '羽球复盘'
      : video
      ? '视频'
      : '照片';
  File get file => reviewId == null
      ? File('${album.folder.path}/$id')
      : File('${album.files.path}/$reviewId/video.mp4');
  File get thumbnail => reviewId == null
      ? File('${file.path}.jpg')
      : File('${album.files.path}/$reviewId/cover.jpg');
  Json _json() => {'id': id, 'scene': scene, 'review': ?reviewId};
}

class WorkoutAlbum extends ChangeNotifier {
  WorkoutAlbum._(this.folder);
  final Directory folder;
  Directory get files => folder.parent.parent.parent;
  File get _index => File('${folder.path}/album.json');
  List<WorkoutMedia> _items = const [];
  List<WorkoutMedia> get items => _items;
  bool busy = false;
  bool unreadable = false;
  static final _review = RegExp(r'^(?:[a-f0-9]{32}|phone[0-9]+)$');
  static final _file = RegExp(r'^w[0-9]+_[0-7]$');

  bool containsReview(String id) => items.any((m) => m.reviewId == id);

  Future<void> _load() async {
    if (!await _index.exists()) return;
    final rows =
        (jsonDecode(await _index.readAsString()) as Json)['items'] as List;
    _items = List.unmodifiable(
      rows.map((row) {
        final id = row['id'] as String;
        final link = row['review'] as String?;
        if (link == null
            ? !_file.hasMatch(id)
            : (!_review.hasMatch(link) || id != link)) {
          throw const FormatException();
        }
        return WorkoutMedia._(this, id, row['scene'] as Json, link);
      }),
    );
    unreadable = false;
  }

  Future<void> _edit(Future<void> Function() action) async {
    if (unreadable) throw const Problem('附件目录无法读取，已保留原文件');
    if (busy) throw const Problem('正在更新附件，请稍候');
    busy = true;
    notifyListeners();
    try {
      await action();
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> _save(List<WorkoutMedia> next) async {
    await TrainingLog.write(_index, {
      'items': [for (final m in next) m._json()],
    });
    _items = List.unmodifiable(next);
  }

  Future<void> pick() => _edit(() async {
    final batch = 'w${DateTime.now().microsecondsSinceEpoch}';
    final response = await device.invokeMethod<String>('mediaPick', {
      'id': batch,
      'offset': 0,
      'room': 8,
    });
    if (response == null) return;
    final data = jsonDecode(response) as Json;
    final temp = Directory(data['directory'] as String);
    if (temp.path != '${files.parent.path}/cache/album-$batch') {
      throw const Problem('附件暂存目录无效');
    }
    final imported = <WorkoutMedia>[];
    final moved = <File>[];
    try {
      final rows = (data['items'] as List).cast<Json>();
      if (rows.isEmpty || rows.length > 8) throw const FormatException();
      await folder.create(recursive: true);
      for (int i = 0; i < rows.length; i++) {
        final media = WorkoutMedia._(this, '${batch}_$i', rows[i], null);
        for (final suffix in ['', '.jpg']) {
          final source = File('${temp.path}/m$i$suffix');
          final dest = File('${media.file.path}$suffix');
          if (await dest.exists()) throw const Problem('请稍后重试');
          moved.add(await source.rename(dest.path));
        }
        imported.add(media);
      }
      await _save([...items, ...imported]);
    } catch (_) {
      for (final file in moved) {
        if (await file.exists()) await file.delete();
      }
      rethrow;
    } finally {
      if (await temp.exists()) await temp.delete(recursive: true);
    }
  });

  Future<void> link(Json job) => _edit(() async {
    final id = job['id'] as String;
    if (!_review.hasMatch(id) || job['status'] != 'done') {
      throw const Problem('这份复盘暂不可用');
    }
    if (containsReview(id)) return;
    final duration = ((job['duration'] as num? ?? 0) * 1000).round();
    final media = WorkoutMedia._(this, id, {
      'start': 0,
      'duration': duration,
      'video': true,
    }, id);
    if (!await media.file.exists()) throw const Problem('复盘视频已不在本机');
    await _save([...items, media]);
  });

  Future<void> remove(WorkoutMedia media) => _edit(() async {
    if (!items.contains(media)) return;
    await _save([...items]..remove(media));
    // A review only stores a reference. Its clip and reports belong to the library.
    if (media.reviewId == null) {
      for (final file in [media.file, media.thumbnail]) {
        if (await file.exists()) await file.delete();
      }
    }
  });

  Future<void> _clear() async {
    if (await folder.exists()) await folder.delete(recursive: true);
    _items = const [];
    notifyListeners();
  }
}
