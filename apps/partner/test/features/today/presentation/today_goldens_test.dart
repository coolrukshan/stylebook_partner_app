import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:sb_core/sb_core.dart';
import 'package:sb_ui/sb_ui.dart';
import 'package:stylebook_partner/features/auth/application/providers.dart';
import 'package:stylebook_partner/features/today/presentation/today_screen.dart';
import 'package:stylebook_partner/l10n/app_localizations.dart';
import 'package:stylebook_partner/router.dart';

import '../../../support/fakes.dart';
import '../../../support/today_fakes.dart';

/// Golden files are rendered with the test font; regenerate with `flutter test --update-goldens`.
void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  const owner = SessionUser(
    id: 'u-1',
    fullName: 'Nimal Perera',
    role: Role.owner,
    salonId: 's-1',
    salonName: 'Elegance Salon',
  );

  Future<void> pump(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [currentUserProvider.overrideWithValue(owner), ...todayTestOverrides()],
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: SbTheme.light(),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const TodayScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('today_390', (tester) async {
    await pump(tester, const Size(390, 844));
    await expectLater(find.byType(TodayScreen), matchesGoldenFile('goldens/today_390.png'));
  });

  testWidgets('today_decline_390', (tester) async {
    await pump(tester, const Size(390, 844));
    await tester.tap(find.widgetWithText(SbSecondaryButton, 'Decline'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Fully booked'));
    await tester.pumpAndSettle();
    await expectLater(find.byType(TodayScreen), matchesGoldenFile('goldens/today_decline_390.png'));
  });

  testWidgets('today_shell_1280 (sidebar and Today)', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final tokens = InMemoryTokenStorage();
    await tokens.saveTokens(accessToken: 'a', refreshToken: 'r');
    await tokens.saveCachedUser(jsonEncode({'user': kOwnerUser.toJson(), 'tier': 'full', 'must_change_password': false}));
    final container = ProviderContainer(
      overrides: [
        tokenStorageProvider.overrideWithValue(tokens),
        authRepositoryProvider.overrideWithValue(FakeAuthRepository(tokens)),
        ...todayTestOverrides(),
      ],
    );
    addTearDown(container.dispose);
    await container.read(sessionControllerProvider.future);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(
          debugShowCheckedModeBanner: false,
          theme: SbTheme.light(),
          routerConfig: container.read(routerProvider),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(SbSidebar), findsOneWidget);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/today_shell_1280.png'));
  });

  testWidgets('today_1280', (tester) async {
    await pump(tester, const Size(1280, 900));
    await expectLater(find.byType(TodayScreen), matchesGoldenFile('goldens/today_1280.png'));
  });
}
