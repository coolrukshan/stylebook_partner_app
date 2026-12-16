import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sb_core/sb_core.dart';
import 'package:sb_ui/sb_ui.dart';

import '../../../../l10n/app_localizations.dart';
import '../../../../shared/availability/availability_repository.dart';
import '../../../calendar/presentation/calendar_labels.dart';
import '../../application/move_providers.dart';
import '../../data/models/booking_detail.dart';
import '../../data/models/move_request.dart';

/// The API refuses dates further ahead than this.
const _maxDaysAhead = 60;

/// Free times from the API for one specialist and day; picking one and confirming moves the booking.
class MovePanel extends ConsumerStatefulWidget {
  const MovePanel({
    super.key,
    required this.booking,
    required this.today,
    required this.busy,
    required this.enabled,
    required this.onMove,
    required this.onBack,
  });
  final BookingDetail booking;

  /// Today at the salon, as a plain date.
  final DateTime today;
  final bool busy;

  /// False while offline or another action runs.
  final bool enabled;
  final ValueChanged<MoveRequest> onMove;
  final VoidCallback onBack;

  @override
  ConsumerState<MovePanel> createState() => _MovePanelState();
}

class _MovePanelState extends ConsumerState<MovePanel> {
  late DateTime _date = widget.booking.date.isBefore(widget.today) ? widget.today : widget.booking.date;
  late String _staffId = widget.booking.segments.first.staffId;
  int? _selected;

  SlotQuery get _query =>
      (staffId: _staffId, date: _date, services: widget.booking.segments.map((s) => s.serviceId).join(','));

  Future<void> _pickDay() async {
    final last = DateTime(widget.today.year, widget.today.month, widget.today.day + _maxDaysAhead);
    final picked = await showDatePicker(
      context: context,
      initialDate: _date.isAfter(last) ? last : _date,
      firstDate: widget.today,
      lastDate: last,
      currentDate: widget.today,
    );
    if (picked == null || !mounted) return;
    setState(() {
      _date = DateTime(picked.year, picked.month, picked.day);
      _selected = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final booking = widget.booking;
    final current = booking.segments.first;
    // A refetched list may no longer hold the chosen time.
    ref.listen(freeSlotsProvider(_query), (_, next) {
      if (next.isLoading) setState(() => _selected = null);
    });
    final slots = ref.watch(freeSlotsProvider(_query));
    final wide = MediaQuery.sizeOf(context).width >= SbTokens.wideBreakpoint;
    final staff = wide ? ref.watch(moveStaffProvider).value ?? const [] : const [];
    final staffName = staff.where((s) => s.id == _staffId).firstOrNull?.name ?? current.staffName;
    final isToday = _date == widget.today;
    final length = booking.segments.fold(0, (sum, s) => sum + s.durationMinutes);
    final free = slots.isLoading ? null : slots.value;
    // Segments do not say which options or add-ons were booked, so the API may assume less time.
    final tooShort = free != null && free.any((s) => s.durationMinutes < length);
    final selected = !tooShort && (free?.any((s) => s.startMinute == _selected) ?? false) ? _selected : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            isToday ? l10n.moveFreeTimesToday(staffName) : l10n.moveFreeTimesOn(staffName, dayText(_date)),
            style: context.text.labelLarge,
          ),
        ),
        if (staff.length > 1) ...[
          const SizedBox(height: SbTokens.gap8),
          Semantics(
            container: true,
            label: l10n.moveSpecialist,
            child: Wrap(
              spacing: SbTokens.gap8,
              children: [
                for (final s in staff)
                  SbChoiceChip(
                    label: s.name,
                    selected: s.id == _staffId,
                    onTap: () => setState(() {
                      _staffId = s.id;
                      _selected = null;
                    }),
                  ),
              ],
            ),
          ),
        ],
        const SizedBox(height: SbTokens.gap8),
        if (slots.isLoading)
          Semantics(
            label: l10n.loading,
            child: Wrap(
              spacing: SbTokens.gap8,
              runSpacing: SbTokens.gap8,
              children: [
                for (var i = 0; i < 4; i++)
                  const SbSkeleton(width: SbTokens.dateColumnWidth, height: SbTokens.minTouch, radius: SbTokens.rChip),
              ],
            ),
          )
        else if (slots.hasError)
          SbErrorBanner(
            message: slots.error is ApiError ? (slots.error! as ApiError).message : '${slots.error}',
            retryLabel: l10n.retry,
            onRetry: () => ref.invalidate(freeSlotsProvider(_query)),
          )
        else if (tooShort)
          Text(l10n.moveTooShort, style: context.text.bodyMedium)
        else if (free!.isEmpty)
          Text(isToday ? l10n.moveEmptyToday : l10n.moveEmptyOn(dayText(_date)), style: context.text.bodyMedium)
        else
          _chips(free, selected),
        if (_date == booking.date && _staffId == current.staffId && !tooShort) ...[
          const SizedBox(height: SbTokens.gap4),
          Text(l10n.moveOverlapHint, style: context.text.bodySmall),
        ],
        if (!tooShort)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: SbTextLink(text: l10n.movePickAnotherDay, onTap: _pickDay),
          ),
        const SizedBox(height: SbTokens.gap8),
        SbPrimaryButton(
          label: l10n.moveBooking,
          loading: widget.busy,
          onPressed: selected == null || !widget.enabled
              ? null
              : () => widget.onMove(
                  MoveRequest(
                    date: _date,
                    startMinute: selected,
                    staffId: _staffId == current.staffId ? null : _staffId,
                  ),
                ),
        ),
        const SizedBox(height: SbTokens.gap8),
        SbSecondaryButton(label: l10n.back, onPressed: widget.busy ? null : widget.onBack),
      ],
    );
  }

  Widget _chips(List<FreeSlot> free, int? selected) => Wrap(
    spacing: SbTokens.gap8,
    runSpacing: SbTokens.gap4,
    children: [
      for (final slot in free)
        SbChoiceChip(
          label: minuteText(slot.startMinute),
          amber: true,
          selected: slot.startMinute == selected,
          onTap: () => setState(() => _selected = slot.startMinute),
        ),
    ],
  );
}
