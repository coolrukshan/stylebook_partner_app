import 'package:flutter/foundation.dart';
import 'package:sb_ui/sb_ui.dart';

DateTime _utc(Object? v) => DateTime.parse(v as String).toUtc();

/// Maps the API status string to the design-system status. Unknown values fall back to confirmed.
SbStatus sbStatusFromWire(String wire) => switch (wire) {
  'requested' => SbStatus.requested,
  'confirmed' => SbStatus.confirmed,
  'checked_in' => SbStatus.checkedIn,
  'in_service' => SbStatus.inService,
  'completed' => SbStatus.completed,
  'declined' => SbStatus.declined,
  'expired' => SbStatus.expired,
  'cancelled' => SbStatus.cancelled,
  'no_show' => SbStatus.noShow,
  _ => SbStatus.confirmed,
};

/// `PartnerTodayServiceItem`.
@immutable
class TodayServiceItem {
  const TodayServiceItem({
    required this.serviceName,
    required this.staffName,
    required this.staffId,
    required this.durationMinutes,
    this.optionName,
  });

  final String serviceName;
  final String staffName;
  final String staffId;
  final String? optionName;
  final int durationMinutes;

  factory TodayServiceItem.fromJson(Map<String, dynamic> j) => TodayServiceItem(
    serviceName: j['service_name'] as String,
    staffName: j['staff_name'] as String,
    staffId: j['staff_id'] as String,
    optionName: j['option_name'] as String?,
    durationMinutes: j['duration_minutes'] as int,
  );
}

List<TodayServiceItem> _services(Object? v) => [
  for (final s in (v as List<dynamic>? ?? const [])) TodayServiceItem.fromJson(s as Map<String, dynamic>),
];

/// Fields every Today booking item carries.
abstract class TodayBooking {
  String get bookingId;
  String get clientName;
  List<TodayServiceItem> get services;
  DateTime get startTimeUtc;
  DateTime get endTimeUtc;
  int get totalCents;
  String get status;
  String? get staffId;

  int get durationMinutes => services.fold(0, (a, s) => a + s.durationMinutes);
  String get serviceNames => services.map((s) => s.serviceName).join(', ');
  String get staffNames => services.map((s) => s.staffName).toSet().join(', ');
}

/// `PartnerTodayNeedsActionItem`: a booking request waiting for accept or decline.
@immutable
class NeedsActionItem implements TodayBooking {
  const NeedsActionItem({
    required this.bookingId,
    required this.clientName,
    required this.services,
    required this.startTimeUtc,
    required this.endTimeUtc,
    required this.totalCents,
    required this.status,
    required this.isReturningClient,
    required this.createdAt,
    this.clientAvatarUrl,
    this.expiresAt,
    this.bookingForName,
    this.locationType = 'salon',
  });

  @override
  final String bookingId;
  @override
  final String clientName;
  final String? clientAvatarUrl;
  @override
  final List<TodayServiceItem> services;
  @override
  final DateTime startTimeUtc;
  @override
  final DateTime endTimeUtc;
  @override
  final int totalCents;
  @override
  final String status;
  final DateTime? expiresAt;
  final bool isReturningClient;
  final String? bookingForName;
  final String locationType;
  final DateTime createdAt;

  /// The needs-action item has no staff of its own; the first service's staff stands in.
  @override
  String? get staffId => services.isEmpty ? null : services.first.staffId;

  @override
  int get durationMinutes => services.fold(0, (a, s) => a + s.durationMinutes);
  @override
  String get serviceNames => services.map((s) => s.serviceName).join(', ');
  @override
  String get staffNames => services.map((s) => s.staffName).toSet().join(', ');

  bool get isHomeVisit => locationType != 'salon';

  factory NeedsActionItem.fromJson(Map<String, dynamic> j) => NeedsActionItem(
    bookingId: j['booking_id'] as String,
    clientName: j['client_name'] as String,
    clientAvatarUrl: j['client_avatar_url'] as String?,
    services: _services(j['services']),
    startTimeUtc: _utc(j['start_time_utc']),
    endTimeUtc: _utc(j['end_time_utc']),
    totalCents: j['total_cents'] as int,
    status: j['status'] as String,
    expiresAt: j['expires_at'] == null ? null : _utc(j['expires_at']),
    isReturningClient: j['is_returning_client'] as bool,
    bookingForName: j['booking_for_name'] as String?,
    locationType: j['location_type'] as String? ?? 'salon',
    createdAt: _utc(j['created_at']),
  );
}

/// `PartnerTodayInChairItem`.
@immutable
class InChairItem implements TodayBooking {
  const InChairItem({
    required this.bookingId,
    required this.clientName,
    required this.services,
    required this.startTimeUtc,
    required this.endTimeUtc,
    required this.totalCents,
    required this.status,
    required this.elapsedMinutes,
    required this.remainingMinutes,
    this.staffId,
    this.staffName,
  });

  @override
  final String bookingId;
  @override
  final String clientName;
  @override
  final List<TodayServiceItem> services;
  @override
  final DateTime startTimeUtc;
  @override
  final DateTime endTimeUtc;
  @override
  final int totalCents;
  @override
  final String status;
  @override
  final String? staffId;
  final String? staffName;
  final int elapsedMinutes;
  final int remainingMinutes;

