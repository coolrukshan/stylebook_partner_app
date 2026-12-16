import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:sb_core/sb_core.dart';
import 'package:sb_ui/sb_ui.dart';

import '../../support/booking_fakes.dart';
import '../../support/today_fakes.dart';
import 'booking_sheet_test.dart' show pumpBooking;

/// 2:00 PM on the salon's clock: the 1:30 PM booking has started.
final _started = DateTime.utc(2026, 10, 29, 8, 30);

const _specialist = SessionUser(
  id: 'u-2',
  fullName: 'Dilan',
  role: Role.specialist,
  salonId: 's-1',
  salonName: 'Elegance',
  staffId: 'st-1',
);

Finder _secondary(String label) => find.widgetWithText(SbSecondaryButton, label);
Finder _chip(String label) => find.widgetWithText(SbChoiceChip, label);
Finder _primary(String label) => find.widgetWithText(SbPrimaryButton, label);
Finder get _confirmNoShow => find.widgetWithText(SbDangerButton, 'Confirm no-show');

Future<void> _resume(WidgetTester tester) async {
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  group('roles', () {
    testWidgets('the owner has Move, Message and No-show, and no Call', (tester) async {
      await pumpBooking(tester, repo: FakeBookingDetailRepository(), now: _started);
      expect(_secondary('Move'), findsOneWidget);
      expect(_secondary('Message'), findsOneWidget);
      expect(_secondary('No-show'), findsOneWidget);
      expect(_secondary('Call'), findsNothing);
      for (final label in ['Move', 'Message', 'No-show']) {
        expect(tester.getSize(_secondary(label)).height, greaterThanOrEqualTo(SbTokens.minTouch));
      }
    });

    testWidgets('a specialist has Message only', (tester) async {
      await pumpBooking(tester, repo: FakeBookingDetailRepository(), now: _started, user: _specialist);
      expect(_secondary('Move'), findsNothing);
      expect(_secondary('No-show'), findsNothing);
      expect(_secondary('Message'), findsOneWidget);
    });

    testWidgets('a walk-in cannot be messaged', (tester) async {
      await pumpBooking(tester, repo: FakeBookingDetailRepository([detailJson(client: null)]));
      expect(_secondary('Message'), findsNothing);
    });

    testWidgets('offline disables Move, No-show and Message', (tester) async {
      final repo = FakeBookingDetailRepository([
        detailJson(),
        const ApiError(message: 'off', code: 'OFFLINE', isOffline: true),
      ]);
      await pumpBooking(tester, repo: repo, now: _started);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      for (final label in ['Move', 'Message', 'No-show']) {
        expect(tester.widget<SbSecondaryButton>(_secondary(label)).onPressed, isNull);
      }
    });
  });

  group('move', () {
    testWidgets('shows the API times only and moves to the chosen one', (tester) async {
      final availability = FakeAvailabilityRepository();
      final actions = FakeBookingActionsRepository()
        ..json = detailJson(
          segments: [segmentJson(start: '14:30')],
          extra: {'start_time': '14:30'},
        );
      await pumpBooking(tester, repo: FakeBookingDetailRepository(), availability: availability, actions: actions);
      expect(availability.calls, isEmpty);
      await _tap(tester, _secondary('Move'));
      expect(find.text('Free times for Dilan today'), findsOneWidget);
      expect(find.byType(SbChoiceChip), findsNWidgets(3));
      final call = availability.calls.single;
      expect((call.salonId, call.staffId, call.date), ('s-1', 'st-1', DateTime(2026, 10, 29)));
      expect(call.serviceIds, ['sv-1']);
      expect(tester.widget<SbPrimaryButton>(_primary('Move booking')).onPressed, isNull);
      await _tap(tester, _chip('2:30 PM'));
      await _tap(tester, _primary('Move booking'));
      expect(actions.moves.single!.startMinute, 14 * 60 + 30);
      expect(actions.moves.single!.date, DateTime(2026, 10, 29));
      expect(actions.moves.single!.staffId, isNull);
      expect(find.text('Booking moved'), findsOneWidget);
      expect(find.byType(SbChoiceChip), findsNothing);
      expect(find.textContaining('2:30 PM - 3:15 PM'), findsOneWidget);
    });

    testWidgets('loading shows placeholders, then Back closes', (tester) async {
      final gate = Completer<void>();
      final availability = FakeAvailabilityRepository()..gate = gate.future;
      await pumpBooking(tester, repo: FakeBookingDetailRepository(), availability: availability);
      await tester.tap(_secondary('Move'));
      await tester.pump();
      expect(find.byType(SbSkeleton), findsWidgets);
      gate.complete();
      await tester.pumpAndSettle();
      await _tap(tester, _secondary('Back'));
      expect(find.byType(SbChoiceChip), findsNothing);
    });

    testWidgets('no free times offers another day, which asks the API again', (tester) async {
      final availability = FakeAvailabilityRepository([
        freeSlots([]),
        freeSlots([600]),
      ]);
      await pumpBooking(tester, repo: FakeBookingDetailRepository(), availability: availability);
      await _tap(tester, _secondary('Move'));
      expect(find.text('No free times left today. Pick another day'), findsOneWidget);
      await _tap(tester, find.widgetWithText(SbTextLink, 'Pick another day'));
      await tester.tap(find.text('30'));
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(availability.calls.last.date, DateTime(2026, 10, 30));
      expect(find.text('Free times for Dilan on Fri 30 Oct'), findsOneWidget);
      expect(_chip('10:00 AM'), findsOneWidget);
    });

    testWidgets('a load error offers Retry', (tester) async {
      final availability = FakeAvailabilityRepository([
        ApiError.server('Server down', 500),
        freeSlots([600]),
      ]);
      await pumpBooking(tester, repo: FakeBookingDetailRepository(), availability: availability);
      await _tap(tester, _secondary('Move'));
      expect(find.text('Server down'), findsOneWidget);
      await _tap(tester, find.text('Retry'));
      expect(_chip('10:00 AM'), findsOneWidget);
    });

    testWidgets('a taken time shows the message and reloads the times', (tester) async {
      final availability = FakeAvailabilityRepository([
        freeSlots([600]),
        freeSlots([660]),
      ]);
      final actions = FakeBookingActionsRepository()
        ..error = const ApiError(message: 'Slot is already taken', code: 'SLOT_TAKEN', status: 409);
      await pumpBooking(tester, repo: FakeBookingDetailRepository(), availability: availability, actions: actions);
      await _tap(tester, _secondary('Move'));
      await _tap(tester, _chip('10:00 AM'));
      await _tap(tester, _primary('Move booking'));
      expect(find.text('Slot is already taken'), findsOneWidget);
      expect(_chip('10:00 AM'), findsNothing);
      expect(_chip('11:00 AM'), findsOneWidget);
      expect(tester.widget<SbPrimaryButton>(_primary('Move booking')).onPressed, isNull);
    });

    testWidgets('times too short for the booking are not offered', (tester) async {
      final availability = FakeAvailabilityRepository([
        freeSlots([600], duration: 30),
      ]);
      await pumpBooking(tester, repo: FakeBookingDetailRepository(), availability: availability);
      await _tap(tester, _secondary('Move'));
      expect(find.byType(SbChoiceChip), findsNothing);
      expect(find.textContaining('add-ons or options'), findsOneWidget);
    });

    testWidgets('a specialist changed elsewhere is not moved back', (tester) async {
      final repo = FakeBookingDetailRepository([
        detailJson(),
        detailJson(
          segments: [segmentJson(staff: 'Kasun', staffId: 'st-2')],
        ),
      ]);
      final availability = FakeAvailabilityRepository();
      final actions = FakeBookingActionsRepository()..json = detailJson();
      await pumpBooking(tester, repo: repo, availability: availability, actions: actions);
      await _tap(tester, _secondary('Move'));
      await _resume(tester);
      expect(find.text('Free times for Kasun today'), findsOneWidget);
      expect(availability.calls.last.staffId, 'st-2');
      await _tap(tester, _chip('4:00 PM'));
      await _tap(tester, _primary('Move booking'));
      expect(actions.moves.single!.staffId, isNull);
    });

    testWidgets('a move that finishes late leaves a message draft alone', (tester) async {
      final gate = Completer<void>();
      final actions = FakeBookingActionsRepository()
        ..gate = gate.future
        ..json = detailJson(
          segments: [segmentJson(start: '14:30')],
          extra: {'start_time': '14:30'},
        );
      await pumpBooking(tester, repo: FakeBookingDetailRepository(), actions: actions, size: const Size(1280, 900));
      await _tap(tester, _secondary('Move'));
      await _tap(tester, _chip('2:30 PM'));
      await tester.ensureVisible(_primary('Move booking'));
      await tester.tap(_primary('Move booking'));
      await tester.pump();
      await tester.ensureVisible(_secondary('Message'));
      await tester.tap(_secondary('Message'));
      await tester.pump();
      await tester.pump();
      await tester.enterText(find.byType(TextFormField), 'Half written');
      gate.complete();
      await tester.pumpAndSettle();
      expect(find.text('Booking moved'), findsOneWidget);
      expect(find.text('Half written'), findsOneWidget);
    });

    testWidgets('the moved note goes with the next action', (tester) async {
      final actions = FakeBookingActionsRepository()..json = detailJson();
      await pumpBooking(tester, repo: FakeBookingDetailRepository(), actions: actions);
      await _tap(tester, _secondary('Move'));
      await _tap(tester, _chip('2:30 PM'));
      await _tap(tester, _primary('Move booking'));
      expect(find.text('Booking moved'), findsOneWidget);
      actions.json = detailJson(status: 'checked_in');
      await _tap(tester, _primary('Check in'));
      expect(find.text('Booking moved'), findsNothing);
    });

    testWidgets('a wide screen can move to another specialist', (tester) async {
      final availability = FakeAvailabilityRepository();
      final actions = FakeBookingActionsRepository()..json = detailJson();
      await pumpBooking(
        tester,
        repo: FakeBookingDetailRepository(),
        availability: availability,
        actions: actions,
        size: const Size(1280, 900),
      );
      await _tap(tester, _secondary('Move'));
      await _tap(tester, _chip('Kasun'));
      expect(availability.calls.last.staffId, 'st-2');
      expect(find.text('Free times for Kasun today'), findsOneWidget);
      await _tap(tester, _chip('4:00 PM'));
      await _tap(tester, _primary('Move booking'));
      expect(actions.moves.single!.staffId, 'st-2');
    });

    testWidgets('a phone has no specialist selector', (tester) async {
      final salon = FakeSalonInfoRepository();
      await pumpBooking(tester, repo: FakeBookingDetailRepository(), salonInfo: salon);
      await _tap(tester, _secondary('Move'));
      expect(_chip('Kasun'), findsNothing);
      expect(salon.staffCalls, 0);
    });

    testWidgets('large text does not overflow', (tester) async {
      await pumpBooking(tester, repo: FakeBookingDetailRepository(), textScale: 2, now: _started);
      await _tap(tester, _secondary('Move'));
      expect(tester.takeException(), isNull);
    });
  });

  group('no-show', () {
    testWidgets('asks first, shows the policy and sends nothing until confirmed', (tester) async {
      final actions = FakeBookingActionsRepository()
        ..json = detailJson(status: 'no_show', extra: {'cancellation_fee_cents': 150000});
      await pumpBooking(tester, repo: FakeBookingDetailRepository(), actions: actions, now: _started);
      await _tap(tester, _secondary('No-show'));
      expect(find.text('Mark as no-show? The no-show fee is charged under your policy.'), findsOneWidget);
      expect(find.text('Fee: up to 50% of the booking'), findsOneWidget);
      expect(actions.calls, isEmpty);
      await _tap(tester, _secondary('Back'));
      expect(_confirmNoShow, findsNothing);
      await _tap(tester, _secondary('No-show'));
      await _tap(tester, _confirmNoShow);
      expect(actions.calls, hasLength(1));
      expect(find.text('No-show'), findsOneWidget);
      expect(find.text('No-show fee'), findsOneWidget);
      expect(find.text('LKR 1,500'), findsOneWidget);
      expect(_confirmNoShow, findsNothing);
    });

    testWidgets('a double tap sends one request', (tester) async {
      final gate = Completer<void>();
      final actions = FakeBookingActionsRepository()
        ..gate = gate.future
        ..json = detailJson(status: 'no_show');
      await pumpBooking(tester, repo: FakeBookingDetailRepository(), actions: actions, now: _started);
      await _tap(tester, _secondary('No-show'));
      await tester.ensureVisible(_confirmNoShow);
      await tester.tap(_confirmNoShow);
      await tester.pump();
      await tester.tap(find.byType(SbDangerButton), warnIfMissed: false);
      gate.complete();
      await tester.pumpAndSettle();
      expect(actions.calls, hasLength(1));
    });

    testWidgets('without settings the percent is left out', (tester) async {
      await pumpBooking(
        tester,
        repo: FakeBookingDetailRepository(),
        salonInfo: FakeSalonInfoRepository(percent: const ApiError(message: 'no', status: 403)),
        now: _started,
      );
      await _tap(tester, _secondary('No-show'));
      expect(find.textContaining('%'), findsNothing);
      expect(tester.widget<SbDangerButton>(_confirmNoShow).onPressed, isNotNull);
    });

    testWidgets('cannot be confirmed before the fee is shown', (tester) async {
      final gate = Completer<void>();
      final salon = FakeSalonInfoRepository()..gate = gate.future;
      final actions = FakeBookingActionsRepository();
      await pumpBooking(tester, repo: FakeBookingDetailRepository(), salonInfo: salon, actions: actions, now: _started);
      await tester.ensureVisible(_secondary('No-show'));
      await tester.tap(_secondary('No-show'));
      await tester.pump();
      final button = tester.widget<SbDangerButton>(find.byType(SbDangerButton));
      expect(button.loading, isTrue);
      await tester.ensureVisible(find.byType(SbDangerButton));
      await tester.tap(find.byType(SbDangerButton), warnIfMissed: false);
      expect(actions.calls, isEmpty);
      gate.complete();
      await tester.pumpAndSettle();
      expect(find.text('Fee: up to 50% of the booking'), findsOneWidget);
      expect(tester.widget<SbDangerButton>(find.byType(SbDangerButton)).onPressed, isNotNull);
    });

    testWidgets('a salon with no fee says so', (tester) async {
      await pumpBooking(
        tester,
        repo: FakeBookingDetailRepository(),
        salonInfo: FakeSalonInfoRepository(percent: 0),
        now: _started,
      );
      await _tap(tester, _secondary('No-show'));
      expect(find.text('Your salon charges no no-show fee.'), findsOneWidget);
    });

    testWidgets('only one panel is open at a time', (tester) async {
      await pumpBooking(tester, repo: FakeBookingDetailRepository(), now: _started);
      await _tap(tester, _secondary('No-show'));
      await _tap(tester, _secondary('Move'));
      expect(_confirmNoShow, findsNothing);
      expect(_primary('Move booking'), findsOneWidget);
    });
  });

  group('goldens', () {
    for (final (name, size, button) in [
      ('move_panel_390', const Size(390, 844), 'Move'),
      ('no_show_confirm_390', const Size(390, 844), 'No-show'),
      ('move_panel_1280', const Size(1280, 900), 'Move'),
    ]) {
      testWidgets(name, (tester) async {
        await pumpBooking(tester, repo: FakeBookingDetailRepository(), size: size, now: _started);
        await _tap(tester, _secondary(button));
        await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/$name.png'));
      });
    }
  });
}
