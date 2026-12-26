import 'enums.dart';

class WeeklyLoadStackPoint {
  const WeeklyLoadStackPoint({
    required this.weekStart,
    required this.weekLabel,
    required this.totalLoad,
    required this.zoneLoads,
  });

  final String weekStart;
  final String weekLabel;
  final int totalLoad;
  final Map<IntensityZone, int> zoneLoads;
}

class PmcPoint {
  const PmcPoint({
    required this.date,
    required this.ctl,
    required this.atl,
    required this.tsb,
    required this.dailyLoad,
  });

  final String date;
  final double ctl;
  final double atl;
  final double tsb;
  final int dailyLoad;
}

class CurvePoint {
  const CurvePoint({
    required this.durationSeconds,
    required this.label,
    required this.value,
  });

  final int durationSeconds;
  final String label;
  final double value;
}

class CapabilityCurves {
  const CapabilityCurves({
    required this.windowDays,
    required this.powerCurve,
    required this.hrCurve,
    required this.paceCurve,
  });

  /// 42, 90, or 365 days.
  final int windowDays;
  final List<CurvePoint> powerCurve;
  final List<CurvePoint> hrCurve;

  /// Pace in seconds per km (lower is faster).
  final List<CurvePoint> paceCurve;
}

class TrendsData {
  const TrendsData({
    required this.windowWeeks,
    required this.weeklyLoads,
    required this.pmcSeries,
    required this.curvesByWindow,
  });

  final int windowWeeks;
  final List<WeeklyLoadStackPoint> weeklyLoads;
  final List<PmcPoint> pmcSeries;
  final Map<int, CapabilityCurves> curvesByWindow;
}
