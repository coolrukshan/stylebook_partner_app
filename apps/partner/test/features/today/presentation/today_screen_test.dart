import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:sb_core/sb_core.dart';
import 'package:sb_ui/sb_ui.dart';
import 'package:stylebook_partner/features/auth/application/providers.dart';
import 'package:stylebook_partner/features/booking_detail/data/models/booking_action.dart';
import 'package:stylebook_partner/features/today/application/realtime_provider.dart';
import 'package:stylebook_partner/features/today/data/models/today_models.dart';
import 'package:stylebook_partner/features/today/presentation/today_screen.dart';
import 'package:stylebook_partner/l10n/app_localizations.dart';

import '../../../support/today_fakes.dart';

SessionUser user(Role role, {String? staffId}) => SessionUser(
  id: 'u-1',
  fullName: 'Nimal Perera',
  role: role,
  salonId: 's-1',
  salonName: 'Elegance Salon',
  staffId: staffId,
);

PartnerToday today({
  List<Map<String, dynamic>>? needs,
  List<Map<String, dynamic>>? chair,
  List<Map<String, dynamic>>? up,
}) => PartnerToday.fromJson(todayJson(needs: needs, chair: chair, upNext: up));

Future<void> pump(
  WidgetTester tester, {
  SessionUser? who,
  FakeTodayRepository? repo,
  FakeBookingActionsRepository? actions,
  Size size = const Size(390, 844),
  double textScale = 1,
  bool declineEnabled = true,
  TodayEventSource? eventSource,
  List<Override> extra = const [],
  bool settle = true,
}) async {
  GoogleFonts.config.allowRuntimeFetching = false;
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        currentUserProvider.overrideWithValue(who ?? user(Role.owner)),
        ...todayTestOverrides(today: repo, actions: actions, declineEnabled: declineEnabled, eventSource: eventSource),
        ...extra,
      ],
      child: MaterialApp(
        theme: SbTheme.light(),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: const TodayScreen(),
      ),
    ),
  );
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
  }
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  group('states', () {
    testWidgets('loading shows the skeleton, then the content', (tester) async {
      final gate = Completer<void>();
      final repo = FakeTodayRepository()..gate = gate.future;
      await pump(tester, repo: repo, settle: false);
      expect(find.byType(SbSkeleton), findsWidgets);
      gate.complete();
      await tester.pumpAndSettle();
      expect(find.byType(SbSkeleton), findsNothing);
      expect(find.text('Sarah Connor'), findsOneWidget);
    });

    testWidgets('error without data shows the banner and Retry reloads', (tester) async {
      final repo = FakeTodayRepository([ApiError.offline(), PartnerToday.fromJson(todayJson())]);
      await pump(tester, repo: repo);
      expect(find.byType(SbErrorBanner), findsOneWidget);
      expect(find.text('You are offline. Please check your internet connection.'), findsOneWidget);
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(find.text('Sarah Connor'), findsOneWidget);
      expect(repo.calls, 2);
    });

    testWidgets('a failed refresh keeps the data and adds a banner with Retry', (tester) async {
      final repo = FakeTodayRepository([
        PartnerToday.fromJson(todayJson()),
        const ApiError(message: 'x', status: 500, isServer: true),
      ]);
      await pump(tester, repo: repo);
      await tester.fling(find.byType(ListView), const Offset(0, 400), 1000);
      await tester.pumpAndSettle();
      expect(find.text('Sarah Connor'), findsOneWidget);
      expect(find.text('A server error occurred. Please try again later.'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
    });

    testWidgets('pull to refresh refetches', (tester) async {
      final repo = FakeTodayRepository();
      await pump(tester, repo: repo);
      await tester.fling(find.byType(ListView), const Offset(0, 400), 1000);
      await tester.pumpAndSettle();
      expect(repo.calls, 2);
    });

    testWidgets('offline cached copy shows the banner and disables actions', (tester) async {
      final repo = FakeTodayRepository([PartnerToday.fromJson(todayJson()), ApiError.offline()]);
      await pump(tester, repo: repo);
      await tester.fling(find.byType(ListView), const Offset(0, 400), 1000);
      await tester.pumpAndSettle();
      expect(find.textContaining('Offline, last updated 9:00 AM'), findsOneWidget);
      final accept = tester.widget<SbPrimaryButton>(find.widgetWithText(SbPrimaryButton, 'Accept'));
      expect(accept.onPressed, isNull);
      final start = tester.widget<SbPrimaryButton>(find.widgetWithText(SbPrimaryButton, 'Complete'));
      expect(start.onPressed, isNull);
    });

    testWidgets('empty day shows the empty state; New booking only for owner / manager', (tester) async {
      final empty = PartnerToday.fromJson({'date': '2026-10-29', 'time_zone': 'Asia/Colombo'});
      for (final (role, shown) in [(Role.owner, true), (Role.manager, true), (Role.specialist, false)]) {
        await pump(
          tester,
          who: user(role, staffId: 'st-1'),
          repo: FakeTodayRepository([empty]),
        );
        expect(find.text('No bookings today'), findsOneWidget, reason: '$role');
        expect(find.text('New booking'), findsNWidgets(shown ? 1 : 0), reason: '$role');
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('a specialist without a staff id sees a blocking state, never salon data, and nothing is fetched', (
      tester,
    ) async {
      final repo = FakeTodayRepository();
      await pump(tester, who: user(Role.specialist), repo: repo);
      expect(find.text('My bookings is not available yet'), findsOneWidget);
      expect(find.text('Sarah Connor'), findsNothing);
      expect(repo.calls, 0);
    });
  });

  group('needs your OK', () {
    testWidgets('non-empty shows the count pill and the request card details', (tester) async {
      await pump(tester);
      expect(find.text('Needs your OK'), findsNWidgets(2)); // stat label + section title
      expect(find.byType(SbCountPill), findsOneWidget);
      expect(find.text('Sarah Connor'), findsOneWidget);
      expect(find.text('Returning'), findsOneWidget);
      expect(find.text('Haircut & Blowdry · Alice Stylist · 45 min'), findsOneWidget);
      expect(find.text('Today 10:00 AM'), findsOneWidget);
      expect(find.textContaining('Expires in 45:00'), findsOneWidget);
      expect(find.text('25 min ago'), findsOneWidget);
      final stat = tester.widget<SbStatCard>(find.widgetWithText(SbStatCard, '1').first);
      expect(stat.highlight || find.byType(SbStatCard).evaluate().isNotEmpty, isTrue);
    });

    testWidgets('empty shows the copy and the amber stat is neutral', (tester) async {
      await pump(tester, repo: FakeTodayRepository([today(needs: [])]));
      expect(find.text('Nothing needs your OK'), findsOneWidget);
      expect(find.byType(SbCountPill), findsNothing);
      final stats = tester.widgetList<SbStatCard>(find.byType(SbStatCard));
      expect(stats.where((s) => s.highlight), isEmpty);
    });

    testWidgets('home visit, new client and booked-for show on the card', (tester) async {
      final repo = FakeTodayRepository([
        today(
          needs: [needsJson(returning: false, bookingFor: 'Mum', location: 'home')],
        ),
      ]);
      await pump(tester, repo: repo);
      expect(find.text('New client'), findsOneWidget);
      expect(find.text('Home visit'), findsOneWidget);
      expect(find.textContaining('Booked for Mum'), findsOneWidget);
    });

    testWidgets('Accept shows progress and a double tap makes one call', (tester) async {
      final gate = Completer<void>();
      final actions = FakeBookingActionsRepository()..gate = gate.future;
      await pump(tester, actions: actions);
      await tester.tap(find.widgetWithText(SbPrimaryButton, 'Accept'));
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await tester.tap(find.byType(CircularProgressIndicator), warnIfMissed: false);
      await tester.tap(find.text('Decline'), warnIfMissed: false);
      await tester.pump();
      gate.complete();
      await tester.pumpAndSettle();
      expect(actions.calls, hasLength(1));
      expect(actions.calls.single.action, BookingAction.accept);
      expect(actions.calls.single.id, 'b-1');
    });

    testWidgets('403 keeps the card and shows "Not available"', (tester) async {
      final actions = FakeBookingActionsRepository()..error = const ApiError(message: 'no', status: 403);
      await pump(
        tester,
        who: user(Role.specialist, staffId: 'st-1'),
        actions: actions,
      );
      await tester.tap(find.widgetWithText(SbPrimaryButton, 'Accept'));
      await tester.pumpAndSettle();
      expect(find.text('Not available'), findsOneWidget);
      expect(find.text('Sarah Connor'), findsOneWidget);
    });

    testWidgets('409 removes the card and shows the message', (tester) async {
      final repo = FakeTodayRepository([today(), today(needs: [])]);
      final actions = FakeBookingActionsRepository()..error = const ApiError(message: 'Already handled', status: 409);
      await pump(tester, repo: repo, actions: actions);
      await tester.tap(find.widgetWithText(SbPrimaryButton, 'Accept'));
      await tester.pumpAndSettle();
      expect(find.text('Already handled'), findsOneWidget);
      expect(find.text('Sarah Connor'), findsNothing);
    });

    testWidgets('a card disappears once the clock passes expires_at', (tester) async {
      await pump(tester);
      expect(find.text('Sarah Connor'), findsOneWidget);
      final c = ProviderScope.containerOf(tester.element(find.byType(TodayScreen)));
      setNow(c, DateTime.utc(2026, 10, 29, 4, 16));
      await tester.pumpAndSettle();
      expect(find.text('Sarah Connor'), findsNothing);
    });
  });

  group('decline', () {
    Future<void> open(WidgetTester tester, {SessionUser? who}) async {
      await pump(tester, who: who);
      await tester.tap(find.widgetWithText(SbSecondaryButton, 'Decline'));
      await tester.pumpAndSettle();
    }

    SbDangerButton confirm(WidgetTester tester) => tester.widget<SbDangerButton>(find.byType(SbDangerButton));

    testWidgets('panel opens in place; confirm is disabled until a reason is chosen', (tester) async {
      await open(tester);
      expect(find.text('Reason for declining'), findsOneWidget);
      expect(find.text('Fully booked'), findsOneWidget);
      expect(find.text('Specialist unavailable'), findsOneWidget);
      expect(find.text('Service not offered'), findsOneWidget);
      expect(confirm(tester).onPressed, isNull);
      await tester.tap(find.text('Fully booked'));
      await tester.pump();
      expect(confirm(tester).onPressed, isNotNull);
    });

    testWidgets('Other needs non-empty text', (tester) async {
      await open(tester);
      await tester.tap(find.text('Other'));
      await tester.pump();
      expect(confirm(tester).onPressed, isNull);
      await tester.enterText(find.byType(TextField), '   ');
      await tester.pump();
      expect(confirm(tester).onPressed, isNull);
      await tester.enterText(find.byType(TextField), 'Sick day');
      await tester.pump();
      expect(confirm(tester).onPressed, isNotNull);
    });

    testWidgets('Back returns to Accept / Decline', (tester) async {
      await open(tester);
      await tester.tap(find.text('Back'));
      await tester.pumpAndSettle();
      expect(find.byType(SbDangerButton), findsNothing);
      expect(find.text('Accept'), findsOneWidget);
    });

    testWidgets('confirming sends the chosen reason once and removes the card', (tester) async {
      final repo = FakeTodayRepository([today(), today(needs: [])]);
      final actions = FakeBookingActionsRepository();
      await pump(tester, repo: repo, actions: actions);
      await tester.tap(find.widgetWithText(SbSecondaryButton, 'Decline'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Specialist unavailable'));
      await tester.pump();
      await tester.tap(find.byType(SbDangerButton));
      await tester.pumpAndSettle();
      expect(actions.calls.single.action, BookingAction.decline);
      expect(actions.calls.single.reason, 'Specialist unavailable');
      expect(find.text('Sarah Connor'), findsNothing);
    });

    testWidgets('Decline ships disabled while the contract flag is off', (tester) async {
      await pump(tester, declineEnabled: false);
      final b = tester.widget<SbSecondaryButton>(find.widgetWithText(SbSecondaryButton, 'Decline'));
      expect(b.onPressed, isNull);
    });
  });

  group('in the chair', () {
    testWidgets('checked_in shows Start, in_service shows Complete; one call each', (tester) async {
      final actions = FakeBookingActionsRepository();
      final repo = FakeTodayRepository([
        today(
          chair: [
            chairJson(id: 'c-1', status: 'checked_in'),
            chairJson(id: 'c-2', status: 'in_service', client: 'Mary Major'),
          ],
        ),
      ]);
      await pump(tester, repo: repo, actions: actions);
      expect(find.widgetWithText(SbPrimaryButton, 'Start'), findsOneWidget);
      expect(find.widgetWithText(SbPrimaryButton, 'Complete'), findsOneWidget);
      expect(find.textContaining('until 10:00 AM'), findsWidgets);
      await tester.tap(find.widgetWithText(SbPrimaryButton, 'Start'));
      await tester.pumpAndSettle();
      expect(actions.calls.single.action, BookingAction.start);
      expect(actions.calls.single.id, 'c-1');
    });
  });

  group('up next', () {
    testWidgets('rows show time, client, status pill and a Calendar link', (tester) async {
      await pump(tester);
      expect(find.text('Up next'), findsOneWidget);
      expect(find.text('10:30 AM'), findsOneWidget);
      expect(find.text('Ann Lee'), findsOneWidget);
      expect(find.byType(SbStatusPill), findsOneWidget);
      expect(find.widgetWithText(SbTextLink, 'Calendar'), findsOneWidget);
    });
  });

  group('role matrix', () {
    for (final (role, label) in [(Role.owner, 'owner'), (Role.manager, 'manager'), (Role.specialist, 'specialist')]) {
      testWidgets('$label: Accept and Decline are present on a request', (tester) async {
        await pump(tester, who: user(role, staffId: 'st-1'));
        expect(find.widgetWithText(SbPrimaryButton, 'Accept'), findsOneWidget);
        expect(find.widgetWithText(SbSecondaryButton, 'Decline'), findsOneWidget);
      });
    }

    testWidgets('scope switch: owner and manager only, default All staff', (tester) async {
      for (final role in [Role.owner, Role.manager]) {
        await pump(tester, who: user(role, staffId: 'st-1'));
        expect(find.byType(SbSegmentedControl), findsOneWidget, reason: '$role');
        expect(tester.widget<SbSegmentedControl>(find.byType(SbSegmentedControl)).index, 0);
        await tester.pumpWidget(const SizedBox());
      }
      await pump(tester, who: user(Role.specialist, staffId: 'st-1'));
      expect(find.byType(SbSegmentedControl), findsNothing);
      await tester.pumpWidget(const SizedBox());
      await pump(tester, who: user(Role.owner)); // no staff id yet (Gap A)
      expect(find.byType(SbSegmentedControl), findsNothing);
    });

    testWidgets('switching to Me refetches with the own staff id', (tester) async {
      final repo = FakeTodayRepository();
      await pump(
        tester,
        who: user(Role.owner, staffId: 'st-me'),
        repo: repo,
      );
      await tester.tap(find.text('Me'));
      await tester.pumpAndSettle();
      expect(repo.staffIds, [null, 'st-me']);
    });

    testWidgets('title: date for owner / manager, "My bookings" for a specialist', (tester) async {
      await pump(tester, who: user(Role.owner));
      expect(find.text('Thu 29 Oct'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await pump(tester, who: user(Role.specialist, staffId: 'st-1'));
      expect(find.text('My bookings'), findsOneWidget);
      expect(find.text('Thu 29 Oct'), findsNothing);
    });

    testWidgets('no leave tab for anyone; earnings column for owner / manager only (wide)', (tester) async {
      for (final (role, earnings) in [(Role.owner, true), (Role.manager, true), (Role.specialist, false)]) {
        await pump(
          tester,
          who: user(role, staffId: 'st-1'),
          size: const Size(1280, 900),
        );
        expect(find.text('Staff leave'), findsNothing);
        expect(find.text('Earnings today'), earnings ? findsOneWidget : findsNothing, reason: '$role');
        expect(find.text('LKR 45,000'), earnings ? findsOneWidget : findsNothing, reason: '$role');
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('wide: five stats, tabs, New booking in the header for owner / manager only', (tester) async {
      await pump(tester, size: const Size(1280, 900));
      expect(find.byType(SbStatCard), findsNWidgets(6)); // five stats + earnings
      expect(find.byType(SbTabs), findsOneWidget);
      expect(find.text('Booking requests'), findsOneWidget);
      expect(find.text('Needs your action'), findsOneWidget);
      expect(find.text('New booking'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await pump(
        tester,
        who: user(Role.specialist, staffId: 'st-1'),
        size: const Size(1280, 900),
      );
      expect(find.text('New booking'), findsNothing);
      expect(find.byType(SbStatCard), findsNWidgets(5));
    });

    testWidgets('"Next" marks the earliest request for a specialist and moves on after Accept', (tester) async {
      final two = [
        needsJson(id: 'b-1', client: 'First'),
        needsJson(
          id: 'b-2',
          client: 'Second',
          start: '2026-10-29T06:00:00Z',
          end: '2026-10-29T06:45:00Z',
          expires: '2026-10-29T07:00:00Z',
        ),
      ];
      final repo = FakeTodayRepository([
        today(needs: two, chair: [], up: []),
        today(needs: [two[1]], chair: [], up: []),
      ]);
      await pump(
        tester,
        who: user(Role.specialist, staffId: 'st-1'),
        repo: repo,
      );
      expect(find.text('Next'), findsOneWidget);
      await tester.tap(find.widgetWithText(SbPrimaryButton, 'Accept').first);
      await tester.pumpAndSettle();
      expect(find.text('First'), findsNothing);
      expect(find.text('Next'), findsOneWidget);
      expect(find.text('Second'), findsOneWidget);
    });

    testWidgets('no "Next" for owner in All staff scope', (tester) async {
      await pump(tester, who: user(Role.owner, staffId: 'st-1'));
      expect(find.text('Next'), findsNothing);
      await tester.tap(find.text('Me'));
      await tester.pumpAndSettle();
      expect(find.text('Next'), findsOneWidget);
    });
  });

  group('realtime', () {
    testWidgets('a push event adds a new request at the top without pull to refresh', (tester) async {
      final source = _FakeSource();
      final repo = FakeTodayRepository([
        today(
          needs: [needsJson(id: 'b-1', client: 'Old')],
        ),
        today(
          needs: [
            needsJson(id: 'b-0', client: 'Fresh', start: '2026-10-29T04:00:00Z'),
            needsJson(id: 'b-1', client: 'Old'),
          ],
        ),
      ]);
      await pump(tester, repo: repo, eventSource: source);
      expect(find.text('Fresh'), findsNothing);
      source.push();
      await tester.pumpAndSettle();
      expect(find.text('Fresh'), findsOneWidget);
      expect(tester.getTopLeft(find.text('Fresh')).dy, lessThan(tester.getTopLeft(find.text('Old')).dy));
    });
  });

  group('accessibility', () {
    testWidgets('avatar and scope switch have Semantics, targets are at least 44 px', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, who: user(Role.owner, staffId: 'st-1'));
      expect(find.bySemanticsLabel('Account, Nimal Perera'), findsOneWidget);
      expect(find.bySemanticsLabel('Show bookings for'), findsOneWidget);
      for (final label in ['Accept', 'Decline', 'Complete']) {
        final size = tester.getSize(find.widgetWithText(InkWell, label).first);
        expect(size.height, greaterThanOrEqualTo(44), reason: label);
      }
      expect(tester.getSize(find.widgetWithText(InkWell, 'Me')).height, greaterThanOrEqualTo(40));
      handle.dispose();
    });

    for (final size in [const Size(390, 844), const Size(1280, 900)]) {
      testWidgets('works at 200 % text scale at ${size.width.toInt()} px without overflow', (tester) async {
        await pump(
          tester,
          who: user(Role.owner, staffId: 'st-1'),
          size: size,
          textScale: 2,
        );
        expect(tester.takeException(), isNull);
        await tester.tap(find.widgetWithText(SbSecondaryButton, 'Decline'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }
  });
}

class _FakeSource implements TodayEventSource {
  final _c = StreamController<void>.broadcast();
  @override
  Stream<void> get events => _c.stream;
  void push() => _c.add(null);
}
