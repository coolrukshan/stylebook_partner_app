import 'package:flutter/material.dart';

import '../theme/sb_theme.dart';

/// Wrap of chips for picking one reason; the chosen one is amber. Selection is by label index.
class SbReasonChips extends StatelessWidget {
  const SbReasonChips({super.key, required this.reasons, required this.selected, required this.onSelected});
  final List<String> reasons;
  final int? selected;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: SbTokens.gap8,
    runSpacing: SbTokens.gap4,
    children: [
      for (var i = 0; i < reasons.length; i++)
        SbChoiceChip(label: reasons[i], selected: selected == i, amber: true, onTap: () => onSelected(i)),
    ],
  );
}

/// Underlined text tabs (tablet "Needs your action").
class SbTabs extends StatelessWidget {
  const SbTabs({super.key, required this.labels, required this.index, required this.onChanged});
  final List<String> labels;
  final int index;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      for (var i = 0; i < labels.length; i++)
        Semantics(
          button: true,
          selected: i == index,
          label: labels[i],
          excludeSemantics: true,
          child: InkWell(
            onTap: () => onChanged(i),
            child: Container(
              constraints: const BoxConstraints(minHeight: SbTokens.minTouch),
              padding: const EdgeInsets.symmetric(horizontal: SbTokens.gap12),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(color: i == index ? SbColors.ink : Colors.transparent, width: SbTokens.strokeThin),
                ),
              ),
              child: Text(
                labels[i],
                style: context.text.labelMedium!.copyWith(color: i == index ? SbColors.text : SbColors.muted),
              ),
            ),
          ),
        ),
    ],
  );
}

/// Two or three-way pill switch (All staff / Me).
class SbSegmentedControl extends StatelessWidget {
  const SbSegmentedControl({
    super.key,
    required this.labels,
    required this.index,
    required this.onChanged,
    this.semanticLabel,
    this.shrinkWrap = false,
  });
  final List<String> labels;
  final int index;
  final ValueChanged<int> onChanged;
  final String? semanticLabel;

  /// Each segment only as wide as its label, instead of sharing the width.
  final bool shrinkWrap;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    label: semanticLabel,
    child: Container(
      padding: const EdgeInsets.all(SbTokens.gap4),
      decoration: BoxDecoration(color: SbColors.soft, borderRadius: BorderRadius.circular(SbTokens.rChip)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < labels.length; i++)
            Flexible(
              child: Semantics(
                button: true,
                selected: i == index,
                label: labels[i],
                excludeSemantics: true,
                child: InkWell(
                  onTap: () => onChanged(i),
                  borderRadius: BorderRadius.circular(SbTokens.rChip),
                  child: Container(
                    constraints: const BoxConstraints(minHeight: SbTokens.minTouch, minWidth: SbTokens.minTouch),
                    padding: const EdgeInsets.symmetric(horizontal: SbTokens.gap12),
                    alignment: shrinkWrap ? null : Alignment.center,
                    decoration: BoxDecoration(
                      color: i == index ? SbColors.ink : Colors.transparent,
                      borderRadius: BorderRadius.circular(SbTokens.rChip),
                    ),
                    child: Center(
                      widthFactor: shrinkWrap ? 1 : null,
                      heightFactor: 1,
                      child: Text(
                        labels[i],
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.labelMedium!.copyWith(color: i == index ? Colors.white : SbColors.text2),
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
