import 'package:flutter/material.dart';
import 'package:sb_ui/sb_ui.dart';

import '../../../../l10n/app_localizations.dart';
import '../../../today/presentation/today_labels.dart' show isLargeText;
import '../../application/calendar_logic.dart';
import '../../data/models/calendar_models.dart';
import '../calendar_labels.dart';
import 'calendar_tile.dart';

const _timeColumn = 72.0 + SbTokens.gap8;

/// Phone list: one day, or a day header per date that has bookings.
class AgendaList extends StatelessWidget {
  const AgendaList({
    super.key,
    required this.data,
    required this.from,
    required this.to,
    required this.view,
    required this.filtered,
    this.emptyAction,
  });
  final PartnerCalendar data;
  final DateTime from;
  final DateTime to;
  final CalendarView view;

  /// True when one staff member is selected.
  final bool filtered;
  final Widget? emptyAction;

  @override
  Widget build(BuildContext context) {
    final children = view == CalendarView.day ? _day(context) : _range(context);
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(
        SbTokens.screenPadding,
        SbTokens.gap12,
        SbTokens.screenPadding,
        // Room to scroll the last card clear of the New booking button.
        SbTokens.fab + SbTokens.gap32,
      ),
      children: children,
    );
  }

  List<Widget> _day(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final entries = agendaFor(data, from);
    final off = <Widget>[
      for (final s in data.schedules)
        if (s.dayOn(from) case final day? when day.isOff)
          Padding(
            padding: const EdgeInsets.only(bottom: SbTokens.gap8),
            child: Text(
              filtered
                  ? (day.timeOffReason == null ? l10n.calNotWorking : l10n.calOffReason(day.timeOffReason!))
                  : l10n.calStaffOff(s.staffName),
              style: context.text.bodyMedium!.copyWith(color: SbColors.muted),
            ),
          ),
    ];
    return [
      ...off,
      for (final e in entries) _AgendaRow(entry: e),
      // A day off needs no "no bookings" on top of it.
      if (entries.isEmpty && !(filtered && off.isNotEmpty))
        SbEmptyState(title: l10n.calEmptyDay(dayText(from)), action: emptyAction),
    ];
  }

  List<Widget> _range(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final children = <Widget>[];
    for (var d = from; !d.isAfter(to); d = addDays(d, 1)) {
      final entries = agendaFor(data, d);
      if (entries.isEmpty) continue;
      children.add(
        Padding(
          padding: const EdgeInsets.symmetric(vertical: SbTokens.gap8),
          child: Text(dayText(d), style: context.text.titleMedium),
        ),
      );
      children.addAll([for (final e in entries) _AgendaRow(entry: e)]);
    }
    if (children.isEmpty) {
      return [SbEmptyState(title: l10n.calEmptyRange(dayText(from), dayText(to)), action: emptyAction)];
    }
    return children;
  }
}

class _AgendaRow extends StatelessWidget {
  const _AgendaRow({required this.entry});
  final CalendarEntry entry;

  @override
  Widget build(BuildContext context) {
    final time = Text(minuteText(entry.booking.startMinute), style: context.text.labelMedium);
    final tile = CalendarTile(booking: entry.booking, staffName: entry.staffName);
    return Padding(
      padding: const EdgeInsets.only(bottom: SbTokens.gap12),
      child: isLargeText(context)
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                time,
                const SizedBox(height: SbTokens.gap4),
                tile,
              ],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: _timeColumn,
                  child: Padding(
                    padding: const EdgeInsets.only(top: SbTokens.gap8),
                    child: time,
                  ),
                ),
                Expanded(child: tile),
              ],
            ),
    );
  }
}
