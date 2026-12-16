import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:sb_ui/sb_ui.dart';

import '../../../shell/routes.dart';
import 'booking_sheet.dart';

/// The deep link `/booking/:id`: the same booking detail as a screen of its own.
class BookingPage extends StatelessWidget {
  const BookingPage({super.key, required this.bookingId});
  final String bookingId;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: SbColors.surface,
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: SbTokens.sidePanelWidth),
          child: Padding(
            padding: const EdgeInsets.all(SbTokens.screenPadding),
            child: BookingSheet(bookingId: bookingId, onClose: () => context.go(kHomePath)),
          ),
        ),
      ),
    ),
  );
}
