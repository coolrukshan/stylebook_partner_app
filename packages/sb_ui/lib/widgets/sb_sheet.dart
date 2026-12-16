import 'package:flutter/material.dart';

import '../theme/sb_theme.dart';

/// Modal bottom sheet with the design-system shape and a drag handle.
Future<T?> showSbSheet<T>(BuildContext context, {required WidgetBuilder builder}) => showModalBottomSheet<T>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  backgroundColor: SbColors.surface,
  showDragHandle: false, // drawn below
  shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(SbTokens.rSheet))),
  builder: (ctx) => Padding(
    padding: EdgeInsets.fromLTRB(
      SbTokens.screenPadding,
      SbTokens.gap12,
      SbTokens.screenPadding,
      SbTokens.screenPadding + MediaQuery.viewInsetsOf(ctx).bottom,
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ExcludeSemantics(
          child: Container(
            width: SbTokens.gap32 + SbTokens.gap12,
            height: SbTokens.gap4,
            margin: const EdgeInsets.only(bottom: SbTokens.gap16),
            decoration: BoxDecoration(
              color: SbColors.borderStrong,
              borderRadius: BorderRadius.circular(SbTokens.rPill),
            ),
          ),
        ),
        Flexible(child: builder(ctx)),
      ],
    ),
  ),
);