  @override
  int get durationMinutes => services.fold(0, (a, s) => a + s.durationMinutes);
  @override
  String get serviceNames => services.map((s) => s.serviceName).join(', ');
  @override
  String get staffNames => staffName ?? services.map((s) => s.staffName).toSet().join(', ');

  factory InChairItem.fromJson(Map<String, dynamic> j) => InChairItem(
    bookingId: j['booking_id'] as String,
    clientName: j['client_name'] as String,
    services: _services(j['services']),
    startTimeUtc: _utc(j['start_time_utc']),
    endTimeUtc: _utc(j['end_time_utc']),
    totalCents: j['total_cents'] as int,
    status: j['status'] as String,
    staffId: j['staff_id'] as String?,
    staffName: j['staff_name'] as String?,
    elapsedMinutes: j['elapsed_minutes'] as int,
    remainingMinutes: j['remaining_minutes'] as int,
  );
}

/// `PartnerTodayUpNextItem`.
@immutable
class UpNextItem implements TodayBooking {
  const UpNextItem({
    required this.bookingId,
    required this.clientName,
    required this.services,
    required this.startTimeUtc,
    required this.endTimeUtc,
    required this.totalCents,
    required this.status,
    required this.minutesUntilStart,
    this.staffId,
    this.staffName,
  });

  @override
  final String bookingId;
  @override
  final String clientName;
  @override
  final List<TodayServiceItem> services;
  @override
  final DateTime startTimeUtc;
  @override
  final DateTime endTimeUtc;
  @override
  final int totalCents;
  @override
  final String status;
  @override
  final String? staffId;
  final String? staffName;
  final int minutesUntilStart;

  @override
  int get durationMinutes => services.fold(0, (a, s) => a + s.durationMinutes);
  @override
  String get serviceNames => services.map((s) => s.serviceName).join(', ');
  @override
  String get staffNames => staffName ?? services.map((s) => s.staffName).toSet().join(', ');

  factory UpNextItem.fromJson(Map<String, dynamic> j) => UpNextItem(
    bookingId: j['booking_id'] as String,
    clientName: j['client_name'] as String,
    services: _services(j['services']),
    startTimeUtc: _utc(j['start_time_utc']),
    endTimeUtc: _utc(j['end_time_utc']),
    totalCents: j['total_cents'] as int,
    status: j['status'] as String,
    staffId: j['staff_id'] as String?,
    staffName: j['staff_name'] as String?,
    minutesUntilStart: j['minutes_until_start'] as int,
  );
}

/// `PartnerTodayStats`. Counts and revenue come from the API; the app does no money maths.
@immutable
class TodayStats {
  const TodayStats({
    this.totalBookingsToday = 0,
    this.completedToday = 0,
    this.revenueTodayCents = 0,
    this.cancellationsToday = 0,
    this.noShowsToday = 0,
    this.walkInsToday = 0,
  });

  final int totalBookingsToday;
  final int completedToday;
  final int revenueTodayCents;
  final int cancellationsToday;
  final int noShowsToday;
  final int walkInsToday;

  factory TodayStats.fromJson(Map<String, dynamic>? j) => j == null
      ? const TodayStats()
      : TodayStats(
          totalBookingsToday: j['total_bookings_today'] as int? ?? 0,
          completedToday: j['completed_today'] as int? ?? 0,
          revenueTodayCents: j['revenue_today_cents'] as int? ?? 0,
          cancellationsToday: j['cancellations_today'] as int? ?? 0,
          noShowsToday: j['no_shows_today'] as int? ?? 0,
          walkInsToday: j['walk_ins_today'] as int? ?? 0,
        );
}

/// `PartnerTodayOut`.
@immutable
class PartnerToday {
  const PartnerToday({
    required this.date,
    required this.timeZone,
    this.needsAction = const [],
    this.inChair = const [],
    this.upNext = const [],
    this.stats = const TodayStats(),
  });

  final String date;
  final String timeZone;
  final List<NeedsActionItem> needsAction;
  final List<InChairItem> inChair;
  final List<UpNextItem> upNext;
  final TodayStats stats;

  bool get isEmpty => needsAction.isEmpty && inChair.isEmpty && upNext.isEmpty && stats.totalBookingsToday == 0;

  factory PartnerToday.fromJson(Map<String, dynamic> j) => PartnerToday(
    date: j['date'] as String,
    timeZone: j['time_zone'] as String,
    needsAction: [
      for (final e in (j['needs_action'] as List<dynamic>? ?? const []))
        NeedsActionItem.fromJson(e as Map<String, dynamic>),
    ],
    inChair: [
      for (final e in (j['in_chair'] as List<dynamic>? ?? const [])) InChairItem.fromJson(e as Map<String, dynamic>),
    ],
    upNext: [
      for (final e in (j['up_next'] as List<dynamic>? ?? const [])) UpNextItem.fromJson(e as Map<String, dynamic>),
    ],
    stats: TodayStats.fromJson(j['stats'] as Map<String, dynamic>?),
  );

  PartnerToday copyWith({List<NeedsActionItem>? needsAction, List<InChairItem>? inChair, List<UpNextItem>? upNext}) =>
      PartnerToday(
        date: date,
        timeZone: timeZone,
        needsAction: needsAction ?? this.needsAction,
        inChair: inChair ?? this.inChair,
        upNext: upNext ?? this.upNext,
        stats: stats,
      );
}
