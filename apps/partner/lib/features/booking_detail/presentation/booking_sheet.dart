import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sb_core/sb_core.dart';
import 'package:sb_ui/sb_ui.dart';

import '../../../l10n/app_localizations.dart';
import '../../auth/application/providers.dart';
import '../../calendar/presentation/calendar_labels.dart';
import '../../today/application/today_controller.dart' show declineEnabledProvider, nowProvider;
import '../../today/presentation/today_labels.dart' show isLargeText;
import '../../today/presentation/widgets/decline_panel.dart';
import '../application/booking_detail_controller.dart';
import '../application/move_providers.dart';
import '../data/models/booking_action.dart';
import '../data/models/booking_detail.dart';
import '../data/models/move_request.dart';
import 'widgets/booking_sections.dart';
import 'widgets/message_thread.dart';
import 'widgets/move_panel.dart';
import 'widgets/no_show_panel.dart';

/// What the list that opened the booking already knew, shown until the detail arrives.
class BookingSeed {
  const BookingSeed({required this.clientName, required this.status, this.line});
  final String clientName;
  final String status;
  final String? line;
}

/// The booking detail (P-04), used by the phone sheet, the wide panel and the deep link.
class BookingSheet extends ConsumerStatefulWidget {
  const BookingSheet({super.key, required this.bookingId, required this.onClose, this.seed});
  final String bookingId;
  final VoidCallback onClose;
  final BookingSeed? seed;

  @override
  ConsumerState<BookingSheet> createState() => _BookingSheetState();
}

/// What is open under the buttons; one at a time.
enum _Panel { none, decline, move, noShow, message }

class _BookingSheetState extends ConsumerState<BookingSheet> {
  var _panel = _Panel.none;

