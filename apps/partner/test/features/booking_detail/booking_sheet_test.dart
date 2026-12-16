import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:sb_core/sb_core.dart';
import 'package:sb_ui/sb_ui.dart';
import 'package:stylebook_partner/features/booking_detail/application/booking_detail_controller.dart';
import 'package:stylebook_partner/features/auth/application/providers.dart';
import 'package:stylebook_partner/features/booking_detail/data/models/booking_detail.dart';
import 'package:stylebook_partner/features/booking_detail/presentation/booking_sheet.dart';
import 'package:stylebook_partner/features/booking_detail/presentation/open_booking.dart';
import 'package:stylebook_partner/l10n/app_localizations.dart';

import '../../support/booking_fakes.dart';
import '../../support/today_fakes.dart';

const _owner = SessionUser(id: 'u-1', fullName: 'Nimal', role: Role.owner, salonId: 's-1', salonName: 'Elegance');

Future<void> pumpBooking(
  WidgetTester tester, {
  required FakeBookingDetailRepository repo,
  FakeBookingActionsRepository? actions,
  Size size = const Size(390, 844),
  double textScale = 1,
  BookingSeed? seed,
  bool settle = true,
  SessionUser user = _owner,
  FakeAvailabilityRepository? availability,
  FakeSalonInfoRepository? salonInfo,
  FakeMessagingRepository? messaging,
  DateTime? now,
}) async {
  GoogleFonts.config.allowRuntimeFetching = false;
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        currentUserProvider.overrideWithValue(user),
        ...bookingTestOverrides(
          detail: repo,
          actions: actions,
          availability: availability,
          salonInfo: salonInfo,
          messaging: messaging,
          now: now,
        ),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: SbTheme.light(),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => openBooking(context, 'b-1', seed: seed),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }
}

Finder _primary(String label) => find.widgetWithText(SbPrimaryButton, label);

