import 'enums.dart';

/// Planned workout or calendar note managed via `/api/v1/events`.
class CalendarEvent {
  const CalendarEvent({
    required this.id,
    required this.date,
    required this.type,
    required this.title,
    this.sport = SportType.cycling,
    this.plannedDurationSeconds = 0,
    this.plannedLoad = 0,
    this.targetZone = IntensityZone.z2,
    this.description = '',
  });

  final String id;

  /// ISO date string `YYYY-MM-DD`.
  final String date;
  final CalendarEventType type;
  final String title;
  final SportType sport;
  final int plannedDurationSeconds;
  final int plannedLoad;
  final IntensityZone targetZone;
  final String description;

  CalendarEvent copyWith({
    String? id,
    String? date,
    CalendarEventType? type,
    String? title,
    SportType? sport,
    int? plannedDurationSeconds,
    int? plannedLoad,
    IntensityZone? targetZone,
    String? description,
  }) {
    return CalendarEvent(
      id: id ?? this.id,
      date: date ?? this.date,
      type: type ?? this.type,
      title: title ?? this.title,
      sport: sport ?? this.sport,
      plannedDurationSeconds:
          plannedDurationSeconds ?? this.plannedDurationSeconds,
      plannedLoad: plannedLoad ?? this.plannedLoad,
      targetZone: targetZone ?? this.targetZone,
      description: description ?? this.description,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'date': date,
        'type': type.wireValue,
        'title': title,
        'sport': sport.name,
        'planned_duration_seconds': plannedDurationSeconds,
        'planned_load': plannedLoad,
        'target_zone': targetZone.code,
        'description': description,
      };

  factory CalendarEvent.fromJson(Map<String, dynamic> json) {
    final zoneCode = (json['target_zone'] as String?)?.toUpperCase() ?? 'Z2';
    final zone = IntensityZone.values.firstWhere(
      (z) => z.code == zoneCode,
      orElse: () => IntensityZone.z2,
    );
    return CalendarEvent(
      id: json['id'].toString(),
      date: json['date'] as String,
      type: CalendarEventType.fromWire(json['type'] as String?),
      title: json['title'] as String? ?? '计划课表',
      sport: SportType.fromWire(json['sport'] as String?),
      plannedDurationSeconds:
          (json['planned_duration_seconds'] as num?)?.toInt() ?? 0,
      plannedLoad: (json['planned_load'] as num?)?.toInt() ?? 0,
      targetZone: zone,
      description: json['description'] as String? ?? '',
    );
  }
}
