class SyncStreamEvent {
  const SyncStreamEvent({
    required this.type,
    required this.timestamp,
    this.message,
    this.affectedWeeks = const <String>[],
  });

  /// e.g. `sync.started`, `sync.completed`, `data.updated`, `sync.error`.
  final String type;
  final DateTime timestamp;
  final String? message;
  final List<String> affectedWeeks;
}

class AuditLogEntry {
  const AuditLogEntry({
    required this.id,
    required this.timestamp,
    required this.actor,
    required this.action,
    required this.target,
    required this.status,
    required this.summary,
    this.diffDetail,
  });

  final String id;
  final DateTime timestamp;

  /// `user` or `agent`.
  final String actor;
  final String action;
  final String target;
  final String status;
  final String summary;
  final String? diffDetail;
}