void main() {
  testWidgets('shows the booking, client habit and payment', (tester) async {
    final repo = FakeBookingDetailRepository([
      detailJson(),
    ], const ClientSummary(fullName: 'Sarah Connor', visitCount: 6, averageIntervalDays: 28));
    await pumpBooking(tester, repo: repo);
    expect(find.text('Sarah Connor'), findsWidgets);
    expect(find.text('Haircut & Blowdry · 1:30 PM - 2:15 PM · with Dilan'), findsOneWidget);
    expect(find.text('Thu 29 Oct'), findsOneWidget);
    expect(find.text('Usually every 4 weeks · paid by card'), findsOneWidget);
    expect(find.text('Confirmed'), findsOneWidget);
    expect(_primary('Check in'), findsOneWidget);
    expect(find.text('LKR 3,500'), findsWidgets);
    expect(find.text('LKR 1,000'), findsOneWidget);
    expect(find.text('6 visits'), findsOneWidget);
  });

  testWidgets('a booking for someone else shows nothing of the account holder', (tester) async {
    final repo = FakeBookingDetailRepository([
      detailJson(client: 'Nimali', extra: {'client_is_account_holder': false}),
    ], const ClientSummary(fullName: 'Sarah Connor', visitCount: 6, averageIntervalDays: 28));
    await pumpBooking(tester, repo: repo);
    expect(find.text('6 visits'), findsNothing);
    expect(find.text('paid by card'), findsOneWidget);
    expect(repo.clientCalls, 0);
  });

  testWidgets('a short typed name still shows the client history', (tester) async {
    final repo = FakeBookingDetailRepository([
      detailJson(client: 'Sarah'),
    ], const ClientSummary(fullName: 'Sarah Connor', visitCount: 6, averageIntervalDays: 28));
    await pumpBooking(tester, repo: repo);
    expect(find.text('6 visits'), findsOneWidget);
  });

  for (final (url, shown) in [
    ('https://cdn.example.test/a.jpg', true),
    ('http://localhost:8000/media/a.jpg', true),
    ('http://example.test/a.jpg', false),
  ]) {
    testWidgets('reference photo $url is ${shown ? '' : 'not '}loaded', (tester) async {
      await pumpBooking(
        tester,
        repo: FakeBookingDetailRepository([
          detailJson(extra: {'reference_photo_url': url}),
        ]),
      );
      expect(find.byType(Image, skipOffstage: false), shown ? findsOneWidget : findsNothing);
    });
  }

  testWidgets('offline shows the last answer with actions disabled', (tester) async {
    final repo = FakeBookingDetailRepository([
      detailJson(),
      const ApiError(message: 'off', code: 'OFFLINE', isOffline: true),
    ]);
    await pumpBooking(tester, repo: repo);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text('Offline. Actions are unavailable.'), findsOneWidget);
    expect(tester.widget<SbPrimaryButton>(_primary('Check in')).onPressed, isNull);
  });

  testWidgets('a booking that disappears under another one closes its own sheet', (tester) async {
    final repo = FakeBookingDetailRepository([
      detailJson(extra: {'patch_test_date': '2026-10-27', 'patch_test_booking_id': 'b-2'}),
      detailJson(client: 'Patch Client'),
      const ApiError(message: 'x', code: 'NOT_FOUND', status: 404),
    ]);
    await pumpBooking(tester, repo: repo);
    final first = ProviderScope.containerOf(tester.element(find.byType(BookingSheet)));
    await tester.ensureVisible(find.text('Patch test on Tue 27 Oct'));
    await tester.tap(find.text('Patch test on Tue 27 Oct'));
    await tester.pumpAndSettle();
    await first.read(bookingDetailProvider('b-1').notifier).reload();
    await tester.pumpAndSettle();
    expect(find.byType(BookingSheet, skipOffstage: false), findsOneWidget);
    expect(find.text('Patch Client'), findsWidgets);
  });

  testWidgets('the side panel stays above the keyboard', (tester) async {
    await pumpBooking(tester, repo: FakeBookingDetailRepository(), size: const Size(1280, 900));
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byType(BookingSheet)).bottom, lessThanOrEqualTo(600));
  });

  testWidgets('a walk-in without a name asks for no client history', (tester) async {
    final repo = FakeBookingDetailRepository([detailJson(client: null)]);
    await pumpBooking(tester, repo: repo);
    expect(find.text('Walk-in'), findsOneWidget);
    expect(repo.clientCalls, 0);
  });

  testWidgets('shows what the list already knew while loading', (tester) async {
    final repo = FakeBookingDetailRepository()..gate = Future<void>.delayed(const Duration(seconds: 5));
    await pumpBooking(
      tester,
      repo: repo,
      seed: const BookingSeed(clientName: 'Sarah Connor', status: 'confirmed', line: 'Haircut'),
      settle: false,
    );
    expect(find.text('Sarah Connor'), findsOneWidget);
    expect(find.text('Haircut'), findsOneWidget);
    expect(find.byType(SbSkeleton), findsWidgets);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(_primary('Check in'), findsOneWidget);
  });

  testWidgets('the primary button follows the returned status', (tester) async {
    final actions = FakeBookingActionsRepository()..json = detailJson(status: 'checked_in');
    await pumpBooking(tester, repo: FakeBookingDetailRepository(), actions: actions);
    await tester.tap(_primary('Check in'));
    await tester.pumpAndSettle();
    expect(_primary('Start'), findsOneWidget);
    actions.json = detailJson(status: 'in_service');
    await tester.tap(_primary('Start'));
    await tester.pumpAndSettle();
    actions.json = detailJson(status: 'completed');
    await tester.tap(_primary('Complete'));
    await tester.pumpAndSettle();
    expect(find.byType(SbPrimaryButton), findsNothing);
    expect(find.text('Completed'), findsOneWidget);
    expect(find.text('LKR 1,000'), findsOneWidget);
  });

  testWidgets('a request is declined with a reason in danger style', (tester) async {
    final actions = FakeBookingActionsRepository()..json = detailJson(status: 'declined');
    await pumpBooking(
      tester,
      repo: FakeBookingDetailRepository([detailJson(status: 'requested')]),
      actions: actions,
    );
    expect(_primary('Accept'), findsOneWidget);
    await tester.tap(find.widgetWithText(SbSecondaryButton, 'Decline'));
    await tester.pumpAndSettle();
    final confirm = find.widgetWithText(SbDangerButton, 'Confirm decline');
    expect(tester.widget<SbDangerButton>(confirm).onPressed, isNull);
    await tester.tap(find.text('Fully booked'));
    await tester.pumpAndSettle();
    await tester.tap(confirm);
    await tester.pumpAndSettle();
    expect(actions.calls.single.reason, 'Fully booked');
    expect(find.text('Declined'), findsOneWidget);
  });

  testWidgets('a split home visit for a group shows its steps, address and fee', (tester) async {
    final steps = [segmentJson(), segmentJson(service: 'Colour', staff: 'Mala', start: '15:00', price: 900000)];
    await pumpBooking(
      tester,
      repo: FakeBookingDetailRepository([
        detailJson(
          segments: steps,
          extra: {
            'plan': steps,
            'location_type': 'home',
            'address_snapshot': {'line1': '12 Lake Rd', 'city': 'Kandy'},
            'travel_fee_cents': 50000,
            'party_size': 2,
            'patch_test_date': '2026-10-27',
          },
        ),
      ]),
    );
    expect(find.text('Visit plan'), findsOneWidget);
    expect(find.text('3:00 PM · Colour · Mala'), findsOneWidget);
    expect(find.text('12 Lake Rd, Kandy'), findsOneWidget);
    expect(find.text('LKR 500'), findsOneWidget);
    expect(find.text('Party of 2'), findsOneWidget);
    expect(find.text('Patch test on Tue 27 Oct'), findsOneWidget);
  });

  testWidgets('a booking that is gone closes with a message', (tester) async {
    await pumpBooking(
      tester,
      repo: FakeBookingDetailRepository([const ApiError(message: 'x', code: 'NOT_FOUND', status: 404)]),
    );
    expect(find.byType(BookingSheet), findsNothing);
    expect(find.text('Booking no longer exists'), findsOneWidget);
  });

  testWidgets('another load error offers Retry', (tester) async {
    await pumpBooking(tester, repo: FakeBookingDetailRepository([ApiError.server('Server down', 500), detailJson()]));
    expect(find.text('Server down'), findsOneWidget);
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(_primary('Check in'), findsOneWidget);
  });

  testWidgets('wide screens dock a panel on the right, and Close has a 44 px labelled target', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpBooking(tester, repo: FakeBookingDetailRepository(), size: const Size(1280, 900));
    final panel = tester.getRect(find.byType(BookingSheet));
    expect(panel.right, 1280 - SbTokens.screenPadding);
    expect(panel.width, SbTokens.sidePanelWidth - 2 * SbTokens.screenPadding);
    final close = find.bySemanticsLabel('Close');
    expect(close, findsWidgets);
    expect(tester.getSize(find.byType(IconButton)).height, greaterThanOrEqualTo(SbTokens.minTouch));
    await tester.tap(find.byType(IconButton));
    await tester.pumpAndSettle();
    expect(find.byType(BookingSheet), findsNothing);
    handle.dispose();
  });

  testWidgets('large text does not overflow', (tester) async {
    await pumpBooking(tester, repo: FakeBookingDetailRepository([detailJson(status: 'requested')]), textScale: 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets('booking_sheet_390', (tester) async {
    final repo = FakeBookingDetailRepository([
      detailJson(),
    ], const ClientSummary(fullName: 'Sarah Connor', visitCount: 6, averageIntervalDays: 28));
    await pumpBooking(tester, repo: repo);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/booking_sheet_390.png'));
  });

  testWidgets('booking_sheet_requested_390', (tester) async {
    await pumpBooking(tester, repo: FakeBookingDetailRepository([detailJson(status: 'requested')]));
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/booking_sheet_requested_390.png'));
  });

  testWidgets('booking_panel_1280', (tester) async {
    await pumpBooking(tester, repo: FakeBookingDetailRepository(), size: const Size(1280, 900));
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/booking_panel_1280.png'));
  });
}
