import 'package:flutter/material.dart';

import '../theme/sb_theme.dart';

/// Partner page background. Scaffolds below it are transparent so the glow shows through.
class SbPageBackground extends StatelessWidget {
  const SbPageBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(color: SbColors.background, gradient: SbTokens.partnerGlow),
    child: Theme(
      data: Theme.of(context).copyWith(scaffoldBackgroundColor: Colors.transparent),
      child: child,
    ),
  );
}
