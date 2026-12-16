import 'dart:async';

import 'package:flutter/widgets.dart' show AppLifecycleListener, AppLifecycleState, WidgetsBinding;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sb_core/sb_core.dart';

import '../../auth/application/providers.dart';
import '../../today/application/today_controller.dart' show uuidProvider;
import '../data/messaging_repository.dart';

final messagingRepositoryProvider = Provider<MessagingRepository>(
  (ref) => MessagingRepository(dio: ref.watch(dioProvider)),
);

/// How often an open thread is refetched. Null turns polling off (tests).
final messagePollIntervalProvider = Provider<Duration?>((ref) => const Duration(seconds: 15));

class MessageState {
  const MessageState({
    required this.threadId,
    this.messages = const [],
    this.nextCursor,
    this.loadingEarlier = false,
    this.sending = false,
    this.offline = false,
    this.blocked = false,
    this.error,
    this.pageError,
    this.delivered,
  });

  final String threadId;

  /// Newest first.
  final List<ChatMessage> messages;

  /// Set while there are older messages to fetch.
  final String? nextCursor;
  final bool loadingEarlier;
  final bool sending;

  /// The last request could not reach the server.
  final bool offline;

  /// The API asked to wait before the next message (429).
  final bool blocked;

  /// Why the last send failed.
  final ApiError? error;

  /// Text whose send seemed to fail but which a refresh then found in the thread.
  final String? delivered;

  /// Why older messages could not be loaded.
  final ApiError? pageError;

  MessageState copyWith({
    List<ChatMessage>? messages,
    String? Function()? nextCursor,
    bool? loadingEarlier,
    bool? sending,
    bool? offline,
    bool? blocked,
    ApiError? Function()? error,
    ApiError? Function()? pageError,
    String? Function()? delivered,
  }) => MessageState(
    threadId: threadId,
    messages: messages ?? this.messages,
    nextCursor: nextCursor == null ? this.nextCursor : nextCursor(),
    loadingEarlier: loadingEarlier ?? this.loadingEarlier,
    sending: sending ?? this.sending,
    offline: offline ?? this.offline,
    blocked: blocked ?? this.blocked,
    error: error == null ? this.error : error(),
    pageError: pageError == null ? this.pageError : pageError(),
    delivered: delivered == null ? this.delivered : delivered(),
  );
}

/// Both lists merged by id, newest first.
List<ChatMessage> _merge(List<ChatMessage> a, List<ChatMessage> b) {
  final byId = {for (final m in a) m.id: m, for (final m in b) m.id: m};
  return byId.values.toList()..sort((x, y) => y.createdAt.compareTo(x.createdAt));
}

/// The thread with one client, by user id.
class MessageController extends AsyncNotifier<MessageState> {
  MessageController(this.userId);
  final String userId;

  /// The unsent text and its key: sending the same text again is the same attempt.
  ({String text, String key})? _attempt;

  MessagingRepository get _repo => ref.read(messagingRepositoryProvider);

  @override
  Future<MessageState> build() async {
    ref.watch(sessionEpochProvider);
    final salonId = ref.watch(currentUserProvider)?.salonId;
    if (salonId == null) throw ApiError.server();
    final every = ref.watch(messagePollIntervalProvider);
    if (every != null) {
      // Fetching marks messages read, so nothing is fetched while nobody can see them.
      final timer = Timer.periodic(every, (_) {
        if (_appVisible) poll();
      });
      final lifecycle = AppLifecycleListener(onShow: poll);
      ref.onDispose(() {
        timer.cancel();
        lifecycle.dispose();
      });
    }
    final threadId = await _repo.openThread(salonId: salonId, userId: userId);
    final page = await _repo.messages(threadId);
    return MessageState(threadId: threadId, messages: page.items, nextCursor: page.nextCursor);
  }

  static bool get _appVisible => switch (WidgetsBinding.instance.lifecycleState) {
    AppLifecycleState.hidden || AppLifecycleState.paused || AppLifecycleState.detached => false,
    _ => true,
  };

