import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import 'core.dart';

// Publish separate histories and keep shared queue semantics in the Android service.
final tasks = ValueNotifier<List<Json>>([]);
final weeklyTasks = ValueNotifier<List<Json>>([]);
bool activeTask(Json t) => t['state'] == 'running' || t['state'] == 'queued';
void acceptTasks(String encoded) {
  final list = (jsonDecode(encoded) as List).cast<Json>();
  tasks.value = list.where((t) => t['kind'] != 'weekly').toList();
  weeklyTasks.value = list.where((t) => t['kind'] == 'weekly').toList();
}

Future<void> taskAction(String op, [String? value]) async {
  final response = await device.invokeMethod<String>(op, value);
  if (response != null) acceptTasks(response);
}

Future<void> submit(Json request) async {
  final now = DateTime.now();
  if (request['kind'] != 'analyze' &&
      tasks.value
          .where(activeTask)
          .any(
            (t) =>
                t['id'] == request['id'] &&
                t['kind'] == request['kind'] &&
                t['ids'].toString() == request['ids'].toString(),
          )) {
    throw const Problem('这项任务已在队列中');
  }
  await taskAction(
    'enqueue',
    jsonEncode({
      ...request,
      'key': 'q${now.microsecondsSinceEpoch}',
      'created': now.millisecondsSinceEpoch,
    }),
  );
  try {
    if (!await vault.containsKey(key: 'noticeRequested')) {
      await vault.write(key: 'noticeRequested', value: 'yes');
      await device.invokeMethod('notifications');
    }
  } catch (_) {
    /* Notification permission is optional. */
  }
}
