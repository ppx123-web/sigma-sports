import '../models/agent.dart';
import '../models/week_summary.dart';
import '../utils/formatters.dart';

String? exactMentionDate(String query) {
  final match = RegExp(r'^(\d{4})[-/.年](\d{1,2})[-/.月](\d{1,2})日?$')
      .firstMatch(query.trim());
  if (match == null) return null;
  final date =
      '${match[1]}-${match[2]!.padLeft(2, '0')}-${match[3]!.padLeft(2, '0')}';
  final parsed = DateTime.tryParse(date);
  return parsed != null && SigmaFormatters.formatIsoDate(parsed) == date
      ? date
      : null;
}

List<AgentContextChip> searchTrainingContexts(
  Iterable<WeekSummary> weeks,
  String query,
) {
  final days = <String, DayCellData>{
    for (final week in weeks)
      if (!week.isPlaceholder)
        for (final day in week.days) day.date: day,
  }.values.toList()..sort((a, b) => b.date.compareTo(a.date));
  final filters = _normalizeSearch(query.trim()).split(RegExp(r'\s+'));
  bool matches(String text) => filters.every(_normalizeSearch(text).contains);

  final today = SigmaFormatters.formatIsoDate(DateTime.now());
  final dates = <AgentContextChip>[];
  final activities = <AgentContextChip>[];
  final exactDate = exactMentionDate(query);
  for (final day in days) {
    if (exactDate != null && day.date != exactDate) continue;
    final month = int.parse(day.date.substring(5, 7));
    final date = int.parse(day.date.substring(8));
    final dateTerms = '${day.date} ${day.date.substring(5)} $month-$date';
    if (dates.length < 5 &&
        (query.isNotEmpty || day.date.compareTo(today) <= 0) &&
        (exactDate != null || matches(dateTerms))) {
      dates.add(
        AgentContextChip(
          type: AgentContextType.day,
          id: day.date,
          label: day.date,
          subtitle: '${day.activities.length} 项活动 · ${day.totalLoad} TSS',
        ),
      );
    }
    for (final activity in day.activities) {
      final terms =
          '$dateTerms ${activity.title} ${activity.sport.labelZh} '
          '${activity.sport.labelEn} ${activity.id} ${activity.tags.join(' ')}';
      if (activities.length < 8 && (exactDate != null || matches(terms))) {
        activities.add(
          AgentContextChip(
            type: AgentContextType.activity,
            id: activity.id,
            label: activity.title,
            subtitle:
                '${day.date} · ${activity.sport.labelZh} · '
                '${SigmaFormatters.duration(activity.durationSeconds)}',
          ),
        );
      }
    }
    if (dates.length == 5 && activities.length == 8) break;
  }
  return [...dates, ...activities];
}

String _normalizeSearch(String text) => text
    .toLowerCase()
    .replaceAllMapped(RegExp(r'(\d)[/.年月](?=\d)'), (match) => '${match[1]}-')
    .replaceAllMapped(RegExp(r'(\d)日'), (match) => match[1]!);
