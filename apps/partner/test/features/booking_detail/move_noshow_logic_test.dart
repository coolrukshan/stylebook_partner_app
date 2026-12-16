import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sb_core/sb_core.dart';
import 'package:stylebook_partner/features/auth/application/providers.dart';
import 'package:stylebook_partner/features/booking_detail/application/booking_detail_controller.dart';
import 'package:stylebook_partner/features/booking_detail/data/booking_actions_repository.dart';
import 'package:stylebook_partner/features/booking_detail/data/messaging_repository.dart';
import 'package:stylebook_partner/features/booking_detail/data/models/booking_action.dart';
import 'package:stylebook_partner/features/booking_detail/data/models/booking_detail.dart';
import 'package:stylebook_partner/features/booking_detail/data/models/move_request.dart';
import 'package:stylebook_partner/features/booking_detail/data/salon_info_repository.dart';
import 'package:stylebook_partner/shared/availability/availability_repository.dart';

import '../../support/booking_fakes.dart';
import '../../support/today_fakes.dart';

class _Adapter implements HttpClientAdapter {
  _Adapter(this.body);
  final Object body;
  final requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(RequestOptions options, _, _) async {
    requests.add(options);
    return ResponseBody.fromString(
      jsonEncode(body),
      200,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

Dio _dio(_Adapter a) => Dio()..httpClientAdapter = a;

SessionUser _user(Role role, {String? staffId, String id = 'u-1'}) =>
    SessionUser(id: id, fullName: 'Nimal', role: role, salonId: 's-1', salonName: 'Elegance', staffId: staffId);

BookingDetail _booking({
  String status = 'confirmed',
  List<Map<String, dynamic>>? segments,
  Map<String, dynamic> extra = const {},
}) => BookingDetail.fromJson(detailJson(status: status, segments: segments, extra: extra));

final _before = DateTime(2026, 10, 29, 13, 29);
final _after = DateTime(2026, 10, 29, 13, 30);

void main() {
  group('visibleActions for move and no-show', () {
    List<BookingAction> visible(BookingDetail b, DateTime now, {Role role = Role.owner}) =>
        visibleActions(b, _user(role), salonNow: now);

    test('no-show waits for the start time', () {
      expect(visible(_booking(), _before), isNot(contains(BookingAction.noShow)));
      expect(visible(_booking(), _after), contains(BookingAction.noShow));
      expect(visible(_booking(status: 'checked_in'), _after), contains(BookingAction.noShow));
    });

    test('a specialist gets neither', () {
      expect(visible(_booking(), _after, role: Role.specialist), [BookingAction.checkIn]);
    });

    test('nothing the API does not allow', () {
      final b = BookingDetail.fromJson(detailJson(actions: ['check_in']));
      expect(visible(b, _after), [BookingAction.checkIn]);
    });

    test('move is for one person, one specialist, back to back, at the salon', () {
      final consecutive = [segmentJson(), segmentJson(start: '14:15', minutes: 30)];
      final gap = [segmentJson(), segmentJson(start: '15:00', minutes: 30)];
      final two = [segmentJson(), segmentJson(staffId: 'st-2', start: '14:15')];
      bool movable(BookingDetail b) => visible(b, _before).contains(BookingAction.move);

      expect(movable(_booking()), isTrue);
      expect(movable(_booking(segments: consecutive)), isTrue);
      expect(movable(_booking(segments: gap)), isFalse);
      expect(movable(_booking(segments: two)), isFalse);
      expect(movable(_booking(segments: const [])), isFalse);
      expect(movable(_booking(extra: {'location_type': 'home'})), isFalse);
      expect(movable(_booking(extra: {'party_size': 2})), isFalse);
      expect(movable(_booking(extra: {'visit_mode': 'split'})), isFalse);
    });

    test('message needs the client to hold the account, and not to be me', () {
      expect(canMessage(_booking(), _user(Role.owner)), isTrue);
      expect(canMessage(_booking(extra: {'client_is_account_holder': false}), _user(Role.owner)), isFalse);
      expect(canMessage(_booking(), _user(Role.owner, id: 'cu-1')), isFalse);
      expect(canMessage(_booking(), _user(Role.specialist, staffId: 'st-1')), isTrue);
      expect(canMessage(_booking(), _user(Role.specialist, staffId: 'st-9')), isFalse);
      expect(canMessage(_booking(), null), isFalse);
    });
  });

  group('repositories', () {
    test('move posts the new date, time and specialist', () async {
      final a = _Adapter({'id': 'b-1', 'status': 'confirmed'});
      await BookingActionsRepository(dio: _dio(a)).perform(
        'b-1',
        BookingAction.move,
        move: MoveRequest(date: DateTime(2026, 11, 5), startMinute: 9 * 60 + 5, staffId: 'st-2'),
        idempotencyKey: 'k',
      );
      expect(a.requests.single.path, '/v1/partner/bookings/b-1/move');
      expect(a.requests.single.data, {'new_date': '2026-11-05', 'new_start_time': '09:05', 'new_staff_id': 'st-2'});
    });

    test('a move with the same specialist leaves the staff out', () async {
      final a = _Adapter({'id': 'b-1', 'status': 'confirmed'});
      await BookingActionsRepository(dio: _dio(a)).perform(
        'b-1',
        BookingAction.move,
        move: MoveRequest(date: DateTime(2026, 11, 5), startMinute: 600),
        idempotencyKey: 'k',
      );
      expect(a.requests.single.data, {'new_date': '2026-11-05', 'new_start_time': '10:00'});
    });

    test('no-show confirms the fee', () async {
      final a = _Adapter({'id': 'b-1', 'status': 'no_show'});
      await BookingActionsRepository(dio: _dio(a)).perform('b-1', BookingAction.noShow, idempotencyKey: 'k');
      expect(a.requests.single.path, '/v1/partner/bookings/b-1/no_show');
      expect(a.requests.single.data, {'confirm_fee': true});
    });

    test('slots ask for one specialist and one selection per service', () async {
      final a = _Adapter({
        'slots': [
          {'start_time': '14:30', 'duration_minutes': 45, 'staff_id': 'st-1'},
        ],
      });
      final slots = await AvailabilityRepository(dio: _dio(a))
          .slots(salonId: 's-1', staffId: 'st-1', date: DateTime(2026, 11, 5), serviceIds: ['sv-1', 'sv-2']);
      expect(a.requests.single.path, '/v1/availability/slots');
      expect(a.requests.single.data, {
        'salon_id': 's-1',
        'staff_id': 'st-1',
        'date': '2026-11-05',
        'mode': 'single',
        'services': [
          {'service_id': 'sv-1'},
          {'service_id': 'sv-2'},
        ],
      });
      expect(slots.single.startMinute, 14 * 60 + 30);
      expect(slots.single.durationMinutes, 45);
    });

    test('the no-show percent and staff list come from the salon', () async {
      final a = _Adapter({
        'booking_rules': {'no_show_fee_percent': 40},
      });
      expect(await SalonInfoRepository(dio: _dio(a)).noShowFeePercent(), 40);
      expect(a.requests.single.path, '/v1/partner/settings');

      final b = _Adapter({
        'items': [
          {'id': 'st-1', 'full_name': 'Dilan'},
        ],
        'next_cursor': null,
      });
      final staff = await SalonInfoRepository(dio: _dio(b)).staff();
      expect(staff.single.name, 'Dilan');
      expect(b.requests.single.path, '/v1/partner/staff');
    });

    test('threads and messages use the chat routes', () async {
      final open = _Adapter({'id': 't-1'});
      expect(await MessagingRepository(dio: _dio(open)).openThread(salonId: 's-1', userId: 'cu-1'), 't-1');
      expect(open.requests.single.path, '/v1/threads');
      expect(open.requests.single.data, {'salon_id': 's-1', 'user_id': 'cu-1'});

      final message = {
        'id': 'm-1',
        'content': 'Hi',
        'sender_role': 'client',
        'sender_id': 'cu-1',
        'sender_name': 'Sarah',
        'created_at': '2026-10-29T03:00:00Z',
        'is_system': false,
      };
      final list = _Adapter({
        'items': [message],
        'next_cursor': 'c2',
      });
      final page = await MessagingRepository(dio: _dio(list)).messages('t-1', cursor: 'c1');
      expect(list.requests.single.path, '/v1/threads/t-1/messages');
      expect(list.requests.single.queryParameters, {'cursor': 'c1'});
      expect(page.items.single.content, 'Hi');
      expect(page.nextCursor, 'c2');

      final send = _Adapter(message);
      await MessagingRepository(dio: _dio(send)).send('t-1', content: 'Hi', idempotencyKey: 'key-9');
      expect(send.requests.single.data, {'content': 'Hi', 'msg_type': 'text', 'idempotency_key': 'key-9'});
    });
  });

  group('controller', () {
    late FakeBookingActionsRepository actions;
    late ProviderContainer c;
    final provider = bookingDetailProvider('b-1');

    Future<BookingDetailController> open(List<Object> results) async {
      actions = FakeBookingActionsRepository();
      c = ProviderContainer(
        overrides: [
          currentUserProvider.overrideWithValue(_user(Role.owner)),
          ...bookingTestOverrides(detail: FakeBookingDetailRepository(results), actions: actions),
        ],
      );
      addTearDown(c.dispose);
      c.listen(provider, (_, _) {});
      await c.read(provider.future);
      return c.read(provider.notifier);
    }

    final move = MoveRequest(date: DateTime(2026, 10, 29), startMinute: 870);
    const offline = ApiError(message: 'off', code: 'OFFLINE', isOffline: true);

    test('a move shows the returned booking and reports success', () async {
      final n = await open([detailJson()]);
      actions.json = detailJson(extra: {'start_time': '14:30'});
      expect(await n.perform(BookingAction.move, move: move), isTrue);
      expect(c.read(provider).requireValue.detail.startMinute, 870);
      expect(actions.moves.single, move);
    });

    test('a taken slot keeps the booking and says why', () async {
      final n = await open([detailJson()]);
      actions.error = const ApiError(message: 'Slot is already taken', code: 'SLOT_TAKEN', status: 409);
      expect(await n.perform(BookingAction.move, move: move), isFalse);
      expect(c.read(provider).requireValue.failure, 'Slot is already taken');
    });

    test('a 422 on move is shown as a failure, not a reason error', () async {
      final n = await open([detailJson()]);
      actions.error = const ApiError(message: 'Invalid staff member', status: 422);
      await n.perform(BookingAction.move, move: move);
      expect(c.read(provider).requireValue.failure, 'Invalid staff member');
      expect(c.read(provider).requireValue.fieldError, isNull);
    });

    test('a different time is a different attempt', () async {
      final n = await open([detailJson()]);
      actions.error = ApiError.server('down', 500);
      await n.perform(BookingAction.move, move: move);
      await n.perform(BookingAction.move, move: move);
      await n.perform(BookingAction.move, move: MoveRequest(date: DateTime(2026, 10, 30), startMinute: 870));
      expect(actions.calls[0].key, actions.calls[1].key);
      expect(actions.calls[2].key, isNot(actions.calls[0].key));
    });

    test('a change of specialist alone counts as an update', () async {
      final n = await open([
        detailJson(),
        detailJson(
          segments: [segmentJson(staff: 'Kasun', staffId: 'st-2')],
        ),
      ]);
      await n.reload();
      expect(c.read(provider).requireValue.updatedElsewhere, isTrue);
    });

    for (final (status, cached) in [(404, false), (403, true)]) {
      test('an action answering $status ${cached ? 'keeps' : 'removes'} the offline copy', () async {
        final n = await open([detailJson(), offline]);
        actions.error = ApiError(message: 'x', code: 'X', status: status);
        await n.perform(BookingAction.checkIn);
        expect(c.read(bookingDetailCacheProvider).isNotEmpty, cached);
      });
    }
  });
}
