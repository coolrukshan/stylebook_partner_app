import 'package:flutter/material.dart';
import 'package:sb_ui/sb_ui.dart';

/// Placeholder shown while the first load is in flight.
class TodaySkeleton extends StatelessWidget {
  const TodaySkeleton({super.key});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(SbTokens.screenPadding),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SbSkeleton(width: 120, height: SbTokens.gap12),
        const SizedBox(height: SbTokens.gap8),
        const SbSkeleton(width: 200, height: SbTokens.gap24),
        const SizedBox(height: SbTokens.gap20),
        Row(
          children: [
            for (var i = 0; i < 3; i++) ...[
              if (i > 0) const SizedBox(width: SbTokens.gap12),
              const Expanded(child: SbSkeleton(height: 72, radius: SbTokens.rCard)),
            ],
          ],
        ),
        const SizedBox(height: SbTokens.gap24),
        const SbSkeleton(height: 160, radius: SbTokens.rCard),
        const SizedBox(height: SbTokens.gap12),
        const SbSkeleton(height: 72, radius: SbTokens.rCard),
      ],
    ),
  );
}
