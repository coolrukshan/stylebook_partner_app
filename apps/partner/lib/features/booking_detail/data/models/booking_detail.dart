/// `PartnerBookingDetailOut`. Times are wall-clock times in the salon's zone.
library;

int _minutes(String hhmm) {
  final parts = hhmm.split(':');
  return int.parse(parts[0]) * 60 + int.parse(parts[1]);
}

class BookingSegment {
  const BookingSegment({
    required this.serviceId,
    required this.serviceName,
    required this.staffId,
    required this.staffName,
    required this.startMinute,
    required this.durationMinutes,
    required this.priceCents,
  });

  final String serviceId;
  final String serviceName;
  final String staffId;
  final String staffName;
  final int startMinute;
  final int durationMinutes;
  final int priceCents;

  factory BookingSegment.fromJson(Map<String, dynamic> j) => BookingSegment(
    serviceId: j['service_id'] as String,
    serviceName: j['service_name'] as String,
    staffId: j['staff_id'] as String,
    staffName: j['staff_name'] as String,
    startMinute: _minutes(j['start_time'] as String),
    durationMinutes: j['duration_minutes'] as int,
    priceCents: j['price_cents'] as int,
  );
}

List<BookingSegment> _segments(Object? v) => [
  for (final s in v as List<dynamic>? ?? const []) BookingSegment.fromJson(s as Map<String, dynamic>),
];

const _addressKeys = ['line1', 'line2', 'city', 'postal_code'];

class BookingDetail {
  const BookingDetail({
    required this.id,
    required this.userId,
    required this.status,
    required this.date,
    required this.startMinute,
    required this.totalCents,
    required this.depositCents,
    required this.cancellationFeeCents,
    required this.travelFeeCents,
    required this.segments,
    required this.plan,
    required this.allowedActions,
    required this.partySize,
    required this.isHomeVisit,
    required this.paymentMethod,
    this.isSplit = false,
    this.address,
    this.clientName,
    this.isAccountHolder = false,
    this.clientAvatarUrl,
    this.hairType,
    this.clientNotes,
    this.notes,
    this.patchTestDate,
    this.patchTestBookingId,
    this.referencePhotoUrl,
  });

  final String id;
  final String userId;
  final String status;

  /// A plain date: midnight, no time zone.
  final DateTime date;
  final int startMinute;
  final int totalCents;
  final int depositCents;
  final int cancellationFeeCents;
  final int travelFeeCents;
  final List<BookingSegment> segments;

  /// Ordered steps of a split visit; empty otherwise.
  final List<BookingSegment> plan;
  final List<String> allowedActions;
  final int partySize;
  final bool isHomeVisit;

  /// Several steps with their own times or specialists.
  final bool isSplit;
  final String paymentMethod;
  final String? address;

  /// Null for a walk-in recorded without a name.
  final String? clientName;

  /// Whether [userId] is this client. False for walk-ins without an account and for bookings
  /// made for someone else, whose account history belongs to another person.
  final bool isAccountHolder;
  final String? clientAvatarUrl;
  final String? hairType;

  /// The salon's private notes about the client.
  final String? clientNotes;

  /// Notes left on this booking.
  final String? notes;
  final DateTime? patchTestDate;
  final String? patchTestBookingId;
  final String? referencePhotoUrl;

  /// When and with whom the visit starts. Offered times only hold while this stays the same.
  (DateTime, int, String?) get slotKey => (date, startMinute, segments.isEmpty ? null : segments.first.staffId);

  /// When the last step finishes, for display.
  int get endMinute => segments.fold(
    startMinute,
    (end, s) => s.startMinute + s.durationMinutes > end ? s.startMinute + s.durationMinutes : end,
  );

  factory BookingDetail.fromJson(Map<String, dynamic> j) {
    final snapshot = j['address_snapshot'] as Map<String, dynamic>?;
    final address = [
      for (final key in _addressKeys)
        if ((snapshot?[key] as String?)?.isNotEmpty ?? false) snapshot![key] as String,
    ].join(', ');
    final date = DateTime.parse(j['date'] as String);
    final patch = j['patch_test_date'] as String?;
    return BookingDetail(
      id: j['id'] as String,
      userId: j['user_id'] as String,
      status: j['status'] as String,
      date: DateTime(date.year, date.month, date.day),
      startMinute: _minutes(j['start_time'] as String),
      totalCents: j['total_cents'] as int,
      depositCents: j['deposit_cents'] as int,
      cancellationFeeCents: j['cancellation_fee_cents'] as int,
      travelFeeCents: j['travel_fee_cents'] as int? ?? 0,
      segments: _segments(j['segments']),
      plan: _segments(j['plan']),
      allowedActions: [for (final a in j['allowed_actions'] as List<dynamic>? ?? const []) a as String],
      partySize: j['party_size'] as int? ?? 1,
      isHomeVisit: j['location_type'] == 'home',
      paymentMethod: j['payment_method'] as String? ?? '',
      isSplit: j['visit_mode'] == 'split',
      address: address.isEmpty ? null : address,
      clientName: j['client_name'] as String?,
      isAccountHolder: j['client_is_account_holder'] as bool? ?? false,
      clientAvatarUrl: j['client_avatar_url'] as String?,
      hairType: j['hair_type'] as String?,
      clientNotes: j['client_notes'] as String?,
      notes: j['notes'] as String?,
      patchTestDate: patch == null ? null : DateTime.parse(patch),
      patchTestBookingId: j['patch_test_booking_id'] as String?,
      referencePhotoUrl: j['reference_photo_url'] as String?,
    );
  }
}

/// The visit history behind "Usually every N weeks".
class ClientSummary {
  const ClientSummary({required this.fullName, required this.visitCount, this.averageIntervalDays});
  final String fullName;
  final int visitCount;
  final int? averageIntervalDays;

  factory ClientSummary.fromJson(Map<String, dynamic> j) => ClientSummary(
    fullName: j['full_name'] as String? ?? '',
    visitCount: j['visit_count'] as int? ?? 0,
    averageIntervalDays: j['average_interval_days'] as int?,
  );
}
