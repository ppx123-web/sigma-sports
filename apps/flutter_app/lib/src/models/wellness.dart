/// Daily athlete wellness record synced via `PUT /api/v1/wellness/{date}`.
class WellnessEntry {
  const WellnessEntry({
    required this.date,
    this.weightKg,
    this.hrvMs,
    this.restingHr,
    this.sleepHours,
    this.soreness,
    this.fatigue,
    this.notes,
    this.updatedAt,
  });

  /// ISO date string `YYYY-MM-DD`.
  final String date;
  final double? weightKg;
  final double? hrvMs;
  final int? restingHr;
  final double? sleepHours;

  /// 1 (None) to 5 (Severe).
  final int? soreness;

  /// 1 (Fresh) to 5 (Exhausted).
  final int? fatigue;
  final String? notes;
  final DateTime? updatedAt;

  WellnessEntry copyWith({
    double? weightKg,
    double? hrvMs,
    int? restingHr,
    double? sleepHours,
    int? soreness,
    int? fatigue,
    String? notes,
    DateTime? updatedAt,
  }) {
    return WellnessEntry(
      date: date,
      weightKg: weightKg ?? this.weightKg,
      hrvMs: hrvMs ?? this.hrvMs,
      restingHr: restingHr ?? this.restingHr,
      sleepHours: sleepHours ?? this.sleepHours,
      soreness: soreness ?? this.soreness,
      fatigue: fatigue ?? this.fatigue,
      notes: notes ?? this.notes,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'date': date,
        if (weightKg != null) 'weight_kg': weightKg,
        if (hrvMs != null) 'hrv_ms': hrvMs,
        if (restingHr != null) 'resting_hr': restingHr,
        if (sleepHours != null) 'sleep_hours': sleepHours,
        if (soreness != null) 'soreness': soreness,
        if (fatigue != null) 'fatigue': fatigue,
        if (notes != null) 'notes': notes,
        if (updatedAt != null) 'updated_at': updatedAt!.toIso8601String(),
      };

  factory WellnessEntry.fromJson(Map<String, dynamic> json) {
    return WellnessEntry(
      date: json['date'] as String,
      weightKg: (json['weight_kg'] as num?)?.toDouble(),
      hrvMs: (json['hrv_ms'] as num?)?.toDouble(),
      restingHr: (json['resting_hr'] as num?)?.toInt(),
      sleepHours: (json['sleep_hours'] as num?)?.toDouble(),
      soreness: (json['soreness'] as num?)?.toInt(),
      fatigue: (json['fatigue'] as num?)?.toInt(),
      notes: json['notes'] as String?,
      updatedAt: json['updated_at'] != null
          ? DateTime.tryParse(json['updated_at'] as String)
          : null,
    );
  }
}
