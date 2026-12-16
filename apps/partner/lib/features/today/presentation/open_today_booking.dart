import 'package:flutter/material.dart';

import '../../booking_detail/presentation/booking_sheet.dart';
import '../../booking_detail/presentation/open_booking.dart';
import '../data/models/today_models.dart';

/// Opens the booking detail with what Today already knows.
void openTodayBooking(BuildContext context, TodayBooking item) => openBooking(
  context,
  item.bookingId,
  seed: BookingSeed(clientName: item.clientName, status: item.status, line: item.serviceNames),
);
