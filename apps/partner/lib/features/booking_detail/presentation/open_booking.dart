import 'package:flutter/material.dart';
import 'package:sb_ui/sb_ui.dart';

import 'booking_sheet.dart';

/// Opens a booking: a bottom sheet on phones, a panel docked right on wide screens.
Future<void> openBooking(BuildContext context, String bookingId, {BookingSeed? seed}) {
  // From the root, so the sheet covers the shell's navigation.
  final root = Navigator.of(context, rootNavigator: true).context;
  Widget sheet(BuildContext context) =>
      BookingSheet(bookingId: bookingId, seed: seed, onClose: () => Navigator.of(context).pop());

  if (MediaQuery.sizeOf(root).width < SbTokens.wideBreakpoint) {
    return showSbSheet<void>(root, builder: sheet);
  }
  return showGeneralDialog<void>(
    context: root,
    barrierDismissible: true,
    barrierLabel: MaterialLocalizations.of(root).modalBarrierDismissLabel,
    pageBuilder: (context, _, _) => Align(
      alignment: Alignment.centerRight,
      child: SizedBox(
        width: SbTokens.sidePanelWidth,
        height: double.infinity,
        child: Material(
          color: SbColors.surface,
          child: SafeArea(
            child: Padding(padding: const EdgeInsets.all(SbTokens.screenPadding), child: sheet(context)),
          ),
        ),
      ),
    ),
  );
}
