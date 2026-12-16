/// Actions on `POST /v1/partner/bookings/{id}/{action}`. The wire strings live here and only here.
/// Declaration order is the order buttons appear in.
enum BookingAction {
  accept('accept'),
  decline('decline'),
  checkIn('check_in'),
  start('start'),
  complete('complete'),
  move('move'),
  noShow('no_show');

  const BookingAction(this.wire);
  final String wire;

  /// Shown in the row under the main button.
  bool get isSecondary => this == move || this == noShow;
}

/// Decline sends `{"reason": "..."}`, shown to the client.
const kDeclineReasonSupported = true;
