part of 'badminton.dart';

const worker = MethodChannel('rally/worker');
bool _cancelled = false;
http.Client? _inFlight;
http.Client taskClient() {
  final client = http.Client();
  _inFlight = client;
  return client;
}

void checkTask() {
  if (_cancelled) throw const Problem('已取消');
}

Future<void> reportProgress(int percent, String stage) async {
  checkTask();
  await worker.invokeMethod('progress', {'percent': percent, 'stage': stage});
}

// This entry point belongs to the foreground service. The UI isolate, its
// navigation stack and the activity can all disappear while a task runs.
Future<void> startWorker() async {
  WidgetsFlutterBinding.ensureInitialized();
  worker.setMethodCallHandler((call) async {
    if (call.method == 'cancel') {
      _cancelled = true;
      _inFlight?.close();
      return null;
    }
    if (call.method != 'run') throw MissingPluginException();
    _cancelled = false;
    try {
      return jsonEncode(
        await executeTask(jsonDecode(call.arguments as String)),
      );
    } catch (e) {
      return jsonEncode(
        _cancelled
            ? {'cancelled': true}
            : {
                'error': e is FileSystemException
                    ? '读写失败，请检查手机空间和视频副本'
                    : explain(e),
              },
      );
    } finally {
      _inFlight = null;
    }
  });
  root = Directory((await worker.invokeMethod<String>('ready'))!);
}

Future<Json> executeTask(Json task) async {
  final id = task['id'] as String;
  final dir = folder(id);
  final kind = task['kind'];
  final video = localFile(id, 'video.mp4');
  if (kind == 'analyze') {
    if (!await video.exists()) throw const Problem('视频副本不存在，请重新选择');
    await worker.invokeMethod('analyze', <String, dynamic>{});
    await reportProgress(97, '整理击球、动作和球员档案');
    final stats = await compute(refine, dir.path);
    checkTask();
    final now = DateTime.now();
    await saveData(localFile(id, 'job.json'), {
      'id': id,
      'local': true,
      'saved': now.millisecondsSinceEpoch,
      'created': now.toIso8601String(),
      'status': 'done',
      'name': task['name'],
      'options': {'players': task['players']},
      ...stats,
    });
    return {'stage': '分析完成 · ${stats['hits']} 拍'};
  }
  if (kind != 'report' && kind != 'coach') {
    throw const Problem('旧版任务不再支持，请在本机重新创建');
  }
  if (!await localFile(id, 'job.json').exists()) {
    throw const Problem('找不到本机复盘，请重新导入视频');
  }
  final data = await readData(localFile(id, 'report.json'));
  checkTask();
  final revision = data['revision'] ?? 0;
  if (revision != task['revision']) throw const Problem('复盘已修改，请从最新复盘重新选择拍次');
  final ids = List<int>.from(task['ids']);
  final notes = localFile(id, 'coach-$revision.json');
  Json advice = await notes.exists() ? await readData(notes) : {};
  if (kind == 'coach') {
    for (int i = 0; i < ids.length; i += 6) {
      final batch = ids.skip(i).take(6).toList();
      await reportProgress(
        10 + (i / ids.length * 57).round(),
        'AI 点评 · ${i + 1}–${i + batch.length} / ${ids.length}',
      );
      checkTask();
      final content = await coach(task['provider'], task['model'], {
        'shots': [for (final n in batch) briefing(data, n)],
      });
      checkTask();
      advice = {...advice, ...parseCoach(content, batch, data, task['model'])};
    }
  }
  await reportProgress(68, '提取动作关键帧');
  final meta = data['meta'];
  final payload = {
    'width': meta['width'],
    'height': meta['height'],
    'shots': [for (final n in ids) pageData(data, n, advice['$n'])],
  };
  await worker.invokeMethod('generate', {'data': jsonEncode(payload)});
  checkTask();
  if (kind == 'coach') await saveData(notes, advice);
  return {'stage': '图文报告 · ${ids.length} 页'};
}

bool isDocument(Json t) => t['kind'] == 'report' || t['kind'] == 'coach';
String taskTitle(Json t) => switch (t['kind']) {
  'coach' => 'AI 点评',
  'report' => '图文报告',
  _ => '本机分析',
};
String reportPath(Json t) => t['legacy'] == true
    ? folder(t['id']).path
    : '${folder(t['id']).path}/${t['key']}';

List<Json> get pending => tasks.value.where(activeTask).toList();
bool occupied(String id) => pending.any((t) => t['id'] == id);

Future<void> submitClip(File clip, String name, int players) async {
  final id = 'phone${DateTime.now().microsecondsSinceEpoch}';
  final dir = folder(id);
  await dir.create();
  try {
    await clip.rename(localFile(id, 'video.mp4').path);
    await submit({
      'id': id,
      'name': name,
      'players': players,
      'kind': 'analyze',
    });
  } catch (_) {
    if (!tasks.value.any((t) => t['id'] == id)) {
      await dir.delete(recursive: true);
    }
    rethrow;
  }
}

Future<void> viewDocument(BuildContext context, Json task) async {
  final path = reportPath(task);
  final ids = List<int>.from(task['ids']);
  final content = File('$path/content.json');
  if (await content.exists()) {
    try {
      final payload = await readData(content);
      final shots = (payload['shots'] as List).cast<Json>();
      if (shots.isEmpty || shots.length != ids.length) {
        throw const FormatException();
      }
      if (context.mounted) {
        await push(context, MobileReport(path, shots, titleOf(task)));
      }
      return;
    } catch (_) {
      if (context.mounted) toast(context, '手机阅读数据不可用，已切换到 PDF 预览');
    }
  }
  if (!await File('$path/review.pdf').exists()) {
    if (context.mounted) toast(context, '报告文件不存在，请重新生成');
    return;
  }
  if (context.mounted) {
    await push(context, Preview(path, ids, legacy: task['legacy'] == true));
  }
}

String localTime(int millis) {
  final d = DateTime.fromMillisecondsSinceEpoch(millis);
  String two(int n) => n.toString().padLeft(2, '0');
  return '${d.month} 月 ${d.day} 日  ${two(d.hour)}:${two(d.minute)}';
}

Widget documentTile(BuildContext context, Json t, {VoidCallback? remove}) {
  final ai = t['kind'] == 'coach';
  return Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Material(
      color: context.card,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => viewDocument(context, t),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 8, 12),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(7),
                child: Image.file(
                  File('${reportPath(t)}/page-0.jpg'),
                  width: 64,
                  height: 88,
                  fit: BoxFit.cover,
                  cacheWidth: 180,
                  errorBuilder: (_, e, s) => SizedBox(
                    width: 64,
                    height: 88,
                    child: Icon(
                      Icons.picture_as_pdf_outlined,
                      color: context.tint,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      titleOf(t),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.face(15, context.ink, FontWeight.bold),
                    ),
                    g8,
                    Text(
                      t['legacy'] == true
                          ? '旧版 PDF  ·  ${t["ids"].length} 页'
                          : '${ai ? "AI 点评" : "手机阅读"}  ·  ${t["ids"].length} 拍  ·  可导出',
                      style: context.face(13, ai ? context.sky : context.tint),
                    ),
                    g8,
                    context.sub(localTime(t['updated'])),
                  ],
                ),
              ),
              if (remove != null)
                IconButton(
                  onPressed: remove,
                  icon: Icon(Icons.delete_outline, color: context.grey),
                  tooltip: '移除本机报告',
                )
              else
                Icon(Icons.chevron_right, color: context.grey),
            ],
          ),
        ),
      ),
    ),
  );
}
