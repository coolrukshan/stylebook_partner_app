import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:stylebook_partner/features/booking_detail/application/booking_detail_controller.dart';
import 'package:stylebook_partner/features/booking_detail/data/booking_detail_repository.dart';
import 'package:stylebook_partner/features/booking_detail/data/models/booking_detail.dart';

import 'today_fakes.dart';

Map<String, dynamic> segmentJson({
  String service = 'Haircut & Blowdry',
  String staff = 'Dilan',
  String staffId = 'st-1',
  String start = '13:30',
  int minutes = 45,
  int price = 350000,
}) => {
  'service_id': 'sv-1',
  'service_name': service,
  'staff_id': staffId,
  'staff_name': staff,
  'start_time': start,
  'duration_minutes': minutes,
  'price_cents': price,
};

const kActionsByStatus = {
  'requested': ['accept', 'decline'],
  'confirmed': ['check_in', 'move', 'no_show', 'cancel'],
  'checked_in': ['start', 'no_show'],
  'in_service': ['complete'],
};

Map<String, dynamic> detailJson({
  String status = 'confirmed',
  List<String>? actions,
  String? client = 'Sarah Connor',
  List<Map<String, dynamic>>? segments,
  Map<String, dynamic> extra = const {},
}) => {
  'id': 'b-1',
  'reference_code': 'SB-ABC123',
  'user_id': 'cu-1',
  'status': status,
  'date': '2026-10-29',
  'start_time': '13:30',
  'total_cents': 350000,
  'deposit_cents': 100000,
  'cancellation_fee_cents': 0,
  'segments': segments ?? [segmentJson()],
  'notes': null,
  'patch_test_date': null,
  'allowed_actions': actions ?? kActionsByStatus[status] ?? <String>[],
  'location_type': 'salon',
  'visit_mode': 'single',
  'party_size': 1,
  'plan': null,
  'travel_fee_cents': 0,
  'address_snapshot': null,
  'patch_test_booking_id': null,
  'client_name': client,
  'client_is_account_holder': client != null,
  'client_avatar_url': null,
  'hair_type': null,
  'client_notes': null,
  'reference_photo_url': null,
  'payment_method': 'card',
  ...extra,
};

/// Each fetch pops the next result; the last one repeats. A result is JSON or an Object to throw.
class FakeBookingDetailRepository implements BookingDetailRepository {
  FakeBookingDetailRepository([List<Object>? results, this.client]) : results = results ?? [detailJson()];

  final List<Object> results;
  ClientSummary? client;
  var calls = 0;
  var clientCalls = 0;
  Future<void>? gate;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  @override
  Future<BookingDetail> fetch(String bookingId) async {
    final i = calls.clamp(0, results.length - 1);
    calls++;
    if (gate != null) await gate;
    final r = results[i];
    if (r is Map<String, dynamic>) return BookingDetail.fromJson(r);
    throw r;
  }

  @override
  Future<ClientSummary?> fetchClient(String userId) async {
    clientCalls++;
    return client;
  }
}

List<Override> bookingTestOverrides({
  FakeBookingDetailRepository? detail,
  FakeBookingActionsRepository? actions,
  FakeTodayRepository? today,
}) => [
  bookingDetailRepositoryProvider.overrideWithValue(detail ?? FakeBookingDetailRepository()),
  bookingPollIntervalProvider.overrideWithValue(null),
  ...todayTestOverrides(actions: actions, today: today),
];
