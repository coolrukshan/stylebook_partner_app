import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sb_core/sb_core.dart';
import 'package:sb_ui/sb_ui.dart';

import '../../../l10n/app_localizations.dart';
import '../../auth/application/providers.dart';
import '../../calendar/presentation/calendar_labels.dart';
import '../../today/application/today_controller.dart' show declineEnabledProvider;
import '../../today/presentation/today_labels.dart' show isLargeText;
import '../../today/presentation/widgets/decline_panel.dart';
import '../application/booking_detail_controller.dart';
import '../data/models/booking_action.dart';
import 'widgets/booking_sections.dart';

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

class _BookingSheetState extends ConsumerState<BookingSheet> {
  var _declining = false;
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
    ref.listen(provider, (_, next) => _closeIfUnavailable(next));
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
    final summary = name == null ? null : ref.watch(clientSummaryProvider(booking.userId)).value;
    // For a booking made for someone else, the account's history belongs to another person.
    final history = summary?.fullName == name ? summary : null;
    final actions = visibleActions(booking, ref.watch(currentUserProvider));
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
      if (habit.isNotEmpty) ...[SbInfoStrip(habit), const SizedBox(height: SbTokens.gap12)],
      if (actions.isNotEmpty) _actions(l10n, state, actions),
      BookingSections(booking: booking, history: history),
    ];
  }

  Widget _actions(AppLocalizations l10n, BookingDetailState state, List<BookingAction> actions) {
    final canAct = !state.isStale && state.busy == null;
    VoidCallback? run(BookingAction action) => canAct ? () => _controller.perform(action) : null;

    if (_declining && actions.contains(BookingAction.decline)) {
      return DeclinePanel(
        busy: state.busy == BookingAction.decline,
        enabled: !state.isStale,
        errorText: state.fieldError,
        onBack: () => setState(() => _declining = false),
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
                onPressed: canAct && declineEnabled ? () => setState(() => _declining = true) : null,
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
