import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sb_core/sb_core.dart';
import 'package:sb_ui/sb_ui.dart';

import '../../../l10n/app_localizations.dart';
import '../../auth/application/providers.dart';
import '../../today/application/realtime_provider.dart';
import '../../today/application/today_controller.dart' show clockProvider, nowProvider;
import '../../today/presentation/today_labels.dart' show errorText;
import '../application/calendar_logic.dart';
import '../application/calendar_providers.dart';
import '../data/models/calendar_models.dart';
import 'calendar_labels.dart';
import 'widgets/agenda_list.dart';
import 'widgets/day_grid.dart';
import 'widgets/range_views.dart';

typedef _Staff = ({String id, String name});

/// Who is booked when. Phone: day strip, staff chips and agenda. >= 900 px: staff columns, week
/// grid or table. A specialist only ever sees their own bookings.
class CalendarScreen extends ConsumerStatefulWidget {
  const CalendarScreen({super.key});

  @override
  ConsumerState<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends ConsumerState<CalendarScreen> {
  Timer? _poll;
  StreamSubscription<void>? _events;
  AppLifecycleListener? _lifecycle;

  /// What the screen last asked for; polls and Retry reload it.
  CalendarQuery? _query;

  /// The last answer shown, kept while another date loads.
  CalendarResult? _lastGood;

  /// Chip names, from the last unfiltered answer.
  String? _rosterOwner;
  List<_Staff> _roster = const [];

  @override
  void initState() {
    super.initState();
    _poll = Timer.periodic(kTodayPollInterval, (_) {
      // Hidden tabs do not poll.
      if (TickerMode.getValuesNotifier(context).value.enabled) _reload();
    });
    _events = ref.read(todayEventSourceProvider).events.listen((_) => _reload());
    _lifecycle = AppLifecycleListener(onResume: _reload);
  }

  @override
  void dispose() {
    _poll?.cancel();
    _events?.cancel();
    _lifecycle?.dispose();
    super.dispose();
  }

  void _reload() {
    final query = _query;
    if (query != null && mounted) ref.invalidate(calendarProvider(query));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final user = ref.watch(currentUserProvider);
    if (user == null) return const SizedBox.shrink();

    final specialist = user.role == Role.specialist;
    if (specialist && user.staffId == null) {
      // Never show salon-wide data to a specialist we cannot scope (API has no staff id yet).
      _query = null;
      return Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(SbTokens.screenPadding),
            child: SbEmptyState(title: l10n.myBookingsUnavailable, message: l10n.myBookingsUnavailableHint),
          ),
        ),
      );
    }

    final selection = ref.watch(calendarSelectionProvider);
    final owner = '${user.salonId}:${user.id}';
    final range = rangeFor(selection.view, selection.date);
    final query = _query = (
      owner: owner,
      from: range.from,
      to: range.to,
      view: selection.view,
      staffId: selection.staffId,
    );
    final async = ref.watch(calendarProvider(query));
    final current = async.value;
    if (current != null) _lastGood = current;
    final last = _lastGood;
    // Only another date of the same view and person may stand in for what is loading.
    final shown =
        current ??
        (last != null &&
                last.query.owner == owner &&
                last.query.view == query.view &&
                last.query.staffId == query.staffId
            ? last
            : null);
    final error = async.hasError && !async.isLoading ? async.error : null;

    if (_rosterOwner != owner) {
      _rosterOwner = owner;
      _roster = const [];
    }
    CalendarResult? unfiltered = shown?.query.staffId == null ? shown : null;
    if (!specialist && query.staffId != null && _roster.isEmpty) {
      final today = salonToday(ref.read(clockProvider)(), user.timeZone);
      unfiltered = ref
          .watch(calendarProvider((owner: owner, from: today, to: today, view: CalendarView.day, staffId: null)))
          .value;
    }
    if (unfiltered != null) {
      _roster = [for (final s in unfiltered.data.schedules) (id: s.staffId, name: s.staffName)];
    }

    final wide = MediaQuery.sizeOf(context).width >= SbTokens.wideBreakpoint;
    final canBook = !specialist;
    // Booking creation is P-06; until then the button says it is not here yet.
    final VoidCallback? newBooking = shown?.isStale ?? false
        ? null
        : () => ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(SnackBar(content: Text(l10n.comingSoon)));

    final banners = <Widget>[
      if (shown?.isStale ?? false)
        SbErrorBanner(
          message: l10n.offlineLastUpdated(SbFormat.time(shown!.fetchedAt.toUtc(), timeZone: user.timeZone)),
        ),
      if (error != null) ...[
        SbErrorBanner(message: errorText(l10n, error), retryLabel: l10n.retry, onRetry: _reload),
        if (shown != null && shown.query.from != query.from)
          Text(l10n.calShowing(dayText(shown.query.from)), style: context.text.bodySmall),
      ],
      if (shown != null && current == null && error == null) const LinearProgressIndicator(),
    ];

    final chips = specialist
        ? null
        : SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: SbTokens.screenPadding),
            child: Row(
              children: [
                for (final s in <({String? id, String name})>[(id: null, name: l10n.calEveryone), ..._roster]) ...[
                  SbChoiceChip(
                    label: s.name,
                    selected: selection.staffId == s.id,
                    onTap: () => ref.read(calendarSelectionProvider.notifier).selectStaff(s.id),
                  ),
                  const SizedBox(width: SbTokens.gap8),
                ],
              ],
            ),
          );

    final viewSwitch = SbSegmentedControl(
      shrinkWrap: true,
      labels: [l10n.calViewDay, l10n.calViewWeek, l10n.calViewList],
      semanticLabel: l10n.calViewSemantics,
      index: selection.view.index,
      onChanged: (i) => ref.read(calendarSelectionProvider.notifier).selectView(CalendarView.values[i]),
    );

    final Widget content;
    if (shown == null) {
      content = error != null ? const SizedBox.shrink() : const _Skeleton();
    } else {
      final q = shown.query;
      final emptyAction = canBook
          ? SbPrimaryButton(label: l10n.newBooking, expand: false, compact: true, onPressed: newBooking)
          : null;
      if (!wide) {
        content = RefreshIndicator(
          onRefresh: () async => _reload(),
          child: AgendaList(
            data: shown.data,
            from: q.from,
            to: q.to,
            view: q.view,
            filtered: q.staffId != null,
            emptyAction: emptyAction,
          ),
        );
      } else {
        final now = SalonClock.toSalonTime(ref.watch(nowProvider), user.timeZone);
        content = Padding(
          padding: const EdgeInsets.symmetric(horizontal: SbTokens.screenPadding),
          child: switch (q.view) {
            CalendarView.day => DayGrid(
              data: shown.data,
              date: q.from,
              nowMinute: q.from == DateTime(now.year, now.month, now.day) ? now.hour * 60 + now.minute : null,
            ),
            CalendarView.week => WeekGrid(data: shown.data, from: q.from),
            CalendarView.list => BookingTable(data: shown.data, from: q.from, to: q.to, emptyAction: emptyAction),
          },
        );
      }
    }

    final column = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(SbTokens.screenPadding, SbTokens.gap16, SbTokens.screenPadding, 0),
          child: wide
              ? _Toolbar(date: selection.date, viewSwitch: viewSwitch, canBook: canBook, onNewBooking: newBooking)
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(child: Text(l10n.navCalendar, style: context.text.headlineMedium)),
                        _DateCaption(date: selection.date),
                      ],
                    ),
                    const SizedBox(height: SbTokens.gap8),
                    Align(alignment: Alignment.centerLeft, child: viewSwitch),
                    const SizedBox(height: SbTokens.gap8),
                    _Strip(date: selection.date),
                  ],
                ),
        ),
        const SizedBox(height: SbTokens.gap8),
        ?chips,
        for (final b in banners)
          Padding(
            padding: const EdgeInsets.fromLTRB(SbTokens.screenPadding, SbTokens.gap8, SbTokens.screenPadding, 0),
            child: b,
          ),
        Expanded(child: content),
      ],
    );

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: wide || !canBook
            ? column
            : Stack(
                children: [
                  Positioned.fill(child: column),
                  Positioned(
                    right: SbTokens.screenPadding,
                    bottom: SbTokens.gap16,
                    child: SbFab(icon: Icons.add, label: l10n.newBooking, onPressed: newBooking),
                  ),
                ],
              ),
      ),
    );
  }
}

