import 'package:flutter/material.dart';

import '../theme/sb_theme.dart';

/// One day in [SbWeekStrip].
typedef SbWeekDay = ({String weekday, String day, String semanticLabel});

/// Seven equal day cards; the selected one is ink.
class SbWeekStrip extends StatelessWidget {
  const SbWeekStrip({super.key, required this.days, required this.selected, required this.onSelected});
  final List<SbWeekDay> days;
  final int selected;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      for (var i = 0; i < days.length; i++) ...[
        if (i > 0) const SizedBox(width: SbTokens.gap4),
        Expanded(child: _day(context, i)),
      ],
    ],
  );

  Widget _day(BuildContext context, int i) {
    final on = i == selected;
    final fg = on ? Colors.white : SbColors.text;
    final radius = BorderRadius.circular(SbTokens.rInput);
    return Semantics(
      button: true,
      selected: on,
      label: days[i].semanticLabel,
      excludeSemantics: true,
      onTap: () => onSelected(i),
      child: Material(
        color: on ? SbColors.ink : SbColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(color: on ? SbColors.ink : SbColors.border),
        ),
        child: InkWell(
          onTap: () => onSelected(i),
          borderRadius: radius,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: SbTokens.gap8),
            // Large text shrinks to the card instead of clipping.
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(days[i].weekday, style: context.text.bodySmall!.copyWith(color: fg)),
                  Text(days[i].day, style: context.text.titleMedium!.copyWith(color: fg)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Booking card tinted by status. A short grid card shows only the lines that fit whole.
class SbBookingTile extends StatelessWidget {
  const SbBookingTile({
    super.key,
    required this.title,
    required this.subtitle,
    required this.status,
    required this.semanticLabel,
    this.statusLabel,
    this.onTap,
    this.compact = false,
  });
  final String title;
  final String subtitle;

  /// Null for a status the app does not know: neutral colours.
  final SbStatus? status;

  /// Visible status word, for states that must not rely on colour.
  final String? statusLabel;
  final String semanticLabel;
  final VoidCallback? onTap;

  /// Tight padding for time-grid cards.
  final bool compact;

  /// (text colour, background). Checked in shares the orange of In service.
  static (Color, Color) colors(SbTokens tokens, SbStatus? status) {
    if (status == null) return (SbColors.text2, SbColors.soft);
    final (fg, bg, _) = tokens.status(status == SbStatus.checkedIn ? SbStatus.inService : status);
    return (fg, bg);
  }

  static double _lineHeight(BuildContext context, TextStyle style) {
    final painter = TextPainter(
      text: TextSpan(text: ' ', style: style),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    );
    final height = painter.preferredLineHeight;
    painter.dispose();
    return height;
  }

  @override
  Widget build(BuildContext context) {
    final (fg, bg) = colors(context.sb, status);
    final radius = BorderRadius.circular(compact ? SbTokens.rPill : SbTokens.rCard);
    final titleStyle = (compact ? context.text.labelMedium : context.text.titleMedium)!.copyWith(color: fg);
    final statusStyle = context.text.labelSmall!.copyWith(color: fg);
    final subtitleStyle = context.text.bodySmall!.copyWith(color: fg);

    // [room] is the height a grid card has for its text; other cards grow to fit.
    Widget lines(double room) {
      var left = room - _lineHeight(context, titleStyle);
      var showStatus = false;
      if (statusLabel != null) {
        left -= _lineHeight(context, statusStyle);
        showStatus = left >= 0;
      }
      final subtitleLines = left.isFinite ? (left / _lineHeight(context, subtitleStyle)).floor() : null;
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, maxLines: compact ? 1 : 2, overflow: TextOverflow.ellipsis, style: titleStyle),
          if (showStatus) Text(statusLabel!, maxLines: 1, overflow: TextOverflow.ellipsis, style: statusStyle),
          if (subtitleLines == null || subtitleLines > 0)
            Text(
              subtitle,
              maxLines: subtitleLines,
              overflow: subtitleLines == null ? null : TextOverflow.ellipsis,
              style: subtitleStyle,
            ),
        ],
      );
    }

    return Semantics(
      button: onTap != null,
      label: semanticLabel,
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: bg,
        borderRadius: radius,
        child: InkWell(
          onTap: onTap,
          borderRadius: radius,
          child: Padding(
            padding: compact
                ? const EdgeInsets.symmetric(horizontal: SbTokens.gap8, vertical: SbTokens.gap4)
                : const EdgeInsets.all(SbTokens.gap16),
            child: compact
                // Clips only a card too short for its title.
                ? LayoutBuilder(
                    builder: (context, box) => ClipRect(
                      child: OverflowBox(
                        alignment: Alignment.topLeft,
                        minHeight: 0,
                        maxHeight: double.infinity,
                        child: lines(box.maxHeight),
                      ),
                    ),
                  )
                : lines(double.infinity),
          ),
        ),
      ),
    );
  }
}

/// Round black action button, bottom right.
class SbFab extends StatelessWidget {
  const SbFab({super.key, required this.icon, required this.label, required this.onPressed});
  final IconData icon;
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    enabled: onPressed != null,
    label: label,
    excludeSemantics: true,
    onTap: onPressed,
    child: Opacity(
      opacity: onPressed == null ? SbTokens.disabledOpacity : 1,
      child: DecoratedBox(
        decoration: const BoxDecoration(shape: BoxShape.circle, boxShadow: SbTokens.shadowNav),
        child: Material(
          color: SbColors.ink,
          shape: const CircleBorder(),
          child: InkWell(
            onTap: onPressed,
            customBorder: const CircleBorder(),
            child: SizedBox.square(
              dimension: SbTokens.fab,
              child: Icon(icon, color: Colors.white),
            ),
          ),
        ),
      ),
    ),
  );
}
