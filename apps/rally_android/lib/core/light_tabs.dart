import 'dart:ui' show ImageFilter;

import 'package:material_ui/material_ui.dart';

import 'core.dart';

/// The blur is clipped to the controls. Text and data cards remain opaque.
class LightTabs extends StatelessWidget {
  const LightTabs({
    super.key,
    required this.tabs,
    required this.selected,
    required this.onSelect,
    this.pending = 0,
  });
  final List<(String, IconData)> tabs;
  final int selected, pending;
  final ValueChanged<int>? onSelect;

  @override
  Widget build(BuildContext context) {
    final opaque = MediaQuery.highContrastOf(context);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final radius = BorderRadius.circular(48);
    Widget surface = DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: opaque ? 1 : .85),
        borderRadius: radius,
        border: Border.all(color: Colors.white, width: 1.2),
      ),
      child: Padding(
        padding: const EdgeInsets.all(5),
        child: Stack(
          children: [
            Positioned.fill(
              child: AnimatedAlign(
                duration: reduceMotion
                    ? Duration.zero
                    : const Duration(milliseconds: 225),
                curve: Curves.easeOutCubic,
                alignment: AlignmentDirectional(
                  -1 + 2 * selected / (tabs.length - 1),
                  0,
                ),
                child: FractionallySizedBox(
                  widthFactor: 1 / tabs.length,
                  heightFactor: 1,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: const Color(0xffe7f1ff),
                      borderRadius: radius,
                    ),
                  ),
                ),
              ),
            ),
            Row(
              children: [
                for (int i = 0; i < tabs.length; i++)
                  Expanded(child: _item(context, i)),
              ],
            ),
          ],
        ),
      ),
    );
    if (!opaque) {
      surface = BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: surface,
      );
    }
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
        child: Align(
          heightFactor: 1,
          alignment: Alignment.bottomCenter,
          child: Container(
            constraints: const BoxConstraints(maxWidth: 520),
            decoration: BoxDecoration(
              borderRadius: radius,
              boxShadow: const [
                BoxShadow(
                  color: Color(0x17000020),
                  blurRadius: 20,
                  offset: Offset(0, 5),
                ),
                BoxShadow(
                  color: Color(0x0e101024),
                  blurRadius: 3,
                  offset: Offset(0, 1),
                ),
              ],
            ),
            child: ClipRRect(borderRadius: radius, child: surface),
          ),
        ),
      ),
    );
  }

  Widget _item(BuildContext context, int i) {
    final (label, icon) = tabs[i];
    final active = i == selected;
    final hasBadge = i == 1 && pending > 0;
    final color = active ? context.tint : context.ink;
    final tap = onSelect == null ? null : () => onSelect!(i);
    return Semantics(
      label: hasBadge ? '$label，$pending 项任务进行中' : label,
      selected: active,
      button: true,
      enabled: tap != null,
      onTap: tap,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: tap,
        behavior: HitTestBehavior.opaque,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Badge(
                isLabelVisible: hasBadge,
                backgroundColor: context.warn,
                child: Icon(icon, size: 23, color: color),
              ),
              const SizedBox(height: 3),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  maxLines: 1,
                  style: context
                      .face(11, color, FontWeight.w600)
                      .copyWith(height: 1.2),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
