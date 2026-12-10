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
          Text(
            value,
            style: context.text.headlineSmall!.copyWith(color: highlight ? SbColors.amberDark : SbColors.text),
          ),
          const SizedBox(height: SbTokens.gap4),
          Text(label, style: context.text.bodySmall, maxLines: 2, overflow: TextOverflow.ellipsis),
        ],
      ),
    ),
  );
}

/// Small amber count bubble next to a section title.
class SbCountPill extends StatelessWidget {
  const SbCountPill(this.count, {super.key});
  final int count;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minWidth: SbTokens.iconSmall),
    padding: const EdgeInsets.symmetric(horizontal: SbTokens.gap8, vertical: SbTokens.gap4 / 2),
    decoration: BoxDecoration(color: SbColors.amber, borderRadius: BorderRadius.circular(SbTokens.rPill)),
    child: Text(
      '$count',
      textAlign: TextAlign.center,
      style: context.text.labelSmall!.copyWith(color: Colors.white),
    ),
  );
}

/// Section title row with an optional count, caption and trailing widget (e.g. a link).
class SbSectionHeader extends StatelessWidget {
  const SbSectionHeader({super.key, required this.title, this.count, this.caption, this.trailing});
  final String title;
  final int? count;
  final String? caption;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: SbTokens.sectionTop, bottom: SbTokens.sectionBottom),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Row(
                children: [
                  Flexible(
                    child: Semantics(header: true, child: Text(title, style: context.text.titleLarge)),
                  ),
                  if (count != null) ...[const SizedBox(width: SbTokens.gap8), SbCountPill(count!)],
                ],
              ),
            ),
            ?trailing,
          ],
        ),
        if (caption != null) ...[const SizedBox(height: SbTokens.gap4), Text(caption!, style: context.text.bodySmall)],
      ],
    ),
  );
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
