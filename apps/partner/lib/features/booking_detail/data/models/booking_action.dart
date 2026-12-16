/// Actions on `POST /v1/partner/bookings/{id}/{action}`. The wire strings live here and only here.
/// Declaration order is the order buttons appear in.
enum BookingAction {
  accept('accept'),
  decline('decline'),
  checkIn('check_in'),
  start('start'),
  complete('complete');

  const BookingAction(this.wire);
  final String wire;
}

/// Decline sends `{"reason": "..."}`, shown to the client.
const kDeclineReasonSupported = true;
