// Public mobile host interface for the Sigma training features.
export 'src/features/activity_detail/activity_deep_dive_screen.dart';
export 'src/features/agent/ai_coach_panel.dart';
export 'src/features/settings/settings_screen.dart';
export 'src/features/trends/trends_screen.dart';
export 'src/features/week_detail/week_deep_dive_screen.dart';
export 'src/features/weeks/weekly_dashboard_screen.dart';
export 'src/theme/sigma_colors.dart' show SigmaLight;
export 'src/models/activity.dart';
export 'src/models/enums.dart';
export 'src/models/week_summary.dart';
export 'src/models/wellness.dart';
export 'src/repositories/deepseek_agent_repository.dart';
export 'src/repositories/intervals_sports_repository.dart';
export 'src/repositories/intervals_window.dart'
    show calendarDay, isoDay, weekMonday, calendarDays, IntervalsWindow;
export 'src/services/deepseek_credentials.dart';
export 'src/services/platform_capabilities.dart';
export 'src/state/agent_controller.dart';
export 'src/state/app_controller.dart';
export 'src/utils/formatters.dart';

export 'src/routing/deep_link_router.dart' show SettingsTab;
export 'src/repositories/sports_repository.dart' show DevSportsRepository;
