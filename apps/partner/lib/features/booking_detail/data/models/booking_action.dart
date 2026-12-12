/// Actions on `POST /v1/partner/bookings/{id}/{action}`. The wire strings live here and only here.
/// The contract types `action` as a free string (plan Gap 1); correct the values in one place.
enum BookingAction {
  accept('accept'),
  decline('decline'),
  checkIn('check_in'),
  start('start'),
  complete('complete');

  const BookingAction(this.wire);
  final String wire;
}

/// Decline needs a reason, but the contract has no body for it yet (plan Gap 1).
/// While false, decline ships disabled. Flip once the backend confirms the body.
const kDeclineReasonSupported = false;
