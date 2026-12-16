import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:sb_ui/sb_ui.dart';

import '../../../../l10n/app_localizations.dart';
import '../../application/calendar_logic.dart';
import '../../data/models/calendar_models.dart';
import '../calendar_labels.dart';
import 'calendar_tile.dart';

/// Web/tablet Week view: seven day columns, Monday first. Scrolls with the page.
class WeekGrid extends StatelessWidget {
  const WeekGrid({super.key, required this.data, required this.from, required this.filtered});
  final PartnerCalendar data;
  final DateTime from;

  /// True when one staff member is selected.
  final bool filtered;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) => SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: SizedBox(
        width: math.max(c.maxWidth, SbTokens.calendarDayMinWidth * 7),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < 7; i++)
              Expanded(
                child: KeyedSubtree(key: const ValueKey('week-day'), child: _day(context, addDays(from, i))),
              ),
          ],
        ),
      ),
    ),
  );

  Widget _day(BuildContext context, DateTime date) {
    final off = dayOffLines(AppLocalizations.of(context), data, date, filtered: filtered);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: SbTokens.gap4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(dayText(date), style: context.text.labelMedium),
          if (off.isNotEmpty) Text(off.join('\n'), style: context.text.bodySmall),
          const SizedBox(height: SbTokens.gap8),
          for (final e in agendaFor(data, date))
            Padding(
              padding: const EdgeInsets.only(bottom: SbTokens.gap8),
              child: CalendarTile(
                booking: e.booking,
                staffName: e.staffName,
                subtitle: '${minuteText(e.booking.startMinute)} · ${e.booking.services.join(' + ')} · ${e.staffName}',
              ),
            ),
        ],
      ),
    );
  }
}

/// Web/tablet List view, days off included. No price column: the calendar API carries none.
class BookingTable extends StatelessWidget {
  const BookingTable({super.key, required this.data, required this.from, required this.to, required this.filtered});
  final PartnerCalendar data;
  final DateTime from;
  final DateTime to;

  /// True when one staff member is selected.
  final bool filtered;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final rows = [
      for (var d = from; !d.isAfter(to); d = addDays(d, 1)) ...[
        ..._offRows(context, d),
        for (final e in agendaFor(data, d)) _bookingRow(context, d, e),
      ],
    ];
    if (rows.isEmpty) return const SizedBox.shrink();
    return LayoutBuilder(
      builder: (context, c) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: ConstrainedBox(
          constraints: BoxConstraints(minWidth: c.maxWidth),
          child: SbCard(
            padding: EdgeInsets.zero,
            child: DataTable(
              showCheckboxColumn: false,
              columns: [
                for (final label in [
                  l10n.calColTime,
                  l10n.calColClient,
                  l10n.calColService,
                  l10n.calColStaff,
                  l10n.calColStatus,
                ])
                  DataColumn(label: Text(label)),
              ],
              rows: rows,
            ),
          ),
        ),
      ),
    );
  }

  List<DataRow> _offRows(BuildContext context, DateTime date) {
    final l10n = AppLocalizations.of(context);
    final (:nobodyWorks, :off) = offOn(data, date);
    DataRow row(String staff, String what) => DataRow(
      cells: [
        DataCell(Text(dayText(date), style: context.text.bodySmall)),
        const DataCell(SizedBox.shrink()),
        const DataCell(SizedBox.shrink()),
        DataCell(Text(staff, style: context.text.bodySmall)),
        DataCell(Text(what, style: context.text.bodySmall)),
      ],
    );
    return [
      if (nobodyWorks) row('', filtered ? l10n.calNotWorking : l10n.calNoOneWorking),
      for (final o in off) row(o.staffName, offText(l10n, o.reason)),
    ];
  }

  DataRow _bookingRow(BuildContext context, DateTime date, CalendarEntry entry) {
    final l10n = AppLocalizations.of(context);
    return DataRow(
      onSelectChanged: (_) => openCalendarBooking(context, entry.booking),
      cells: [
        DataCell(Text('${dayText(date)}, ${minuteText(entry.booking.startMinute)}')),
        DataCell(Text(entry.booking.clientName)),
        DataCell(Text(entry.booking.services.join(' + '))),
        DataCell(Text(entry.staffName)),
        DataCell(
          SbStatusPill(
            statusOf(entry.booking.status) ?? SbStatus.cancelled,
            label: statusWord(l10n, entry.booking.status),
          ),
        ),
      ],
    );
  }
}
