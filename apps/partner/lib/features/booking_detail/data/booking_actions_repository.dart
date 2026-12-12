import 'package:dio/dio.dart';
import 'package:sb_api/sb_api.dart';

import 'models/booking_action.dart';

/// Result of an action: only what Today needs from `BookingDetailOut`.
class BookingActionResult {
  const BookingActionResult({required this.bookingId, required this.status});
  final String bookingId;
  final String status;
}

/// Shared with P-04. One call per attempt; the caller owns the idempotency key and reuses it
/// when retrying the same attempt. OTP_REQUIRED is handled by the Dio interceptor, not here.
class BookingActionsRepository {
  BookingActionsRepository({required this.dio, this.declineReasonSupported = kDeclineReasonSupported});
  final Dio dio;
  final bool declineReasonSupported;

  Future<BookingActionResult> perform(
    String bookingId,
    BookingAction action, {
    String? reason,
    required String idempotencyKey,
  }) => wrapApiCall(() async {
    final res = await dio.post<Map<String, dynamic>>(
      '/v1/partner/bookings/$bookingId/${action.wire}',
      data: action == BookingAction.decline && declineReasonSupported && reason != null ? {'reason': reason} : null,
      options: Options(headers: {'Idempotency-Key': idempotencyKey}),
    );
    final json = res.data!;
    return BookingActionResult(bookingId: json['id'] as String? ?? bookingId, status: json['status'] as String);
  });
}
