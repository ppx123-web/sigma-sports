import 'package:material_ui/material_ui.dart';

import '../theme/sigma_colors.dart';

enum SportType {
  cycling('骑行', 'Ride', Icons.directions_bike_rounded),
  running('跑步', 'Run', Icons.directions_run_rounded),
  strength('力量', 'Strength', Icons.fitness_center_rounded),
  swimming('游泳', 'Swim', Icons.pool_rounded),
  badminton('羽毛球', 'Badminton', Icons.sports_tennis_rounded),
  other('综合', 'Workout', Icons.bolt_rounded);

  const SportType(this.labelZh, this.labelEn, this.icon);

  final String labelZh;
  final String labelEn;
  final IconData icon;

  static SportType fromWire(String? value) {
    switch (value?.toLowerCase()) {
      case 'ride':
      case 'cycling':
      case 'virtualride':
        return SportType.cycling;
      case 'run':
      case 'running':
      case 'trailrun':
        return SportType.running;
      case 'weighttraining':
      case 'strength':
        return SportType.strength;
      case 'badminton':
        return SportType.badminton;
      case 'swim':
      case 'swimming':
        return SportType.swimming;
      default:
        return SportType.other;
    }
  }
}

enum IntensityZone {
  z1('Z1', '恢复', SigmaColors.zone1),
  z2('Z2', '有氧耐力', SigmaColors.zone2),
  z3('Z3', '节奏', SigmaColors.zone3),
  z4('Z4', '阈值', SigmaColors.zone4),
  z5('Z5', '最大摄氧', SigmaColors.zone5),
  z6('Z6', '无氧', SigmaColors.zone6),
  z7('Z7', '神经肌肉', SigmaColors.zone7);

  const IntensityZone(this.code, this.labelZh, this.color);

  final String code;
  final String labelZh;
  final Color color;
}

enum FetchPolicy {
  cacheOnly('cache_only'),
  ensure('ensure'),
  refresh('refresh');

  const FetchPolicy(this.wireValue);
  final String wireValue;
}

enum SyncStatus {
  idle,
  syncing,
  synced,
  offline,
  error,
}

enum ZoneMetricView {
  heartRate('心率区间', 'HR'),
  power('功率区间', 'POWER'),
  pace('配速区间', 'PACE');

  const ZoneMetricView(this.labelZh, this.shortLabel);
  final String labelZh;
  final String shortLabel;
}

enum CalendarEventType {
  plannedWorkout('planned_workout', '计划课表'),
  note('note', '日历备注'),
  race('race', '目标赛事');

  const CalendarEventType(this.wireValue, this.labelZh);
  final String wireValue;
  final String labelZh;

  static CalendarEventType fromWire(String? value) {
    for (final item in CalendarEventType.values) {
      if (item.wireValue == value) return item;
    }
    return CalendarEventType.plannedWorkout;
  }
}

enum ApprovalRiskLevel {
  low('low', '低风险', SigmaColors.statusOptimal),
  medium('medium', '中风险', SigmaColors.statusWarning),
  high('high', '高风险', SigmaColors.statusFatigue);

  const ApprovalRiskLevel(this.wireValue, this.labelZh, this.color);
  final String wireValue;
  final String labelZh;
  final Color color;

  static ApprovalRiskLevel fromWire(String? value) {
    switch (value?.toLowerCase()) {
      case 'high':
        return ApprovalRiskLevel.high;
      case 'medium':
        return ApprovalRiskLevel.medium;
      default:
        return ApprovalRiskLevel.low;
    }
  }
}

enum ApprovalStatus {
  pending('pending', '待审批'),
  approved('approved', '已批准并写入'),
  modified('modified', '已修改参数并执行'),
  rejected('rejected', '已拒绝');

  const ApprovalStatus(this.wireValue, this.labelZh);
  final String wireValue;
  final String labelZh;
}

enum PrimaryNavDestination {
  weeks,
  trends,
  aiCoach,
  settings,
}
