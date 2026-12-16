import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:stylebook_partner/features/booking_detail/application/booking_detail_controller.dart';
import 'package:stylebook_partner/features/booking_detail/application/message_controller.dart';
import 'package:stylebook_partner/features/booking_detail/application/move_providers.dart';
import 'package:stylebook_partner/features/booking_detail/data/booking_detail_repository.dart';
import 'package:stylebook_partner/features/booking_detail/data/messaging_repository.dart';
import 'package:stylebook_partner/features/booking_detail/data/salon_info_repository.dart';
import 'package:stylebook_partner/shared/availability/availability_repository.dart';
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

List<FreeSlot> freeSlots(List<int> minutes, {int duration = 45}) => [
  for (final m in minutes) FreeSlot(startMinute: m, durationMinutes: duration),
];

typedef SlotCall = ({String salonId, String staffId, DateTime date, List<String> serviceIds});

/// Each call pops the next result; the last repeats. A result is a slot list or an Object to throw.
class FakeAvailabilityRepository implements AvailabilityRepository {
  FakeAvailabilityRepository([List<Object>? results])
    : results =
          results ??
          [
            freeSlots([11 * 60 + 30, 14 * 60 + 30, 16 * 60]),
          ];

  final List<Object> results;
  final calls = <SlotCall>[];
  Future<void>? gate;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  @override
  Future<List<FreeSlot>> slots({
    required String salonId,
    required String staffId,
    required DateTime date,
    required List<String> serviceIds,
  }) async {
    final i = calls.length.clamp(0, results.length - 1);
    calls.add((salonId: salonId, staffId: staffId, date: date, serviceIds: serviceIds));
    if (gate != null) await gate;
    final r = results[i];
    if (r is List<FreeSlot>) return r;
    throw r;
  }
}

class FakeSalonInfoRepository implements SalonInfoRepository {
  FakeSalonInfoRepository({this.percent = 50, List<StaffOption>? staffList})
    : staffList = staffList ?? const [StaffOption(id: 'st-1', name: 'Dilan'), StaffOption(id: 'st-2', name: 'Kasun')];

  /// An int, or an Object to throw.
  Object percent;
  final List<StaffOption> staffList;
  var percentCalls = 0;
  var staffCalls = 0;
  Future<void>? gate;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  @override
  Future<int> noShowFeePercent() async {
    percentCalls++;
    if (gate != null) await gate;
    final p = percent;
    if (p is int) return p;
    throw p;
  }

  @override
  Future<List<StaffOption>> staff() async {
    staffCalls++;
    return staffList;
  }
}

ChatMessage chatMessage(
  String id,
  String text, {
  String role = 'client',
  String? senderId,
  String? name,
  int minute = 0,
}) => ChatMessage(
  id: id,
  content: text,
  senderRole: role,
  senderId: senderId,
  senderName: name,
  createdAt: DateTime.utc(2026, 10, 29, 3, minute),
);

class FakeMessagingRepository implements MessagingRepository {
  Object? openError;
  Object? listError;
  Object? sendError;

  /// Pages by cursor; null is the newest page.
  Map<String?, MessagePage> pages = {null: const MessagePage([], null)};
  final opened = <({String salonId, String userId})>[];
  final listed = <String?>[];
  final sent = <({String content, String key})>[];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  @override
  Future<String> openThread({required String salonId, required String userId}) async {
    opened.add((salonId: salonId, userId: userId));
    if (openError != null) throw openError!;
    return 't-1';
  }

  @override
  Future<MessagePage> messages(String threadId, {String? cursor}) async {
    listed.add(cursor);
    if (listError != null) throw listError!;
    return pages[cursor]!;
  }

  @override
  Future<ChatMessage> send(String threadId, {required String content, required String idempotencyKey}) async {
    sent.add((content: content, key: idempotencyKey));
    if (sendError != null) throw sendError!;
    return chatMessage('m-${sent.length}', content, role: 'salon', senderId: 'u-1', minute: 30);
  }
}

List<Override> bookingTestOverrides({
  FakeBookingDetailRepository? detail,
  FakeBookingActionsRepository? actions,
  FakeTodayRepository? today,
  FakeAvailabilityRepository? availability,
  FakeSalonInfoRepository? salonInfo,
  FakeMessagingRepository? messaging,
  Duration? messagePoll,
  DateTime? now,
}) => [
  bookingDetailRepositoryProvider.overrideWithValue(detail ?? FakeBookingDetailRepository()),
  bookingPollIntervalProvider.overrideWithValue(null),
  availabilityRepositoryProvider.overrideWithValue(availability ?? FakeAvailabilityRepository()),
  salonInfoRepositoryProvider.overrideWithValue(salonInfo ?? FakeSalonInfoRepository()),
  messagingRepositoryProvider.overrideWithValue(messaging ?? FakeMessagingRepository()),
  messagePollIntervalProvider.overrideWithValue(messagePoll),
  ...todayTestOverrides(actions: actions, today: today, now: now),
];