  /// The last move went through; shown until the next panel opens.
  var _moved = false;
  var _closed = false;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: () => _controller.reload());
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  BookingDetailController get _controller => ref.read(bookingDetailProvider(widget.bookingId).notifier);

  void _show(_Panel panel) => setState(() {
    _panel = panel;
    _moved = false;
  });

  Future<void> _move(MoveRequest move) async {
    final ok = await _controller.perform(BookingAction.move, move: move);
    if (!mounted) return;
    // Either way the times have changed: ours moved, or the chosen one was taken.
    ref.invalidate(freeSlotsProvider);
    if (ok) {
      setState(() {
        // Something else may have been opened while the move was on its way.
        if (_panel == _Panel.move) _panel = _Panel.none;
        _moved = true;
      });
    }
  }

  void _message(BookingDetail booking, String name) {
    if (MediaQuery.sizeOf(context).width >= SbTokens.wideBreakpoint) {
      _show(_panel == _Panel.message ? _Panel.none : _Panel.message);
      return;
    }
    _show(_Panel.none);
    showSbSheet<void>(
      context,
      builder: (context) => FractionallySizedBox(
        heightFactor: 1,
        child: MessageThread(userId: booking.userId, name: name, fill: true, onClose: () => Navigator.pop(context)),
      ),
    );
  }

  /// A booking that is gone, or not this user's to see, closes with a message.
  void _closeIfUnavailable(AsyncValue<BookingDetailState> value) {
    final error = value.error;
    if (_closed || value.isLoading || error is! ApiError) return;
    final l10n = AppLocalizations.of(context);
    final message = switch (error.status) {
      404 => l10n.bookingGone,
      403 => l10n.actionNotAvailable,
      _ => null,
    };
    if (message == null) return;
    _closed = true;
    final messenger = ScaffoldMessenger.maybeOf(context);
    widget.onClose();
    messenger?.showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final provider = bookingDetailProvider(widget.bookingId);
    ref.listen(provider, (previous, next) {
      _closeIfUnavailable(next);
      // "Booking moved" is about the last thing done.
      if (_moved && next.value?.busy != null) setState(() => _moved = false);
      // The booking moved under us: the offered times are no longer right.
      final a = previous?.value?.detail;
      final b = next.value?.detail;
      if (a != null && b != null && a.slotKey != b.slotKey) {
        ref.invalidate(freeSlotsProvider);
      }
    });
    final value = ref.watch(provider);
    final l10n = AppLocalizations.of(context);
    final state = value.isLoading ? null : value.value;

    final children = <Widget>[
      if (state != null)
        ..._loaded(context, l10n, state)
      else ...[
        _header(context, l10n, name: widget.seed?.clientName ?? l10n.bookingTitleFallback, status: widget.seed?.status),
        if (widget.seed?.line case final line?) Text(line, style: context.text.bodyMedium),
        const SizedBox(height: SbTokens.gap16),
        if (value.hasError && !value.isLoading)
          SbErrorBanner(
            message: value.error is ApiError ? (value.error! as ApiError).message : '${value.error}',
            retryLabel: l10n.retry,
            onRetry: _controller.retry,
          )
        else ...const [
          SbSkeleton(height: SbTokens.buttonHeight),
          SizedBox(height: SbTokens.gap12),
          SbSkeleton(height: SbTokens.buttonHeight),
        ],
      ],
    ];

    return SingleChildScrollView(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
    );
  }

  Widget _header(BuildContext context, AppLocalizations l10n, {required String name, String? status}) {
    final known = status == null ? null : statusOf(status);
    final title = Semantics(header: true, child: Text(name, style: context.text.headlineSmall));
    final pill = known == null ? null : SbStatusPill(known, label: statusWord(l10n, status!));
    return Padding(
      padding: const EdgeInsets.only(bottom: SbTokens.gap8),
      child: Row(
        children: [
          // Large text: the pill drops under the name instead of squeezing it.
          Expanded(
            child: pill == null || isLargeText(context)
                ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [title, ?pill])
                : Row(
                    children: [
                      Expanded(child: title),
                      const SizedBox(width: SbTokens.gap8),
                      pill,
                    ],
                  ),
          ),
          IconButton(
            onPressed: widget.onClose,
            constraints: const BoxConstraints(minWidth: SbTokens.minTouch, minHeight: SbTokens.minTouch),
            icon: Icon(Icons.close, semanticLabel: l10n.close),
          ),
        ],
      ),
    );
  }

  List<Widget> _loaded(BuildContext context, AppLocalizations l10n, BookingDetailState state) {
    final booking = state.detail;
    final name = booking.clientName;
    final history = booking.isAccountHolder ? ref.watch(clientSummaryProvider(booking.userId)).value : null;
    final user = ref.watch(currentUserProvider);
    // The salon's clock, ticking once a minute: No-show appears when the booking starts.
    final salonNow = SalonClock.toSalonTime(ref.watch(nowProvider), user?.timeZone ?? SessionUser.defaultTimeZone);
    final actions = visibleActions(booking, user, salonNow: salonNow);
    final messageable = canMessage(booking, user);
    final line = [
      booking.segments.map((s) => s.serviceName).join(' + '),
      l10n.timeRange(minuteText(booking.startMinute), minuteText(booking.endMinute)),
      l10n.withStaff(booking.segments.map((s) => s.staffName).toSet().join(', ')),
    ].join(' · ');
    final habit = [
      if (history?.averageIntervalDays case final days? when days >= 7) l10n.usuallyEveryWeeks((days / 7).round()),
      if (booking.paymentMethod == 'card') l10n.paidByCard,
      if (booking.paymentMethod == 'pay_at_salon') l10n.payAtSalon,
    ].join(' · ');

    return [
      _header(context, l10n, name: name ?? l10n.walkIn, status: booking.status),
      Text(line, style: context.text.bodyMedium!.copyWith(color: SbColors.text2)),
      Text(dayText(booking.date), style: context.text.bodySmall),
      const SizedBox(height: SbTokens.gap12),
      if (state.isStale) ...[
        SbErrorBanner(message: l10n.offlineActionsDisabled, retryLabel: l10n.retry, onRetry: _controller.reload),
        const SizedBox(height: SbTokens.gap12),
      ],
      if (state.failure case final failure?) ...[
        SbErrorBanner(message: failure),
        const SizedBox(height: SbTokens.gap12),
      ],
      if (state.updatedElsewhere) ...[
        Semantics(liveRegion: true, child: Text(l10n.bookingUpdated, style: context.text.labelMedium)),
        const SizedBox(height: SbTokens.gap8),
      ],
      if (_moved) ...[
        Semantics(liveRegion: true, child: Text(l10n.moveDone, style: context.text.labelMedium)),
        const SizedBox(height: SbTokens.gap8),
      ],
      if (habit.isNotEmpty) ...[SbInfoStrip(habit), const SizedBox(height: SbTokens.gap12)],
      ..._actions(context, l10n, state, actions, salonNow: salonNow, messageable: messageable),
      BookingSections(booking: booking, history: history),
    ];
  }

  List<Widget> _actions(
    BuildContext context,
    AppLocalizations l10n,
    BookingDetailState state,
    List<BookingAction> actions, {
    required DateTime salonNow,
    required bool messageable,
  }) {
    final booking = state.detail;
    final canAct = !state.isStale && state.busy == null;
    final main = _mainAction(l10n, state, actions.where((a) => !a.isSecondary).toList());
    final canMove = actions.contains(BookingAction.move);
    final canNoShow = actions.contains(BookingAction.noShow);
    final name = booking.clientName ?? l10n.walkIn;

    VoidCallback? toggle(_Panel panel) => canAct ? () => _show(_panel == panel ? _Panel.none : panel) : null;
    final buttons = <Widget>[
      if (canMove) SbSecondaryButton(label: l10n.moveAction, compact: true, onPressed: toggle(_Panel.move)),
      if (messageable)
        SbSecondaryButton(
          label: l10n.messageAction,
          compact: true,
          onPressed: state.isStale ? null : () => _message(booking, name),
        ),
      if (canNoShow) SbSecondaryButton(label: l10n.noShowAction, compact: true, onPressed: toggle(_Panel.noShow)),
    ];

    final Widget? panel = switch (_panel) {
      _Panel.move when canMove => MovePanel(
        // A fresh panel if the booking moved or changed specialist.
        key: ValueKey(booking.slotKey),
        booking: booking,
        today: DateTime(salonNow.year, salonNow.month, salonNow.day),
        busy: state.busy == BookingAction.move,
        enabled: canAct,
        onMove: _move,
        onBack: () => _show(_Panel.none),
      ),
      _Panel.noShow when canNoShow => NoShowPanel(
        busy: state.busy == BookingAction.noShow,
        enabled: canAct,
        onConfirm: () => _controller.perform(BookingAction.noShow),
        onBack: () => _show(_Panel.none),
      ),
      _Panel.message when messageable => MessageThread(
        // Keeps the draft when something appears above it.
        key: ValueKey(booking.userId),
        userId: booking.userId,
        name: name,
        onClose: () => _show(_Panel.none),
      ),
      _ => null,
    };

    return [
      ?main,
      if (buttons.isNotEmpty) ...[
        if (main != null) const SizedBox(height: SbTokens.gap12),
        if (isLargeText(context))
          for (final (i, button) in buttons.indexed) ...[if (i > 0) const SizedBox(height: SbTokens.gap8), button]
        else
          Row(
            children: [
              for (final (i, button) in buttons.indexed) ...[
                if (i > 0) const SizedBox(width: SbTokens.gap8),
                Expanded(child: button),
              ],
            ],
          ),
      ],
      if (panel != null) ...[const SizedBox(height: SbTokens.gap12), panel],
    ];
  }

  /// The button (or pair) for the booking's next step, or the decline form in its place.
  Widget? _mainAction(AppLocalizations l10n, BookingDetailState state, List<BookingAction> actions) {
    if (actions.isEmpty) return null;
    final canAct = !state.isStale && state.busy == null;
    VoidCallback? run(BookingAction action) => canAct ? () => _controller.perform(action) : null;

    if (_panel == _Panel.decline && actions.contains(BookingAction.decline)) {
      return DeclinePanel(
        busy: state.busy == BookingAction.decline,
        enabled: !state.isStale,
        errorText: state.fieldError,
        onBack: () => _show(_Panel.none),
        onConfirm: (reason) => _controller.perform(BookingAction.decline, reason: reason),
      );
    }
    if (actions.contains(BookingAction.accept) || actions.contains(BookingAction.decline)) {
      final declineEnabled = ref.watch(declineEnabledProvider);
      return Row(
        children: [
          if (actions.contains(BookingAction.accept))
            Expanded(
              child: SbPrimaryButton(
                label: l10n.accept,
                loading: state.busy == BookingAction.accept,
                onPressed: run(BookingAction.accept),
              ),
            ),
          if (actions.contains(BookingAction.decline)) ...[
            const SizedBox(width: SbTokens.gap8),
            Expanded(
              child: SbSecondaryButton(
                label: l10n.decline,
                onPressed: canAct && declineEnabled ? () => _show(_Panel.decline) : null,
              ),
            ),
          ],
        ],
      );
    }
    final action = actions.first;
    return SbPrimaryButton(
      label: switch (action) {
        BookingAction.checkIn => l10n.checkIn,
        BookingAction.start => l10n.start,
        _ => l10n.complete,
      },
      loading: state.busy == action,
      onPressed: run(action),
    );
  }
}
