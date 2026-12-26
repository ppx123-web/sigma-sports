part of 'studio.dart';

/// Isolate the draft from the workout. Cancelling an export or removing
/// an attachment will never invalidate a pending render.
Future<List<Json>> stageAttachments(
  Directory dir,
  List<WorkoutMedia> selected,
  int offset,
) async {
  await dir.create(recursive: true);
  final written = <File>[];
  final scenes = <Json>[];
  try {
    var size = 0;
    await for (final f in dir.list(followLinks: false)) {
      if (f is File) size += await f.length();
    }
    for (final m in selected) {
      final n = offset + scenes.length;
      if (m.video && (m.scene['duration'] as int) < 250) {
        throw const Problem('这段视频过短，无法用于周报');
      }
      final scene = defaultScene({...m.scene, 'n': n});
      for (final (file, suffix) in [(m.file, ''), (m.thumbnail, '.jpg')]) {
        size += await file.length();
        if (size > 1073741824) throw const Problem('本期素材总大小请控制在 1 GiB 内');
        final target = File('${dir.path}/m$n$suffix');
        if (await target.exists()) throw const Problem('周报草稿已变更，请重新打开周报');
        written.add(target);
        await file.copy(target.path);
      }
      scenes.add(scene);
    }
    return scenes;
  } catch (_) {
    for (final file in written) {
      if (await file.exists()) await file.delete();
    }
    rethrow;
  }
}

class _WeekPicker extends StatefulWidget {
  const _WeekPicker(this.options, this.room);
  final List<({String title, String date, WorkoutMedia item})> options;
  final int room;
  @override
  State<_WeekPicker> createState() => _WeekPickerState();
}

class _WeekPickerState extends State<_WeekPicker> {
  final selection = <WorkoutMedia>[];
  void toggle(WorkoutMedia item) {
    if (selection.contains(item)) {
      setState(() => selection.remove(item));
    } else if (selection.length == widget.room) {
      toast(context, '本次最多选择 ${widget.room} 项');
    } else {
      setState(() => selection.add(item));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('本周训练附件')),
    body: ListView.builder(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
      itemCount: widget.options.length,
      itemBuilder: (context, i) {
        final entry = widget.options[i];
        final item = entry.item;
        final n = selection.indexOf(item);
        return ListTile(
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 8,
            vertical: 6,
          ),
          leading: SizedBox(
            width: 76,
            height: 56,
            child: MediaThumbnail(item, onTap: () => toggle(item)),
          ),
          title: Text(
            entry.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          subtitle: context.sub('${entry.date} · ${item.kind}'),
          onTap: () => toggle(item),
          trailing: n < 0
              ? Icon(Icons.circle_outlined, color: context.grey)
              : CircleAvatar(
                  radius: 14,
                  backgroundColor: context.tint,
                  foregroundColor: context.onAccent,
                  child: Text('${n + 1}'),
                ),
        );
      },
    ),
    bottomNavigationBar: SafeArea(
      minimum: const EdgeInsets.all(16),
      child: FilledButton(
        onPressed: selection.isEmpty
            ? null
            : () => Navigator.pop(context, selection),
        child: Text('添加到周报  ·  ${selection.length}/${widget.room}'),
      ),
    ),
  );
}
