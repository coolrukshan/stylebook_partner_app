import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:sb_ui/sb_ui.dart';

import '../../../../l10n/app_localizations.dart';
import '../../application/calendar_logic.dart';
import '../../data/models/calendar_models.dart';
import '../calendar_labels.dart';
import 'calendar_tile.dart';

const _dayMinWidth = 140.0;

/// Web/tablet Week view: seven day columns, Monday first.
class WeekGrid extends StatelessWidget {
  const WeekGrid({super.key, required this.data, required this.from});
  final PartnerCalendar data;
  final DateTime from;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) => SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: SizedBox(
        width: math.max(c.maxWidth, _dayMinWidth * 7),
        height: c.maxHeight,
        child: SingleChildScrollView(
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
    ),
  );

  Widget _day(BuildContext context, DateTime date) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: SbTokens.gap4),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(dayText(date), style: context.text.labelMedium),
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

/// Web/tablet List view. No price column: the calendar API carries none.
class BookingTable extends StatelessWidget {
  const BookingTable({super.key, required this.data, required this.from, required this.to, this.emptyAction});
  final PartnerCalendar data;
  final DateTime from;
  final DateTime to;
  final Widget? emptyAction;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final rows = [
      for (var d = from; !d.isAfter(to); d = addDays(d, 1))
        for (final e in agendaFor(data, d)) (date: d, entry: e),
    ];
    if (rows.isEmpty) {
      return Align(
        alignment: Alignment.topCenter,
        child: SbEmptyState(title: l10n.calEmptyRange(dayText(from), dayText(to)), action: emptyAction),
      );
    }
    return LayoutBuilder(
      builder: (context, c) => SingleChildScrollView(
        child: SingleChildScrollView(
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
                rows: [
                  for (final (:date, :entry) in rows)
                    DataRow(
                      onSelectChanged: (_) => openBooking(context),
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
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