/// The selected date; tapping it opens a date picker.
class _DateCaption extends ConsumerWidget {
  const _DateCaption({required this.date});
  final DateTime date;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Tooltip(
    message: AppLocalizations.of(context).calPickDate,
    child: InkWell(
      borderRadius: BorderRadius.circular(SbTokens.rPill),
      onTap: () async {
        final picked = await showDatePicker(
          context: context,
          initialDate: date,
          firstDate: DateTime(date.year - 2),
          lastDate: DateTime(date.year + 2),
        );
        if (picked != null && context.mounted) {
          ref.read(calendarSelectionProvider.notifier).selectDate(picked);
        }
      },
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: SbTokens.minTouch, minWidth: SbTokens.minTouch),
        child: Center(
          widthFactor: 1,
          heightFactor: 1,
          child: Text(dayText(date), style: context.text.bodyMedium!.copyWith(color: SbColors.muted)),
        ),
      ),
    ),
  );
}

/// The week of the selected date, Monday first. Swipe to move a week.
class _Strip extends ConsumerWidget {
  const _Strip({required this.date});
  final DateTime date;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selection = ref.read(calendarSelectionProvider.notifier);
    final monday = mondayOf(date);
    return GestureDetector(
      onHorizontalDragEnd: (d) {
        final velocity = d.primaryVelocity ?? 0;
        if (velocity != 0) selection.selectDate(addDays(date, velocity < 0 ? 7 : -7));
      },
      child: SbWeekStrip(
        days: [
          for (var i = 0; i < 7; i++)
            (
              weekday: weekdayText(addDays(monday, i)),
              day: '${addDays(monday, i).day}',
              semanticLabel: dayText(addDays(monday, i)),
            ),
        ],
        selected: date.weekday - DateTime.monday,
        onSelected: (i) => selection.selectDate(addDays(monday, i)),
      ),
    );
  }
}

