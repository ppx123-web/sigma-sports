/// Unified Deep Link contract (`sportsapp://`) from Section 3.1.
///
/// Supported routes:
/// - `sportsapp://weeks`
/// - `sportsapp://weeks/{week_start}`
/// - `sportsapp://activities/{activity_id}`
/// - `sportsapp://trends`
/// - `sportsapp://agent/chat?week_start=&activity_id=`
/// - `sportsapp://agent/approvals/{approval_id}`
/// - `sportsapp://settings/sync`
/// - `sportsapp://settings/audit`
sealed class DeepLinkTarget {
  const DeepLinkTarget();
  String toUriString();
}

final class WeeksDashboardLink extends DeepLinkTarget {
  const WeeksDashboardLink();
  @override
  String toUriString() => 'sportsapp://weeks';
}

final class WeekDeepDiveLink extends DeepLinkTarget {
  const WeekDeepDiveLink(this.weekStart);
  final String weekStart;
  @override
  String toUriString() => 'sportsapp://weeks/$weekStart';
}

final class ActivityDeepDiveLink extends DeepLinkTarget {
  const ActivityDeepDiveLink(this.activityId);
  final String activityId;
  @override
  String toUriString() => 'sportsapp://activities/$activityId';
}

final class TrendsLink extends DeepLinkTarget {
  const TrendsLink();
  @override
  String toUriString() => 'sportsapp://trends';
}

final class AgentChatLink extends DeepLinkTarget {
  const AgentChatLink({this.weekStart, this.activityId});
  final String? weekStart;
  final String? activityId;

  @override
  String toUriString() {
    final query = <String, String>{};
    if (weekStart != null && weekStart!.isNotEmpty) {
      query['week_start'] = weekStart!;
    }
    if (activityId != null && activityId!.isNotEmpty) {
      query['activity_id'] = activityId!;
    }
    return Uri(
      scheme: 'sportsapp',
      host: 'agent',
      path: '/chat',
      queryParameters: query.isEmpty ? null : query,
    ).toString();
  }
}

final class AgentApprovalLink extends DeepLinkTarget {
  const AgentApprovalLink(this.approvalId);
  final String approvalId;
  @override
  String toUriString() => 'sportsapp://agent/approvals/$approvalId';
}

enum SettingsTab { sync, audit }

final class SettingsLink extends DeepLinkTarget {
  const SettingsLink(this.tab);
  final SettingsTab tab;
  @override
  String toUriString() => 'sportsapp://settings/${tab.name}';
}

abstract final class DeepLinkParser {
  static DeepLinkTarget? parse(String rawUri) {
    final uri = Uri.tryParse(rawUri.trim());
    if (uri == null || uri.scheme != 'sportsapp') return null;

    final host = uri.host.toLowerCase();
    final segments =
        uri.pathSegments.where((segment) => segment.isNotEmpty).toList();

    switch (host) {
      case 'weeks':
        if (segments.isEmpty) return const WeeksDashboardLink();
        return WeekDeepDiveLink(segments.first);
      case 'activities':
        if (segments.isEmpty) return null;
        return ActivityDeepDiveLink(segments.first);
      case 'trends':
        return const TrendsLink();
      case 'agent':
        if (segments.isNotEmpty && segments.first == 'approvals') {
          if (segments.length >= 2) {
            return AgentApprovalLink(segments[1]);
          }
          return null;
        }
        return AgentChatLink(
          weekStart: uri.queryParameters['week_start'],
          activityId: uri.queryParameters['activity_id'],
        );
      case 'settings':
        if (segments.isNotEmpty && segments.first == 'audit') {
          return const SettingsLink(SettingsTab.audit);
        }
        return const SettingsLink(SettingsTab.sync);
      default:
        return null;
    }
  }
}
