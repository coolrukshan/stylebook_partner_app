import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sb_core/sb_core.dart';
import 'package:stylebook_partner/features/auth/application/providers.dart';
import 'package:stylebook_partner/features/booking_detail/application/message_controller.dart';
import 'package:stylebook_partner/features/booking_detail/data/messaging_repository.dart';

import '../../support/booking_fakes.dart';

const _owner = SessionUser(id: 'u-1', fullName: 'Nimal', role: Role.owner, salonId: 's-1', salonName: 'Elegance');

void main() {
  late FakeMessagingRepository repo;
  late ProviderContainer c;
  final provider = messageProvider('cu-1');

  setUp(() => repo = FakeMessagingRepository());

  Future<MessageController> open() async {
    c = ProviderContainer(
      overrides: [
        currentUserProvider.overrideWithValue(_owner),
        ...bookingTestOverrides(messaging: repo),
      ],
    );
    addTearDown(c.dispose);
    c.listen(provider, (_, _) {});
    try {
      await c.read(provider.future);
    } catch (_) {}
    return c.read(provider.notifier);
  }

  MessageState state() => c.read(provider).requireValue;
  List<String> texts() => [for (final m in state().messages) m.content];

  test('opens the thread once and lists newest first', () async {
    repo.pages = {
      null: MessagePage([chatMessage('2', 'two', minute: 2), chatMessage('1', 'one', minute: 1)], null),
    };
    final n = await open();
    await n.poll();
    expect(repo.opened, [(salonId: 's-1', userId: 'cu-1')]);
    expect(texts(), ['two', 'one']);
  });

  test('earlier pages are added once and survive a poll', () async {
    repo.pages = {
      null: MessagePage([chatMessage('2', 'two', minute: 2)], 'c2'),
      'c2': MessagePage([chatMessage('1', 'one', minute: 1)], null),
    };
    final n = await open();
    await n.loadEarlier();
    repo.pages[null] = MessagePage([chatMessage('3', 'three', minute: 3), chatMessage('2', 'two', minute: 2)], 'c2');
    await n.poll();
    expect(texts(), ['three', 'two', 'one']);
    expect(state().nextCursor, isNull);
  });

  test('a sent message joins the thread, trimmed', () async {
    final n = await open();
    expect(await n.send('  hello  '), isTrue);
    expect(repo.sent.single.content, 'hello');
    expect(texts(), ['hello']);
  });

  test('empty text sends nothing', () async {
    final n = await open();
    expect(await n.send('   '), isFalse);
    expect(repo.sent, isEmpty);
  });

  test('a retry reuses the key, new text gets a new one', () async {
    final n = await open();
    repo.sendError = ApiError.server('down', 500);
    expect(await n.send('hello'), isFalse);
    expect(state().error?.message, 'down');
    await n.send('hello');
    await n.send('hello again');
    expect(repo.sent[0].key, repo.sent[1].key);
    expect(repo.sent[2].key, isNot(repo.sent[0].key));
  });

  test('a double tap sends once', () async {
    final n = await open();
    await Future.wait([n.send('hello'), n.send('hello')]);
    expect(repo.sent, hasLength(1));
  });

  test('a failed poll marks offline and keeps the messages; the next clears it', () async {
    repo.pages = {
      null: MessagePage([chatMessage('1', 'one')], null),
    };
    final n = await open();
    repo.listError = const ApiError(message: 'off', code: 'OFFLINE', isOffline: true);
    await n.poll();
    expect(state().offline, isTrue);
    expect(texts(), ['one']);
    repo.listError = null;
    await n.poll();
    expect(state().offline, isFalse);
  });

  test('a page that fails to load is not a failed send', () async {
    repo.pages = {
      null: MessagePage([chatMessage('2', 'two')], 'c2'),
    };
    final n = await open();
    repo.listError = ApiError.server('down', 500);
    await n.loadEarlier();
    expect(state().pageError?.message, 'down');
    expect(state().error, isNull);
    expect(state().nextCursor, 'c2');
  });

  test('a successful poll clears an offline send error', () async {
    final n = await open();
    repo.sendError = ApiError.offline();
    await n.send('hello');
    expect(state().offline, isTrue);
    await n.poll();
    expect(state().offline, isFalse);
    expect(state().error, isNull);
  });

  test('a message found by a refresh is not sent again under the old key', () async {
    final n = await open();
    repo.sendError = ApiError.server('down', 500);
    await n.send('hello');
    repo.pages = {
      null: MessagePage([chatMessage('9', 'hello', role: 'salon', senderId: 'u-1')], null),
    };
    await n.poll();
    expect(state().error, isNull);
    repo.sendError = null;
    await n.send('hello');
    expect(repo.sent[1].key, isNot(repo.sent[0].key));
  });

  testWidgets('polling stops while the app is hidden', (tester) async {
    final container = ProviderContainer(
      overrides: [
        currentUserProvider.overrideWithValue(_owner),
        ...bookingTestOverrides(messaging: repo, messagePoll: const Duration(seconds: 1)),
      ],
    );
    container.listen(provider, (_, _) {});
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(repo.listed, hasLength(2));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    await tester.pump(const Duration(seconds: 5));
    expect(repo.listed, hasLength(2));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(repo.listed, hasLength(3));
    container.dispose();
  });

  test('429 blocks sending for the time the API asks', () async {
    final n = await open();
    repo.sendError = const ApiError(message: 'Slow down', status: 429, retryAfter: 60);
    await n.send('hello');
    expect(state().blocked, isTrue);
    expect(await n.send('hello'), isFalse);
    expect(repo.sent, hasLength(1));
  });

  test('a thread that cannot be opened is an error', () async {
    repo.openError = const ApiError(message: 'no', code: 'THREAD_FORBIDDEN', status: 403);
    await open();
    expect(c.read(provider).error, isA<ApiError>());
  });
}