  /// Edited text is a new message.
  void textChanged(String text) {
    if (state.value?.sending ?? false) return;
    if (_attempt?.text != text.trim()) _attempt = null;
  }

  /// Whether [page] holds the unsent text as a message of ours that was not there before.
  bool _arrived(MessagePage page, List<ChatMessage> known) {
    final text = _attempt?.text;
    if (text == null) return false;
    final userId = ref.read(currentUserProvider)?.id;
    final ids = {for (final m in known) m.id};
    return page.items.any(
      (m) => !ids.contains(m.id) && m.senderRole == 'salon' && m.senderId == userId && m.content == text,
    );
  }

  Future<void> retry() async {
    state = const AsyncLoading();
    ref.invalidateSelf();
  }

  Future<void> poll() async {
    final before = state.value;
    if (before == null || state.isLoading) return;
    try {
      final page = await _repo.messages(before.threadId);
      if (!ref.mounted) return;
      final now = state.requireValue;
      final arrived = _arrived(page, now.messages);
      final text = _attempt?.text;
      if (arrived) _attempt = null;
      state = AsyncData(
        now.copyWith(
          messages: _merge(now.messages, page.items),
          offline: false,
          // Back online, or the message did get there.
          error: arrived || (now.error?.isOffline ?? false) ? () => null : null,
          delivered: arrived ? () => text : null,
        ),
      );
    } on ApiError catch (e) {
      if (!ref.mounted) return;
      state = AsyncData(state.requireValue.copyWith(offline: e.isOffline));
    }
  }

  Future<void> loadEarlier() async {
    final before = state.value;
    final cursor = before?.nextCursor;
    if (before == null || cursor == null || before.loadingEarlier) return;
    state = AsyncData(before.copyWith(loadingEarlier: true, pageError: () => null));
    try {
      final page = await _repo.messages(before.threadId, cursor: cursor);
      if (!ref.mounted) return;
      final now = state.requireValue;
      state = AsyncData(
        now.copyWith(
          messages: _merge(now.messages, page.items),
          nextCursor: () => page.nextCursor,
          loadingEarlier: false,
        ),
      );
    } on ApiError catch (e) {
      if (!ref.mounted) return;
      state = AsyncData(state.requireValue.copyWith(loadingEarlier: false, pageError: () => e));
    }
  }

  /// True once the API has the message; the caller then clears the field.
  Future<bool> send(String text) async {
    final content = text.trim();
    final before = state.value;
    if (before == null || content.isEmpty || before.sending || before.blocked) return false;
    final attempt = _attempt?.text == content ? _attempt! : (text: content, key: ref.read(uuidProvider).v4());
    _attempt = attempt;
    state = AsyncData(before.copyWith(sending: true, error: () => null, delivered: () => null));
    final keepAlive = ref.keepAlive(); // closing the thread must not drop the outcome
    try {
      final message = await _repo.send(before.threadId, content: content, idempotencyKey: attempt.key);
      _attempt = null;
      if (!ref.mounted) return true;
      final now = state.requireValue;
      state = AsyncData(now.copyWith(messages: _merge(now.messages, [message]), sending: false, offline: false));
      return true;
    } on ApiError catch (e) {
      if (!ref.mounted) return false;
      final wait = e.status == 429 ? e.retryAfter : null;
      if (wait != null) {
        final timer = Timer(Duration(seconds: wait), () {
          if (ref.mounted) state = AsyncData(state.requireValue.copyWith(blocked: false));
        });
        ref.onDispose(timer.cancel);
      }
      state = AsyncData(
        state.requireValue.copyWith(sending: false, offline: e.isOffline, blocked: wait != null, error: () => e),
      );
      return false;
    } finally {
      keepAlive.close();
    }
  }
}

final messageProvider = AsyncNotifierProvider.autoDispose.family<MessageController, MessageState, String>(
  MessageController.new,
  retry: (_, _) => null,
);
