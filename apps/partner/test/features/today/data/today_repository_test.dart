import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sb_core/sb_core.dart';
import 'package:stylebook_partner/features/booking_detail/data/booking_actions_repository.dart';
import 'package:stylebook_partner/features/booking_detail/data/models/booking_action.dart';
import 'package:stylebook_partner/features/today/data/today_repository.dart';

import '../../../support/today_fakes.dart';

/// Dio adapter that records requests and answers with a scripted response.
class _Adapter implements HttpClientAdapter {
  _Adapter(this.respond);
  final ResponseBody Function(RequestOptions) respond;
  final requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return respond(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _json(String body, [int status = 200]) => ResponseBody.fromString(
  body,
  status,
  headers: {
    Headers.contentTypeHeader: [Headers.jsonContentType],
  },
);

void main() {
  test('fetch sends no query by default and parses the body', () async {
    final a = _Adapter((_) => _json('{"date":"2026-10-29","time_zone":"Asia/Colombo"}'));
    final repo = TodayRepository(dio: Dio()..httpClientAdapter = a);
    final t = await repo.fetch();
    expect(t.date, '2026-10-29');
    expect(a.requests.single.path, '/v1/partner/today');
    expect(a.requests.single.queryParameters, isEmpty);
  });

  test('fetch sends staff_id and date only when given', () async {
    final a = _Adapter((_) => _json('{"date":"2026-10-29","time_zone":"Asia/Colombo"}'));
    await TodayRepository(dio: Dio()..httpClientAdapter = a).fetch(staffId: 'st-9', date: DateTime(2026, 10, 29));
    expect(a.requests.single.queryParameters, {'staff_id': 'st-9', 'date': '2026-10-29'});
  });

  test('a failure surfaces as ApiError', () async {
    final a = _Adapter((_) => _json('{"message":"nope","code":"X"}', 403));
    final repo = TodayRepository(dio: Dio()..httpClientAdapter = a);
    await expectLater(repo.fetch(), throwsA(isA<ApiError>().having((e) => e.code, 'code', 'X')));
    expect(a.requests, hasLength(1)); // no second call from our code (OTP_REQUIRED is the interceptor's job)
  });

  test('BookingAction wire strings live in one table', () {
    expect(
      {for (final a in BookingAction.values) a: a.wire},
      {
        BookingAction.accept: 'accept',
        BookingAction.decline: 'decline',
        BookingAction.checkIn: 'check_in',
        BookingAction.start: 'start',
        BookingAction.complete: 'complete',
      },
    );
  });

  test('perform posts the wire action with the caller idempotency key and no body', () async {
    final a = _Adapter((_) => _json('{"id":"b-1","status":"confirmed"}'));
    final repo = BookingActionsRepository(dio: Dio()..httpClientAdapter = a);
    final r = await repo.perform('b-1', BookingAction.accept, idempotencyKey: 'key-1');
    expect(r.status, 'confirmed');
    final req = a.requests.single;
    expect(req.method, 'POST');
    expect(req.path, '/v1/partner/bookings/b-1/accept');
    expect(req.headers['Idempotency-Key'], 'key-1');
    expect(req.data, isNull);
  });

  test('decline sends the reason only when the contract supports it', () async {
    final a = _Adapter((_) => _json('{"id":"b-1","status":"declined"}'));
    await BookingActionsRepository(dio: Dio()..httpClientAdapter = a)
        .perform('b-1', BookingAction.decline, reason: 'Fully booked', idempotencyKey: 'k');
    expect(a.requests.last.data, isNull);
    await BookingActionsRepository(
      dio: Dio()..httpClientAdapter = a,
      declineReasonSupported: true,
    ).perform('b-1', BookingAction.decline, reason: 'Fully booked', idempotencyKey: 'k');
    expect(a.requests.last.data, {'reason': 'Fully booked'});
  });

  test('perform maps a 409 to ApiError with status', () async {
    final a = _Adapter((_) => _json('{"message":"already handled","code":"CONFLICT"}', 409));
    final repo = BookingActionsRepository(dio: Dio()..httpClientAdapter = a);
    await expectLater(
      repo.perform('b-1', BookingAction.accept, idempotencyKey: 'k'),
      throwsA(isA<ApiError>().having((e) => e.status, 'status', 409)),
    );
  });

  test('fixture helper sanity', () => expect(kNow.isUtc, isTrue));
}