/// Web/tablet header: date navigation, view switch and New booking.
class _Toolbar extends ConsumerWidget {
  const _Toolbar({required this.date, required this.viewSwitch, required this.canBook, required this.onNewBooking});
  final DateTime date;
  final Widget viewSwitch;
  final bool canBook;

  /// Null while offline.
  final VoidCallback? onNewBooking;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final selection = ref.read(calendarSelectionProvider.notifier);
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: SbTokens.gap16,
      runSpacing: SbTokens.gap8,
      children: [
        Text(l10n.navCalendar, style: context.text.headlineMedium),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              onPressed: () => selection.step(-1),
              tooltip: l10n.calPrevious,
              icon: const Icon(Icons.chevron_left),
            ),
            SbSecondaryButton(label: l10n.todayTitle, expand: false, onPressed: selection.goToToday),
            IconButton(
              onPressed: () => selection.step(1),
              tooltip: l10n.calNext,
              icon: const Icon(Icons.chevron_right),
            ),
            _DateCaption(date: date),
          ],
        ),
        viewSwitch,
        if (canBook) SbPrimaryButton(label: l10n.newBooking, expand: false, compact: true, onPressed: onNewBooking),
      ],
    );
  }
}

class _Skeleton extends StatelessWidget {
  const _Skeleton();

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(SbTokens.screenPadding),
    children: [
      for (var i = 0; i < 4; i++) ...[
        const SbSkeleton(height: SbTokens.featuredCardHeight / 5, radius: SbTokens.rCard),
        const SizedBox(height: SbTokens.gap12),
      ],
    ],
  );
}
