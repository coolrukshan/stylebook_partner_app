import 'package:flutter/material.dart';

import '../theme/sb_theme.dart';

/// Stat tile: big value over a small label. [highlight] switches to the amber tint (needs attention).
class SbStatCard extends StatelessWidget {
  const SbStatCard({super.key, required this.label, required this.value, this.highlight = false});
  final String label;
  final String value;
  final bool highlight;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    label: '$label: $value',
    excludeSemantics: true,
    child: Container(
      padding: const EdgeInsets.all(SbTokens.gap12),
      decoration: BoxDecoration(
        color: highlight ? SbColors.amberTint : SbColors.surface,
        borderRadius: BorderRadius.circular(SbTokens.rCard),
        border: Border.all(color: highlight ? SbColors.amberBorder : SbColors.border),
        boxShadow: highlight ? null : SbTokens.shadowCard,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label, style: context.text.bodySmall, maxLines: 2, overflow: TextOverflow.ellipsis),
          const SizedBox(height: SbTokens.gap4),
          Text(
            value,
            style: context.text.headlineSmall!.copyWith(color: highlight ? SbColors.amberDark : SbColors.text),
          ),
        ],
      ),
    ),
  );
}

/// Small black count bubble next to a section title.
class SbCountPill extends StatelessWidget {
  const SbCountPill(this.count, {super.key});
  final int count;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minWidth: SbTokens.iconSmall),
    padding: const EdgeInsets.symmetric(horizontal: SbTokens.gap8, vertical: SbTokens.gap4 / 2),
    decoration: BoxDecoration(color: SbColors.ink, borderRadius: BorderRadius.circular(SbTokens.rPill)),
    child: Text(
      '$count',
      textAlign: TextAlign.center,
      style: context.text.labelSmall!.copyWith(color: Colors.white),
    ),
  );
}

/// Section title row with an optional count, a caption at the far side (it wraps under the title
/// when there is no room) and a trailing widget (e.g. a link).
class SbSectionHeader extends StatelessWidget {
  const SbSectionHeader({super.key, required this.title, this.count, this.caption, this.trailing});
  final String title;
  final int? count;
  final String? caption;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final heading = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: Semantics(header: true, child: Text(title, style: context.text.titleLarge)),
        ),
        if (count != null) ...[const SizedBox(width: SbTokens.gap8), SbCountPill(count!)],
      ],
    );
    return Padding(
      padding: const EdgeInsets.only(top: SbTokens.sectionTop, bottom: SbTokens.sectionBottom),
      child: Row(
        children: [
          Expanded(
            child: caption == null
                ? Align(alignment: AlignmentDirectional.centerStart, child: heading)
                : SizedBox(
                    width: double.infinity,
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: SbTokens.gap12,
                      runSpacing: SbTokens.gap4,
                      children: [heading, Text(caption!, style: context.text.bodySmall)],
                    ),
                  ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// Loading placeholder block. Static (no animation) so tests and reduced-motion users are fine.
class SbSkeleton extends StatelessWidget {
  const SbSkeleton({super.key, this.width, this.height = SbTokens.gap16, this.radius = SbTokens.rPill});
  final double? width;
  final double height;
  final double radius;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Container(
      width: width,
      height: height,
      decoration: BoxDecoration(color: SbColors.soft, borderRadius: BorderRadius.circular(radius)),
    ),
  );
}

/// Empty state: title, optional message and optional action (usually a pill).
class SbEmptyState extends StatelessWidget {
  const SbEmptyState({super.key, required this.title, this.message, this.action});
  final String title;
  final String? message;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(SbTokens.gap20),
    decoration: BoxDecoration(
      color: SbColors.surface,
      borderRadius: BorderRadius.circular(SbTokens.rCard),
      border: Border.all(color: SbColors.border),
    ),
    child: Column(
      children: [
        Text(title, textAlign: TextAlign.center, style: context.text.titleMedium),
        if (message != null) ...[
          const SizedBox(height: SbTokens.gap4),
          Text(message!, textAlign: TextAlign.center, style: context.text.bodySmall),
        ],
        if (action != null) ...[const SizedBox(height: SbTokens.gap16), action!],
      ],
    ),
  );
}

/// Round avatar with initials. [semanticLabel] is spoken (e.g. "Account, Nimal Perera").
class SbAvatar extends StatelessWidget {
  const SbAvatar({super.key, required this.name, this.size = SbTokens.minTouch, this.semanticLabel});
  final String name;
  final double size;
  final String? semanticLabel;

  static String initialsOf(String name) {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first.characters.first.toUpperCase();
    return (parts.first.characters.first + parts.last.characters.first).toUpperCase();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    container: true, // its own node: not merged with the title text beside it
    label: semanticLabel ?? name,
    image: true,
    excludeSemantics: true,
    child: Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: const BoxDecoration(shape: BoxShape.circle, color: SbColors.amberTint),
      child: Text(initialsOf(name), style: context.text.labelMedium!.copyWith(color: SbColors.amberDark)),
    ),
  );
}

/// One card holding several rows separated by dividers. The row at [highlightIndex] gets the
/// amber surface and border.
class SbDividedCard extends StatelessWidget {
  const SbDividedCard({super.key, required this.children, this.highlightIndex});
  final List<Widget> children;
  final int? highlightIndex;

  static const _corner = Radius.circular(SbTokens.rCard - SbTokens.strokeHairline);

  @override
  Widget build(BuildContext context) => SbCard(
    padding: const EdgeInsets.all(SbTokens.strokeHairline), // keeps the card border visible
    child: ClipRRect(
      borderRadius: const BorderRadius.all(_corner),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) const Divider(height: SbTokens.strokeHairline),
            DecoratedBox(
              position: DecorationPosition.foreground,
              decoration: BoxDecoration(
                border: i == highlightIndex ? Border.all(color: SbColors.amberBorder) : null,
                // Outer rows follow the card's corners, or the clip cuts the border off there.
                borderRadius: BorderRadius.vertical(
                  top: i == 0 ? _corner : Radius.zero,
                  bottom: i == children.length - 1 ? _corner : Radius.zero,
                ),
              ),
              child: ColoredBox(
                color: i == highlightIndex ? SbColors.amberSurface : Colors.transparent,
                child: Material(
                  type: MaterialType.transparency,
                  child: Padding(padding: const EdgeInsets.all(SbTokens.gap16), child: children[i]),
                ),
              ),
            ),
          ],
        ],
      ),
    ),
  );
}
