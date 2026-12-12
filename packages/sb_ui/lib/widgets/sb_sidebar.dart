import 'package:flutter/material.dart';

import '../theme/sb_theme.dart';

/// Wide-layout sidebar (>= 900 px). Same items as [SbFloatingNav].
class SbSidebar extends StatelessWidget {
  const SbSidebar({super.key, required this.items, required this.index, required this.onTap, this.title});
  final List<SbNavItem> items;
  final int index;
  final ValueChanged<int> onTap;
  final String? title;

  static const width = 232.0;

  @override
  Widget build(BuildContext context) => Container(
    width: width,
    decoration: const BoxDecoration(
      gradient: SbTokens.partnerSidebar,
      border: Border(right: BorderSide(color: SbColors.border)),
    ),
    child: SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(SbTokens.gap16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (title != null)
              Padding(
                padding: const EdgeInsets.only(bottom: SbTokens.gap24, top: SbTokens.gap8),
                child: Text(title!, style: context.text.titleLarge),
              ),
            for (var i = 0; i < items.length; i++)
              Semantics(
                button: true,
                selected: i == index,
                label: items[i].label,
                excludeSemantics: true,
                child: InkWell(
                  onTap: () => onTap(i),
                  borderRadius: BorderRadius.circular(SbTokens.rOption),
                  child: Container(
                    constraints: const BoxConstraints(minHeight: SbTokens.minTouch),
                    padding: const EdgeInsets.symmetric(horizontal: SbTokens.gap12),
                    decoration: BoxDecoration(
                      color: i == index ? SbColors.surface : Colors.transparent,
                      borderRadius: BorderRadius.circular(SbTokens.rOption),
                      boxShadow: i == index ? SbTokens.shadowSidebarItem : null,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          items[i].icon,
                          size: SbTokens.iconSmall,
                          color: i == index ? SbColors.amberDark : SbColors.muted,
                        ),
                        const SizedBox(width: SbTokens.gap12),
                        Expanded(
                          child: Text(
                            items[i].label,
                            style: context.text.labelLarge!.copyWith(
                              color: i == index ? SbColors.amberDark : SbColors.text,
                              fontWeight: i == index ? SbTokens.weightBold : SbTokens.weightMedium,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}
