import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sb_core/sb_core.dart';
import 'package:stylebook_partner/features/auth/application/providers.dart';
import 'package:stylebook_partner/features/booking_detail/application/booking_detail_controller.dart';
import 'package:stylebook_partner/features/booking_detail/data/booking_detail_repository.dart';
import 'package:stylebook_partner/features/booking_detail/data/models/booking_action.dart';
import 'package:stylebook_partner/features/booking_detail/data/models/booking_detail.dart';
import 'package:stylebook_partner/features/today/application/today_controller.dart';

import '../../support/booking_fakes.dart';
import '../../support/today_fakes.dart';

SessionUser _user(Role role, {String? staffId}) =>
    SessionUser(id: 'u-1', fullName: 'Nimal', role: role, salonId: 's-1', salonName: 'Elegance', staffId: staffId);

class _Adapter implements HttpClientAdapter {
  _Adapter(this.respond);
  final ResponseBody Function(RequestOptions) respond;
  final paths = <String>[];
  @override
  Future<ResponseBody> fetch(RequestOptions options, _, _) async {
    paths.add(options.path);
    return respond(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _json(String body, int status) => ResponseBody.fromString(
  body,
  status,
  headers: {
    Headers.contentTypeHeader: ['application/json'],
  },
);

void main() {
  group('BookingDetail', () {
    test('parses client, segments and money', () {
      final b = BookingDetail.fromJson(detailJson(extra: {'hair_type': 'curly', 'client_notes': 'Short'}));
      expect(b.clientName, 'Sarah Connor');
      expect(b.segments.single.serviceName, 'Haircut & Blowdry');
      expect(b.startMinute, 13 * 60 + 30);
      expect(b.endMinute, 14 * 60 + 15);
      expect(b.date, DateTime(2026, 10, 29));
      expect(b.depositCents, 100000);
      expect(b.hairType, 'curly');
      expect(b.clientNotes, 'Short');
    });

    test('a split visit ends with its last step and keeps the plan', () {
      final steps = [segmentJson(), segmentJson(service: 'Colour', start: '15:00', minutes: 60)];
      final b = BookingDetail.fromJson(detailJson(segments: steps, extra: {'plan': steps, 'visit_mode': 'split'}));
      expect(b.endMinute, 16 * 60);
      expect(b.plan, hasLength(2));
    });

    test('a home visit address joins the known parts only', () {
      final b = BookingDetail.fromJson(
        detailJson(
          extra: {
            'location_type': 'home',
            'address_snapshot': {'line1': '12 Lake Rd', 'line2': null, 'city': 'Kandy', 'latitude': 7.1},
          },
        ),
      );
      expect(b.isHomeVisit, isTrue);
      expect(b.address, '12 Lake Rd, Kandy');
    });
  });

  group('visibleActions', () {
    // 9:00 on the salon's clock, before the 13:30 booking.
    List<BookingAction> visible(String status, Role role, {String? staffId}) => visibleActions(
      BookingDetail.fromJson(detailJson(status: status)),
      _user(role, staffId: staffId),
      salonNow: DateTime(2026, 10, 29, 9),
    );

    test('follows allowed_actions and ignores ones the app does not handle yet', () {
      expect(visible('requested', Role.owner), [BookingAction.accept, BookingAction.decline]);
      expect(visible('confirmed', Role.manager), [BookingAction.checkIn, BookingAction.move]);
      expect(visible('checked_in', Role.owner), [BookingAction.start]);
      expect(visible('in_service', Role.owner), [BookingAction.complete]);
      expect(visible('completed', Role.owner), isEmpty);
    });

    test('a specialist acts on their own booking only', () {
      expect(visible('confirmed', Role.specialist, staffId: 'st-1'), [BookingAction.checkIn]);
      expect(visible('confirmed', Role.specialist, staffId: 'st-9'), isEmpty);
    });

    test('a specialist without a staff id is left to the API', () {
      expect(visible('requested', Role.specialist), hasLength(2));
    });
  });

  group('BookingDetailRepository', () {
    test('reads the partner booking and treats an unknown client as none', () async {
      final adapter = _Adapter(
        (o) => o.path.contains('/clients/')
            ? _json('{"code":"NOT_FOUND","message":"x"}', 404)
            : _json(
                '{"id":"b-1","user_id":"cu-1","status":"confirmed","date":"2026-10-29","start_time":"13:30",'
                '"total_cents":1,"deposit_cents":0,"cancellation_fee_cents":0,"segments":[],'
                '"allowed_actions":[],"payment_method":"card"}',
                200,
              ),
      );
      final repo = BookingDetailRepository(dio: Dio()..httpClientAdapter = adapter);
      expect((await repo.fetch('b-1')).id, 'b-1');
      expect(await repo.fetchClient('cu-1'), isNull);
      expect(adapter.paths, ['/v1/partner/bookings/b-1', '/v1/partner/clients/cu-1']);
    });
  });

  group('BookingDetailController', () {
    late FakeBookingDetailRepository repo;
    late FakeBookingActionsRepository actions;
    late FakeTodayRepository today;
    late ProviderContainer c;
    final provider = bookingDetailProvider('b-1');

    Future<BookingDetailController> open(List<Object> results) async {
      repo = FakeBookingDetailRepository(results);
      actions = FakeBookingActionsRepository();
      today = FakeTodayRepository();
      c = ProviderContainer(
        overrides: [
          currentUserProvider.overrideWithValue(_user(Role.owner)),
          ...bookingTestOverrides(detail: repo, actions: actions, today: today),
        ],
      );
      addTearDown(c.dispose);
      c.listen(provider, (_, _) {});
      try {
        await c.read(provider.future);
      } catch (_) {}
      return c.read(provider.notifier);
    }

    BookingDetailState state() => c.read(provider).requireValue;

    test('a successful action shows the returned booking', () async {
      final n = await open([detailJson()]);
      actions.json = detailJson(status: 'checked_in');
      await n.perform(BookingAction.checkIn);
      expect(state().detail.status, 'checked_in');
      expect(state().busy, isNull);
      expect(state().updatedElsewhere, isFalse);
    });

    test('a double tap sends one request', () async {
      final n = await open([detailJson()]);
      final gate = Completer<void>();
      actions.gate = gate.future;
      actions.json = detailJson(status: 'checked_in');
      final first = n.perform(BookingAction.checkIn);
      final second = n.perform(BookingAction.checkIn);
      gate.complete();
      await Future.wait([first, second]);
      expect(actions.calls, hasLength(1));
    });

    test('a retry after a network failure reuses the idempotency key', () async {
      final n = await open([detailJson()]);
      actions.error = ApiError.server('down', 500);
      await n.perform(BookingAction.checkIn);
      await n.perform(BookingAction.checkIn);
      expect(actions.calls[0].key, actions.calls[1].key);
      expect(state().failure, 'down');
    });

    test('a 409 reloads and keeps the message', () async {
      final n = await open([detailJson(), detailJson(status: 'cancelled')]);
      actions.error = const ApiError(message: 'Already cancelled', code: 'INVALID_TRANSITION', status: 409);
      await n.perform(BookingAction.checkIn);
      expect(state().detail.status, 'cancelled');
      expect(state().failure, 'Already cancelled');
    });

    test('a change seen on refresh is marked as updated', () async {
      final n = await open([detailJson(), detailJson(status: 'cancelled')]);
      await n.reload();
      expect(state().updatedElsewhere, isTrue);
    });

    test('a refresh that started before an action cannot undo it', () async {
      final n = await open([detailJson()]);
      final gate = Completer<void>();
      repo.gate = gate.future;
      final slow = n.reload();
      repo.gate = null;
      actions.json = detailJson(status: 'checked_in');
      await n.perform(BookingAction.checkIn);
      gate.complete();
      await slow;
      expect(state().detail.status, 'checked_in');
      expect(c.read(bookingDetailCacheProvider).values.single.status, 'checked_in');
    });

    test('an older refresh that answers last is dropped', () async {
      final n = await open([detailJson(), detailJson(), detailJson(status: 'cancelled')]);
      final gate = Completer<void>();
      repo.gate = gate.future;
      final older = n.reload();
      repo.gate = null;
      await n.reload();
      gate.complete();
      await older;
      expect(state().detail.status, 'cancelled');
    });

    test('the error and the Updated note go away on the next refresh', () async {
      final n = await open([detailJson(), detailJson(status: 'cancelled')]);
      await n.reload();
      expect(state().updatedElsewhere, isTrue);
      actions.error = ApiError.server('down', 500);
      await n.perform(BookingAction.checkIn);
      expect(state().failure, 'down');
      await n.reload();
      expect(state().failure, isNull);
      expect(state().updatedElsewhere, isFalse);
    });

    for (final (name, error) in [
      ('a conflict', const ApiError(message: 'x', code: 'INVALID_TRANSITION', status: 409)),
      ('a lost response', ApiError.server('x', 500)),
    ]) {
      test('$name refreshes Today, which may be out of date', () async {
        final n = await open([detailJson()]);
        c.listen(todayControllerProvider, (_, _) {});
        await c.read(todayControllerProvider.future);
        actions.error = error;
        await n.perform(BookingAction.checkIn);
        await pumpEventQueue();
        expect(today.calls, 2);
      });
    }

    test('a refresh during the refetch after a conflict keeps the reason', () async {
      final n = await open([detailJson(), detailJson(status: 'cancelled')]);
      actions.error = const ApiError(message: 'Already cancelled', code: 'INVALID_TRANSITION', status: 409);
      final gate = Completer<void>();
      repo.gate = gate.future;
      final action = n.perform(BookingAction.checkIn);
      await pumpEventQueue();
      repo.gate = null;
      await n.reload();
      gate.complete();
      await action;
      expect(state().detail.status, 'cancelled');
      expect(state().failure, 'Already cancelled');
      expect(state().updatedElsewhere, isFalse);
    });

    for (final status in [403, 404]) {
      test('a $status removes the offline copy', () async {
        final n = await open([detailJson(), ApiError(message: 'x', code: 'X', status: status)]);
        await n.reload();
        expect(c.read(bookingDetailCacheProvider), isEmpty);
      });
    }

    test('offline keeps the last answer and marks it stale', () async {
      final n = await open([detailJson(), const ApiError(message: 'off', code: 'OFFLINE', isOffline: true)]);
      await n.reload();
      expect(state().isStale, isTrue);
      expect(state().detail.status, 'confirmed');
    });
  });
}
