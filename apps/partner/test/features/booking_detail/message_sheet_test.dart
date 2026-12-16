import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:sb_core/sb_core.dart';
import 'package:sb_ui/sb_ui.dart';
import 'package:stylebook_partner/features/booking_detail/application/message_controller.dart';
import 'package:stylebook_partner/features/booking_detail/data/messaging_repository.dart';

import '../../support/booking_fakes.dart';
import 'booking_sheet_test.dart' show pumpBooking;

Finder get _send => find.widgetWithText(SbPrimaryButton, 'Send');

Future<void> _open(
  WidgetTester tester,
  FakeMessagingRepository messaging, {
  Size size = const Size(390, 844),
  double textScale = 1,
}) async {
  await pumpBooking(
    tester,
    repo: FakeBookingDetailRepository(),
    messaging: messaging,
    size: size,
    textScale: textScale,
  );
  final button = find.widgetWithText(SbSecondaryButton, 'Message');
  await tester.ensureVisible(button);
  await tester.pumpAndSettle();
  await tester.tap(button);
  await tester.pumpAndSettle();
}

FakeMessagingRepository _thread() => FakeMessagingRepository()
  ..pages = {
    null: MessagePage([
      chatMessage('2', 'See you then', role: 'salon', senderId: 'u-1', minute: 2),
      chatMessage('1', 'Running 5 minutes late', senderId: 'cu-1', name: 'Sarah Connor', minute: 1),
    ], null),
  };

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  testWidgets('nothing is opened until Message is tapped', (tester) async {
    final messaging = FakeMessagingRepository();
    await pumpBooking(tester, repo: FakeBookingDetailRepository(), messaging: messaging);
    expect(messaging.opened, isEmpty);
  });

  testWidgets('a phone opens a sheet with the thread; Send waits for text', (tester) async {
    final messaging = _thread();
    await _open(tester, messaging);
    expect(find.text('Message Sarah Connor'), findsOneWidget);
    expect(find.byType(SbMessageBubble), findsNWidgets(2));
    expect(find.text('Sent in the app.'), findsOneWidget);
    expect(tester.widget<SbPrimaryButton>(_send).onPressed, isNull);
    await tester.enterText(find.byType(TextFormField), 'No problem');
    await tester.pump();
    await tester.tap(_send);
    await tester.pumpAndSettle();
    expect(find.byType(SbMessageBubble), findsNWidgets(3));
    expect(tester.widget<TextFormField>(find.byType(TextFormField)).controller!.text, isEmpty);
  });

  testWidgets('a failed send keeps the text and retries with the same key', (tester) async {
    final messaging = FakeMessagingRepository()..sendError = ApiError.server('Server down', 500);
    await _open(tester, messaging);
    expect(find.text('No messages yet'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField), 'Hello');
    await tester.pump();
    await tester.tap(_send);
    await tester.pumpAndSettle();
    expect(find.text('Server down'), findsOneWidget);
    messaging.sendError = null;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(messaging.sent[0].key, messaging.sent[1].key);
    expect(find.text('Server down'), findsNothing);
    expect(find.byType(SbMessageBubble), findsOneWidget);
    expect(tester.widget<TextFormField>(find.byType(TextFormField)).controller!.text, isEmpty);
  });

  testWidgets('Retry waits out a 429', (tester) async {
    final messaging = FakeMessagingRepository()
      ..sendError = const ApiError(message: 'Slow down', status: 429, retryAfter: 60);
    await _open(tester, messaging);
    await tester.enterText(find.byType(TextFormField), 'Hello');
    await tester.pump();
    await tester.tap(_send);
    await tester.pumpAndSettle();
    expect(find.text('Slow down'), findsOneWidget);
    expect(find.text('Retry'), findsNothing);
    await tester.pump(const Duration(seconds: 61));
    expect(find.text('Retry'), findsOneWidget);
  });

  testWidgets('a lost reply that a refresh finds empties the field', (tester) async {
    final messaging = FakeMessagingRepository()..sendError = ApiError.server('Server down', 500);
    await _open(tester, messaging);
    await tester.enterText(find.byType(TextFormField), 'Hello');
    await tester.pump();
    await tester.tap(_send);
    await tester.pumpAndSettle();
    messaging.pages = {
      null: MessagePage([chatMessage('9', 'Hello', role: 'salon', senderId: 'u-1')], null),
    };
    final container = ProviderScope.containerOf(tester.element(find.byType(SbComposer)));
    await container.read(messageProvider('cu-1').notifier).poll();
    await tester.pumpAndSettle();
    expect(tester.widget<TextFormField>(find.byType(TextFormField)).controller!.text, isEmpty);
    expect(find.text('Server down'), findsNothing);
    expect(find.byType(SbMessageBubble), findsOneWidget);
  });

  testWidgets('editing the text makes it a new message', (tester) async {
    final messaging = FakeMessagingRepository()..sendError = ApiError.server('Server down', 500);
    await _open(tester, messaging);
    for (final text in ['Hello', 'Hello!', 'Hello']) {
      await tester.enterText(find.byType(TextFormField), text);
      await tester.pump();
      if (text == 'Hello') {
        await tester.tap(_send);
        await tester.pumpAndSettle();
      }
    }
    expect(messaging.sent[1].key, isNot(messaging.sent[0].key));
  });

  testWidgets('a client that cannot be messaged is said plainly', (tester) async {
    final messaging = FakeMessagingRepository()
      ..openError = const ApiError(message: 'x', code: 'THREAD_FORBIDDEN', status: 403);
    await _open(tester, messaging);
    expect(find.text("You can't message this client"), findsOneWidget);
    expect(_send, findsNothing);
  });

  testWidgets('offline opening offers Retry', (tester) async {
    final messaging = FakeMessagingRepository()..openError = ApiError.offline();
    await _open(tester, messaging);
    expect(find.text('You are offline'), findsOneWidget);
    messaging.openError = null;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(_send, findsOneWidget);
  });

  testWidgets('a wide screen shows the thread inside the panel', (tester) async {
    await _open(tester, _thread(), size: const Size(1280, 900));
    expect(find.byType(BottomSheet), findsNothing);
    expect(find.byType(SbMessageBubble), findsNWidgets(2));
  });

  testWidgets('large text does not overflow', (tester) async {
    await _open(tester, _thread(), textScale: 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets('message_sheet_390', (tester) async {
    await _open(tester, _thread());
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/message_sheet_390.png'));
  });
}
