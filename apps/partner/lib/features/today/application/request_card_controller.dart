import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sb_core/sb_core.dart';

import '../../booking_detail/data/models/booking_action.dart';
import 'today_controller.dart';

enum CardPhase { idle, accepting, decliningOpen, declining, working, error }

/// What went wrong, mapped from `ApiError.code` / status (never from message text).
enum ActionFailureKind { conflict, notAvailable, validation, rateLimited, other }

class ActionFailure {
  const ActionFailure(this.kind, this.message, {this.retryAfter});
  final ActionFailureKind kind;
  final String message;
  final int? retryAfter;
}

class CardState {
  const CardState({this.phase = CardPhase.idle, this.failure});
  final CardPhase phase;
  final ActionFailure? failure;

  bool get busy => phase == CardPhase.accepting || phase == CardPhase.declining || phase == CardPhase.working;
}

/// A one-shot message for the screen's snackbar (the card may be gone by the time it shows).
class TodayNotice {
  const TodayNotice(this.kind, this.message, this.seq);
  final ActionFailureKind kind;
  final String message;
  final int seq;
}

class TodayNoticeNotifier extends Notifier<TodayNotice?> {
  var _seq = 0;
  @override
  TodayNotice? build() => null;

  void show(ActionFailureKind kind, String message) => state = TodayNotice(kind, message, ++_seq);
}

final todayNoticeProvider = NotifierProvider<TodayNoticeNotifier, TodayNotice?>(TodayNoticeNotifier.new);

ActionFailure mapActionError(Object e) {
  if (e is! ApiError) return ActionFailure(ActionFailureKind.other, '$e');
  return switch (e.status) {
    404 || 409 => ActionFailure(ActionFailureKind.conflict, e.message),
    403 => ActionFailure(ActionFailureKind.notAvailable, e.message),
    422 => ActionFailure(ActionFailureKind.validation, e.message),
    429 => ActionFailure(ActionFailureKind.rateLimited, e.message, retryAfter: e.retryAfter),
    _ => ActionFailure(ActionFailureKind.other, e.message),
  };
}

/// One controller per booking card. Guards double taps and owns the idempotency key of the
/// current attempt. OTP_REQUIRED never reaches here as a retry: the interceptor parks and
/// retries the call; if the user cancels it arrives as a plain failure (no loop).
class RequestCardController extends Notifier<CardState> {
  RequestCardController(this.bookingId);
  final String bookingId;

  /// The last attempt whose outcome is unknown. Its key is only good for the same request.
  ({BookingAction action, String? reason, String key})? _attempt;

  @override
  CardState build() => const CardState();

  Future<void> accept() => _run(BookingAction.accept, CardPhase.accepting);

  void openDecline() {
    if (state.busy) return;
    state = const CardState(phase: CardPhase.decliningOpen);
  }

  void closeDecline() {
    if (state.busy) return;
    state = const CardState();
  }

  Future<void> decline(String reason) => _run(BookingAction.decline, CardPhase.declining, reason: reason);

  /// Check in / Start / Complete from the in-chair row.
  Future<void> advance(BookingAction action) => _run(action, CardPhase.working);

  Future<void> _run(BookingAction action, CardPhase phase, {String? reason}) async {
    if (state.busy) return;
    final backTo = state.phase == CardPhase.decliningOpen || phase == CardPhase.declining
        ? CardPhase.decliningOpen
        : CardPhase.idle;
    state = CardState(phase: phase);
    final today = ref.read(todayControllerProvider.notifier);
    final last = _attempt;
    final key = last != null && last.action == action && last.reason == reason
        ? last.key
        : ref.read(uuidProvider).v4();
    _attempt = (action: action, reason: reason, key: key);
    try {
      final result = await ref
          .read(bookingActionsRepositoryProvider)
          .perform(bookingId, action, reason: reason, idempotencyKey: key);
      _attempt = null;
      if (action == BookingAction.accept || action == BookingAction.decline) {
        today.removeNeedsAction(bookingId);
      } else {
        today.applyStatus(bookingId, result.status);
      }
      state = const CardState();
      await today.refresh();
    } catch (e) {
      final failure = mapActionError(e);
      // Keep the key only when the outcome is unknown (network / 5xx): the retry is the same attempt.
      if (!isTransportError(e)) _attempt = null;
      final notice = ref.read(todayNoticeProvider.notifier);
      switch (failure.kind) {
        case ActionFailureKind.conflict:
          today.removeNeedsAction(bookingId);
          notice.show(failure.kind, failure.message);
          state = const CardState();
          await today.refresh();
        case ActionFailureKind.notAvailable:
          notice.show(failure.kind, failure.message);
          state = CardState(phase: backTo, failure: failure);
          await today.refresh();
        case ActionFailureKind.validation:
          state = CardState(phase: backTo, failure: failure);
        case ActionFailureKind.rateLimited || ActionFailureKind.other:
          notice.show(failure.kind, failure.message);
          state = CardState(phase: backTo, failure: failure);
      }
    }
  }
}

final requestCardControllerProvider = NotifierProvider.family<RequestCardController, CardState, String>(
  RequestCardController.new,
);
