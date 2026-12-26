import 'package:material_ui/material_ui.dart';

import '../models/enums.dart';
import '../theme/sigma_colors.dart';
import '../theme/sigma_theme.dart';
import '../theme/sigma_typography.dart';

/// Core Sigma layered surface card with 1px hairline border, 16px radius,
/// and subtle hover elevation without heavy drop shadows.
class SigmaCard extends StatefulWidget {
  const SigmaCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(SigmaSpacing.cardPadding),
    this.surfaceColor,
    this.hoverColor,
    this.borderColor,
    this.radius = SigmaSpacing.cardRadius,
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? surfaceColor;
  final Color? hoverColor;
  final Color? borderColor;
  final double radius;
  final VoidCallback? onTap;

  @override
  State<SigmaCard> createState() => _SigmaCardState();
}

class _SigmaCardState extends State<SigmaCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final bg = _hovered && widget.onTap != null
        ? widget.hoverColor ?? context.sigma.surfaceSecondary
        : widget.surfaceColor ?? context.sigma.surfacePrimary;
    final border = _hovered && widget.onTap != null
        ? context.sigma.hairlineBorderStrong
        : widget.borderColor ?? context.sigma.hairlineBorder;

    final box = AnimatedContainer(
      duration: const Duration(milliseconds: 140),
      curve: Curves.easeOut,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(widget.radius),
        border: Border.all(color: border, width: 1),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: widget.onTap == null
            ? Padding(padding: widget.padding, child: widget.child)
            : InkWell(
                onTap: widget.onTap,
                borderRadius: BorderRadius.circular(widget.radius),
                child: Padding(padding: widget.padding, child: widget.child),
              ),
      ),
    );

    if (widget.onTap == null) return box;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: box,
    );
  }
}

/// Zero-second recognition hero number + micro uppercase label (Sigma dial style).
class SigmaMetricTile extends StatelessWidget {
  const SigmaMetricTile({
    super.key,
    required this.label,
    required this.value,
    this.subValue,
    this.valueColor,
    this.hero = false,
  });

  final String label;
  final String value;
  final String? subValue;
  final Color? valueColor;
  final bool hero;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(
          label.toUpperCase(),
          style: context.sigma.microLabel,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 4),
        Text(
          value,
          style: (hero ? context.sigma.heroMetric : context.sigma.cardMetric)
              .copyWith(color: valueColor ?? context.sigma.textPrimary),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        if (subValue != null) ...<Widget>[
          const SizedBox(height: 2),
          Text(
            subValue!,
            style: context.sigma.caption,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ],
    );
  }
}

/// Horizontal Z1~Z7 stacked intensity bar matching Intervals.icu zones.
class SigmaZoneDistributionBar extends StatelessWidget {
  const SigmaZoneDistributionBar({
    super.key,
    required this.zones,
    this.height = 8,
    this.showLegend = false,
  });

  final Map<IntensityZone, int> zones;
  final double height;
  final bool showLegend;

  @override
  Widget build(BuildContext context) {
    final total = zones.values.fold<int>(0, (s, v) => s + v);
    final entries = IntensityZone.values
        .map((z) => MapEntry<IntensityZone, int>(z, zones[z] ?? 0))
        .where((e) => e.value > 0)
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        ClipRRect(
          borderRadius: BorderRadius.circular(height / 2),
          child: SizedBox(
            height: height,
            width: double.infinity,
            child: total <= 0
                ? Container(color: context.sigma.surfaceSecondary)
                : Row(
                    children: entries.map((e) {
                      final flex = ((e.value / total) * 1000).round().clamp(1, 1000);
                      return Expanded(
                        flex: flex,
                        child: Tooltip(
                          message:
                              '${e.key.code} ${e.key.labelZh}: ${((e.value / total) * 100).toStringAsFixed(0)}%',
                          child: Container(
                            color: context.sigma.tone(e.key.color),
                            margin: const EdgeInsets.only(right: 1),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
          ),
        ),
        if (showLegend && total > 0) ...<Widget>[
          const SizedBox(height: 8),
          Wrap(
            spacing: 10,
            runSpacing: 4,
            children: entries.map((e) {
              final pct = ((e.value / total) * 100).round();
              return Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                      color: context.sigma.tone(e.key.color),
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    '${e.key.code} $pct%',
                    style: context.sigma.caption.copyWith(
                      color: context.sigma.textSecondary,
                    ),
                  ),
                ],
              );
            }).toList(),
          ),
        ],
      ],
    );
  }
}

/// Restrained status pill badge.
class SigmaPill extends StatelessWidget {
  const SigmaPill({
    super.key,
    required this.label,
    this.color,
    this.backgroundColor,
    this.icon,
    this.onTap,
  });

