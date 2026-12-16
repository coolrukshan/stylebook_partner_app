import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:sb_core/sb_core.dart';
import 'package:sb_ui/sb_ui.dart';
import 'package:stylebook_partner/features/auth/application/providers.dart';
import 'package:stylebook_partner/features/booking_detail/presentation/booking_sheet.dart';
import 'package:stylebook_partner/l10n/app_localizations.dart';
import 'package:stylebook_partner/router.dart';

import '../../support/booking_fakes.dart';
import '../../support/fakes.dart';
import '../calendar/calendar_screen_test.dart' show pumpCalendar, tileOf;
import '../today/presentation/today_screen_test.dart' as today_test;

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  testWidgets('a calendar booking opens its detail', (tester) async {
    await pumpCalendar(tester);
    await tester.tap(tileOf('Shehan R.'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(BookingSheet), findsOneWidget);
    expect(find.descendant(of: find.byType(BookingSheet), matching: find.byType(SbStatusPill)), findsOneWidget);
  });

  for (final client in ['Ann Lee', 'John Doe', 'Sarah Connor']) {
    testWidgets('tapping $client on Today opens the booking', (tester) async {
      await today_test.pump(tester, extra: bookingTestOverrides().take(2).toList(), size: const Size(390, 1600));
      await tester.tap(find.text(client).first);
      await tester.pumpAndSettle();
      expect(find.byType(BookingSheet), findsOneWidget);
    });
  }

  testWidgets('/booking/:id is a screen of its own and Close goes home', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final tokens = InMemoryTokenStorage();
    await tokens.saveTokens(accessToken: 'a', refreshToken: 'r');
    await tokens.saveCachedUser(
      jsonEncode({'user': kOwnerUser.toJson(), 'tier': 'full', 'must_change_password': false}),
    );
    final container = ProviderContainer(
      overrides: [
        tokenStorageProvider.overrideWithValue(tokens),
        authRepositoryProvider.overrideWithValue(FakeAuthRepository(tokens)),
        ...bookingTestOverrides(),
      ],
    );
    addTearDown(container.dispose);
    await container.read(sessionControllerProvider.future);
    final router = container.read(routerProvider);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(
          theme: SbTheme.light(),
          routerConfig: router,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
        ),
      ),
    );
    router.go('/booking/b-1');
    await tester.pumpAndSettle();
    expect(find.byType(BookingSheet), findsOneWidget);
    expect(find.text('Sarah Connor'), findsWidgets);
    await tester.tap(find.byType(IconButton));
    await tester.pumpAndSettle();
    expect(router.routerDelegate.currentConfiguration.uri.path, '/');
  });
}
