part of 'badminton.dart';

/// Lives for the lifetime of the app, including while a different sport is open.
class BadmintonSession extends ChangeNotifier {
  List<Json> jobs = [];
  String _completed = '';
  int _revision = 0;
  bool _disposed = false;
  int get inProgress => pending.length;
  int get completed => jobs.length;

  Future<void> start(
    Directory directory,
    void Function(bool weekly) openTasks,
  ) async {
    root = directory;
    Future<void> checkIntent() async {
      if (await device.invokeMethod<bool>('taskLink') == true && !_disposed) {
        openTasks(weeklyTasks.value.any((t) => t['state'] == 'running'));
      }
    }

    device.setMethodCallHandler((call) async {
      if (call.method == 'tasks') acceptTasks(call.arguments as String);
      if (call.method == 'openTasks') await checkIntent();
    });
    tasks.addListener(_update);
    await refresh();
    if (!_disposed) await checkIntent();
  }

  void _update() {
    final completed = tasks.value
        .where((t) => !activeTask(t))
        .map((t) => '${t["key"]}:${t["state"]}')
        .join(',');
    if (_completed != completed) {
      _completed = completed;
      unawaited(reload());
    }
    notifyListeners();
  }

  Future<void> refresh() async {
    await taskAction('watch');
    if (!_disposed) await reload();
  }

  Future<void> reload() async {
    final revision = ++_revision;
    final saved = await phoneLibrary();
    if (!_disposed && revision == _revision) {
      jobs = saved.where((j) => j['status'] == 'done').toList();
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    device.setMethodCallHandler(null);
    tasks.removeListener(_update);
    super.dispose();
  }
}
