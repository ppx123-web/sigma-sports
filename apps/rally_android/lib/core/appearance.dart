import 'package:cupertino_ui/cupertino_ui.dart'
    show CupertinoIcons, CupertinoSlidingSegmentedControl;
import 'package:material_ui/material_ui.dart';

import 'core.dart';

class ThemePreference extends ValueNotifier<ThemeMode> {
  ThemePreference([super.value = ThemeMode.system]);

  static const storageKey = 'appearance.v1';

  static Future<ThemePreference> load() async {
    try {
      final saved = await vault.read(key: storageKey);
      return ThemePreference(
        ThemeMode.values.where((v) => v.name == saved).firstOrNull ??
            ThemeMode.system,
      );
    } catch (_) {
      // The UI must remain usable even when device storage is unavailable.
      return ThemePreference();
    }
  }

  // Serialize quick taps so the last selection also wins after a restart.
  Future<void> _pending = Future.value();
  Future<bool> select(ThemeMode next) {
    value = next;
    final result = _pending.then((_) async {
      try {
        await vault.write(key: storageKey, value: next.name);
        return true;
      } catch (_) {
        return false;
      }
    });
    _pending = result.then<void>((_) {});
    return result;
  }
}

class AppearancePanel extends StatelessWidget {
  const AppearancePanel(this.preference, {super.key});
  final ThemePreference preference;

  @override
  Widget build(BuildContext context) => context.panel([
    Row(
      children: [
        Icon(
          context.isLight
              ? CupertinoIcons.circle_lefthalf_fill
              : Icons.palette_outlined,
          color: context.tint,
        ),
        const SizedBox(width: 12),
        context.heading('外观'),
      ],
    ),
    g16,
    ValueListenableBuilder<ThemeMode>(
      valueListenable: preference,
      builder: (context, mode, _) => context.isLight
          ? CupertinoSlidingSegmentedControl<ThemeMode>(
              groupValue: mode,
              backgroundColor: context.well,
              onValueChanged: (next) async {
                if (next == null) return;
                final saved = await preference.select(next);
                if (!saved && context.mounted && preference.value == next) {
                  toast(context, '外观已切换，但未能保存到手机');
                }
              },
              children: {
                for (final (value, label) in const [
                  (ThemeMode.system, '跟随系统'),
                  (ThemeMode.light, '亮色'),
                  (ThemeMode.dark, '暗色'),
                ])
                  value: Container(
                    alignment: Alignment.center,
                    constraints: const BoxConstraints(minHeight: 44),
                    child: Text(
                      label,
                      textAlign: TextAlign.center,
                      style: context.face(
                        14,
                        context.ink,
                        value == mode ? FontWeight.w600 : FontWeight.w400,
                      ),
                    ),
                  ),
              },
            )
          : Row(
              children: [
                for (final option in ThemeMode.values) ...[
                  if (option != ThemeMode.system) const SizedBox(width: 8),
                  Expanded(child: _option(context, option, mode == option)),
                ],
              ],
            ),
    ),
  ]);

  Widget _option(BuildContext context, ThemeMode option, bool active) {
    final (title, icon) = switch (option) {
      ThemeMode.system => ('跟随系统', Icons.brightness_auto_outlined),
      ThemeMode.light => ('亮色', Icons.light_mode_outlined),
      ThemeMode.dark => ('暗色', Icons.dark_mode_outlined),
    };
    final color = active ? context.tint : context.grey;
    return Semantics(
      button: true,
      selected: active,
      inMutuallyExclusiveGroup: true,
      child: Material(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
            color: active ? color : context.line,
            width: active ? 1.6 : 1,
          ),
        ),
        color: active
            ? Color.alphaBlend(color.withValues(alpha: .10), context.card)
            : context.card,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () async {
            final saved = await preference.select(option);
            if (!saved && context.mounted && preference.value == option) {
              toast(context, '外观已切换，但未能保存到手机');
            }
          },
          child: Stack(
            children: [
              if (active)
                Positioned(
                  top: 7,
                  right: 7,
                  child: Icon(Icons.check_circle, size: 15, color: color),
                ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: 13,
                  horizontal: 4,
                ),
                child: Center(
                  child: Column(
                    children: [
                      Icon(icon, size: 25, color: color),
                      g8,
                      Text(
                        title,
                        textAlign: TextAlign.center,
                        style: context.face(
                          13,
                          color,
                          active ? FontWeight.w700 : FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