  final String label;
  final Color? color;
  final Color? backgroundColor;
  final IconData? icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final color = this.color ?? context.sigma.textSecondary;
    final content = Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: backgroundColor ?? color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: color.withValues(alpha: 0.25),
          width: 0.8,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (icon != null) ...<Widget>[
            Icon(icon, size: 12, color: color),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.sigma.compactMetric.copyWith(
                fontSize: 11.5,
                color: color,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
    if (onTap == null) return content;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: content,
    );
  }
}

/// Minimalist pulsing sync status dot in the top bar.
class SigmaSyncIndicator extends StatefulWidget {
  const SigmaSyncIndicator({
    super.key,
    required this.status,
    required this.label,
    required this.onRefresh,
  });

  final SyncStatus status;
  final String label;
  final VoidCallback onRefresh;

  @override
  State<SigmaSyncIndicator> createState() => _SigmaSyncIndicatorState();
}

class _SigmaSyncIndicatorState extends State<SigmaSyncIndicator>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  @override
  void initState() {
    super.initState();
    _syncAnimation();
  }

  @override
  void didUpdateWidget(covariant SigmaSyncIndicator oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncAnimation();
  }

  void _syncAnimation() {
    if (widget.status == SyncStatus.syncing) {
      if (!_pulse.isAnimating) _pulse.repeat(reverse: true);
    } else {
      _pulse.stop();
      _pulse.value = 1.0;
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dotColor = switch (widget.status) {
      SyncStatus.syncing => context.sigma.accentAcid,
      SyncStatus.synced => context.sigma.accentForest,
      SyncStatus.error => context.sigma.statusFatigue,
      SyncStatus.offline || SyncStatus.idle => context.sigma.textMuted,
    };

    return InkWell(
      onTap: widget.onRefresh,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: context.sigma.surfacePrimary,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: context.sigma.hairlineBorder),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            FadeTransition(
              opacity: Tween<double>(begin: 0.35, end: 1.0).animate(_pulse),
              child: Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  color: dotColor,
                  shape: BoxShape.circle,
                ),
              ),
            ),
            const SizedBox(width: 7),
            Text(
              widget.label,
              style: context.sigma.compactMetric.copyWith(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: context.sigma.textSecondary,
              ),
            ),
            const SizedBox(width: 6),
            Icon(
              Icons.refresh_rounded,
              size: 14,
              color: context.sigma.textSecondary,
            ),
          ],
        ),
      ),
    );
  }
}

/// Minimalist dark skeleton loader shown while lazy-fetching older weeks.
class SigmaWeekSkeleton extends StatefulWidget {
  const SigmaWeekSkeleton({super.key});

  @override
  State<SigmaWeekSkeleton> createState() => _SigmaWeekSkeletonState();
}

class _SigmaWeekSkeletonState extends State<SigmaWeekSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: Tween<double>(begin: 0.4, end: 0.9).animate(_controller),
      child: SigmaCard(
        child: Row(
          children: <Widget>[
            Expanded(
              flex: 3,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  _bar(120, 12),
                  const SizedBox(height: 12),
                  _bar(170, 26),
                  const SizedBox(height: 12),
                  _bar(double.infinity, 8),
                  const SizedBox(height: 12),
                  _bar(140, 14),
                ],
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              flex: 7,
              child: Row(
                children: List<Widget>.generate(
                  7,
                  (_) => Expanded(
                    child: Container(
                      height: 110,
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      decoration: BoxDecoration(
                        color: context.sigma.surfaceSecondary,
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _bar(double width, double height) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: context.sigma.surfaceSecondary,
        borderRadius: BorderRadius.circular(6),
      ),
    );
  }
}
