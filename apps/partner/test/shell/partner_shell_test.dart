import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:sb_core/sb_core.dart';
import 'package:sb_ui/sb_ui.dart';
import 'package:stylebook_partner/features/auth/application/providers.dart';
import 'package:stylebook_partner/features/auth/data/models/partner_otp_send_response.dart';
import 'package:stylebook_partner/features/auth/data/models/partner_user_out.dart';
import 'package:stylebook_partner/l10n/app_localizations.dart';
import 'package:stylebook_partner/router.dart';

import '../support/fakes.dart';
import '../support/today_fakes.dart';

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  Future<ProviderContainer> launch(
    WidgetTester tester, {
    required Size size,
    PartnerUserOut user = kOwnerUser,
    String tier = 'full',
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final tokens = InMemoryTokenStorage();
    final repo = FakeAuthRepository(tokens);
    repo.sendResult = const PartnerOtpSendResponse(phoneMasked: '+9477***4567', retryAfter: 0);
    await tokens.saveTokens(accessToken: 'a', refreshToken: 'r');
    await tokens.saveCachedUser(jsonEncode({'user': user.toJson(), 'tier': tier, 'must_change_password': false}));
    final container = ProviderContainer(
      overrides: [
        tokenStorageProvider.overrideWithValue(tokens),
        authRepositoryProvider.overrideWithValue(repo),
        ...todayTestOverrides(),
      ],
    );
    addTearDown(container.dispose);
    await container.read(sessionControllerProvider.future);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(
          theme: SbTheme.light(),
          routerConfig: container.read(routerProvider),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
        ),
      ),
    );
    await tester.pumpAndSettle();
    return container;
  }

  String location(ProviderContainer c) => c.read(routerProvider).routeInformationProvider.value.uri.toString();

  testWidgets('899 px shows the floating nav, no sidebar', (tester) async {
    await launch(tester, size: const Size(899, 800));
    expect(find.byType(SbFloatingNav), findsOneWidget);
    expect(find.byType(SbSidebar), findsNothing);
  });

  testWidgets('900 px shows the sidebar, no floating nav', (tester) async {
    await launch(tester, size: const Size(900, 800));
    expect(find.byType(SbSidebar), findsOneWidget);
    expect(find.byType(SbFloatingNav), findsNothing);
  });

  testWidgets('owner sees five destinations', (tester) async {
    await launch(tester, size: const Size(600, 800));
    expect(tester.widget<SbFloatingNav>(find.byType(SbFloatingNav)).items.length, 5);
  });

  testWidgets('specialist sees four destinations (no Staff)', (tester) async {
    await launch(tester, size: const Size(600, 800), user: kStaffUser);
    expect(tester.widget<SbFloatingNav>(find.byType(SbFloatingNav)).items.length, 4);
  });

  testWidgets('a specialist deep link to /staff lands on Today inside the shell', (tester) async {
    final c = await launch(tester, size: const Size(600, 800), user: kStaffUser);
    c.read(routerProvider).go('/staff');
    await tester.pumpAndSettle();
    expect(location(c), '/');
    expect(find.byType(SbFloatingNav), findsOneWidget);
  });

  testWidgets('switching tabs works and returns to Today', (tester) async {
    final c = await launch(tester, size: const Size(600, 800));
    await tester.tap(find.descendant(of: find.byType(SbFloatingNav), matching: find.text('Calendar')));
    await tester.pumpAndSettle();
    expect(location(c), '/calendar');
    await tester.tap(find.descendant(of: find.byType(SbFloatingNav), matching: find.text('Today')));
    await tester.pumpAndSettle();
    expect(location(c), '/');
    expect(find.text('Sarah Connor'), findsOneWidget);
  });

  testWidgets('a limited session never reaches the shell', (tester) async {
    final c = await launch(tester, size: const Size(600, 800), tier: 'limited');
    expect(location(c), '/verify');
    expect(find.byType(SbFloatingNav), findsNothing);
  });

  for (final size in const [Size(390, 844), Size(1280, 900)]) {
    testWidgets('pages sit on the partner background at ${size.width.toInt()} px', (tester) async {
      await launch(tester, size: size);
      expect(find.byType(SbPageBackground), findsOneWidget);
    });
  }
}
