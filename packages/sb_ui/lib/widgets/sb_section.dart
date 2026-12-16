import 'package:flutter/material.dart';

import '../theme/sb_theme.dart';
import 'sb_display.dart';

/// Sand strip for one line of context above a screen's actions.
class SbInfoStrip extends StatelessWidget {
  const SbInfoStrip(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.symmetric(horizontal: SbTokens.gap16, vertical: SbTokens.gap12),
    decoration: BoxDecoration(color: SbColors.soft, borderRadius: BorderRadius.circular(SbTokens.rInput)),
    child: Text(text, style: context.text.bodyMedium!.copyWith(color: SbColors.text2)),
  );
}

/// Titled block of rows in a detail view.
class SbSection extends StatelessWidget {
  const SbSection({super.key, required this.title, required this.children});
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SbSectionHeader(title: title),
      for (var i = 0; i < children.length; i++) ...[if (i > 0) const SizedBox(height: SbTokens.gap8), children[i]],
    ],
  );
}
