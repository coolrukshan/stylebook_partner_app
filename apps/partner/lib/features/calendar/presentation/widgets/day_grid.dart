import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:sb_ui/sb_ui.dart';

import '../../../../l10n/app_localizations.dart';
import '../../application/calendar_logic.dart';
import '../../data/models/calendar_models.dart';
import '../calendar_labels.dart';
import 'calendar_tile.dart';

const _perMinute = SbTokens.calendarHourHeight / 60;

/// Minutes the smallest card (a touch target) covers.
final _minCardMinutes = (SbTokens.minTouch / _perMinute).ceil();

/// Web/tablet Day view: a column per staff member against a time gutter.
class DayGrid extends StatelessWidget {
  const DayGrid({super.key, required this.data, required this.date, this.nowMinute});
  final PartnerCalendar data;
  final DateTime date;

  /// Set only when [date] is today.
  final int? nowMinute;

  /// Passes a drag the hours cannot use on to the page around the grid.
  bool _scrollPage(BuildContext context, OverscrollNotification n) {
    final page = Scrollable.maybeOf(context, axis: Axis.vertical)?.position;
    if (page != null && n.dragDetails != null) {
      page.jumpTo((page.pixels + n.overscroll).clamp(page.minScrollExtent, page.maxScrollExtent));
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final hours = hourBounds([for (final s in data.schedules) ?s.dayOn(date)], minMinutes: _minCardMinutes);
    final top = hours.start * 60;
    final height = (hours.end - hours.start) * SbTokens.calendarHourHeight;
    final now = nowMinute;
    return LayoutBuilder(
      builder: (context, c) {
        final count = math.max(data.schedules.length, 1);
        final column = math.max(SbTokens.calendarColumnMinWidth, (c.maxWidth - SbTokens.calendarGutter) / count);
        final width = SbTokens.calendarGutter + column * count;
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SizedBox(
            width: width,
            height: c.maxHeight,
            child: Column(
              children: [
                Row(
                  children: [
                    const SizedBox(width: SbTokens.calendarGutter),
                    for (final s in data.schedules)
                      SizedBox(
                        width: column,
                        child: Padding(
                          padding: const EdgeInsets.all(SbTokens.gap8),
                          child: Row(
                            children: [
                              SbAvatar(name: s.staffName),
                              const SizedBox(width: SbTokens.gap8),
                              Expanded(
                                child: Text(
                                  s.staffName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: context.text.titleMedium,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
                Expanded(
                  child: NotificationListener<OverscrollNotification>(
                    onNotification: (n) => _scrollPage(context, n),
                    child: SingleChildScrollView(
                      // Clamping reports the drag past either end, which the page then takes.
                      physics: const ClampingScrollPhysics(),
                      padding: const EdgeInsets.symmetric(vertical: SbTokens.gap8),
                      child: SizedBox(
                        height: height,
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            for (var h = hours.start; h < hours.end; h++)
                              Positioned(
                                top: (h * 60 - top) * _perMinute,
                                left: 0,
                                right: 0,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Divider(height: SbTokens.strokeHairline),
                                    Text(minuteText(h * 60), style: context.text.bodySmall),
                                  ],
                                ),
                              ),
                            for (var i = 0; i < data.schedules.length; i++)
                              Positioned(
                                key: ValueKey('column-${data.schedules[i].staffId}'),
                                left: SbTokens.calendarGutter + i * column,
                                width: column,
                                top: 0,
                                bottom: 0,
                                child: _Column(
                                  staffName: data.schedules[i].staffName,
                                  day: data.schedules[i].dayOn(date),
                                  top: top,
                                  bottom: hours.end * 60,
                                  width: column,
                                ),
                              ),
                            if (now != null && now >= top && now <= hours.end * 60)
                              Positioned(
                                key: const ValueKey('now-line'),
                                top: (now - top) * _perMinute,
                                left: SbTokens.calendarGutter,
                                right: 0,
                                child: const IgnorePointer(
                                  child: ColoredBox(
                                    color: SbColors.amber,
                                    child: SizedBox(height: SbTokens.strokeThin),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _Column extends StatelessWidget {
  const _Column({
    required this.staffName,
    required this.day,
    required this.top,
    required this.bottom,
    required this.width,
  });
  final String staffName;
  final CalendarDay? day;
  final int top;
  final int bottom;
  final double width;

  Widget _shade(BuildContext context, int from, int to, [String? label]) => Positioned(
    top: (from - top) * _perMinute,
    height: math.max(0, to - from) * _perMinute,
    left: SbTokens.strokeHairline,
    right: SbTokens.strokeHairline,
    child: ColoredBox(
      color: SbColors.soft,
      child: label == null
          ? null
          : Padding(
              padding: const EdgeInsets.all(SbTokens.gap4),
              child: Text(label, style: context.text.bodySmall),
            ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final d = day;
    if (d == null) return const SizedBox.shrink();
    final hours = d.workingHours;
    final lanes = layoutLanes(d.bookings.where(isShown).toList(), minMinutes: _minCardMinutes);
    return Stack(
      children: [
        if (d.isOff)
          _shade(
            context,
            top,
            bottom,
            d.timeOffReason == null ? l10n.calNotWorking : l10n.calOffReason(d.timeOffReason!),
          )
        else ...[
          if (hours != null) ...[_shade(context, top, hours.startMinute), _shade(context, hours.endMinute, bottom)],
          for (final b in d.breaks) _shade(context, b.startMinute, b.endMinute, l10n.calBreak),
        ],
        // Bookings are drawn over time off too: a clash must stay visible.
        for (final slot in lanes)
          Positioned(
            top: (slot.booking.startMinute - top) * _perMinute,
            height: math.max(SbTokens.minTouch, slot.booking.durationMinutes * _perMinute),
            left: slot.lane * width / slot.lanes + SbTokens.strokeThin,
            width: width / slot.lanes - 2 * SbTokens.strokeThin,
            child: CalendarTile(booking: slot.booking, staffName: staffName, compact: true),
          ),
      ],
    );
  }
}
