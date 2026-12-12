import 'dart:async';
import 'dart:math' as math;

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

/// Shortest pause after a 429, whatever the API says: "retry after 0" must not become a loop.
const _minRetryWait = Duration(seconds: 5);

/// Who is booked when. Phone: day strip, staff chips and agenda. >= 900 px: staff columns, week
/// grid or table. A specialist only ever sees their own bookings.
class CalendarScreen extends ConsumerStatefulWidget {
  const CalendarScreen({super.key});

  @override
  ConsumerState<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends ConsumerState<CalendarScreen> {
  Timer? _poll;

  /// Runs while the API asked us to wait (429).
  Timer? _cooldown;
  StreamSubscription<void>? _events;
  AppLifecycleListener? _lifecycle;

  /// False while another tab is open.
  bool? _visible;

  /// What the screen last asked for; polls and Retry reload it.
  CalendarQuery? _query;

  /// The unfiltered request for the chip names, while they are still missing.
  CalendarQuery? _rosterQuery;

  /// The last answer shown, kept while another date loads.
  CalendarResult? _lastGood;

  /// Chip names, from the last unfiltered answer.
  String? _rosterOwner;
  List<_Staff> _roster = const [];

  /// The one automatic reload after a 429 has been used; a good answer gives it back.
  bool _autoRetried = false;

  /// Answers whose wait has been started, so a rebuild does not start it again.
  final _held = Expando<bool>();

  /// Set when a 403 made us drop the staff filter.
  bool _filterReset = false;

  @override
  void initState() {
    super.initState();
    _startPolling();
    _events = ref.read(todayEventSourceProvider).events.listen((_) => _reloadIfVisible());
    _lifecycle = AppLifecycleListener(
      onStateChange: (state) {
        if (state == AppLifecycleState.resumed) {
          _startPolling();
          _returned();
        } else if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
          _poll?.cancel();
        } else if (state == AppLifecycleState.inactive && !(_poll?.isActive ?? false)) {
          // Back on screen without focus, e.g. a restored window: it must not stay stale.
          _startPolling();
        }
      },
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final visible = TickerMode.valuesOf(context).enabled;
    // Providers cannot change while building.
    if (visible && _visible == false) WidgetsBinding.instance.addPostFrameCallback((_) => _returned());
    _visible = visible;
  }

  @override
  void dispose() {
    _poll?.cancel();
    _cooldown?.cancel();
    _events?.cancel();
    _lifecycle?.dispose();
    super.dispose();
  }

  void _startPolling() {
    _poll?.cancel();
    _poll = Timer.periodic(kTodayPollInterval, (_) => _reloadIfVisible());
  }

  /// Back on the tab or in the app: move on to a new today, and reload.
  void _returned() {
    if (!mounted || _visible == false) return;
    final before = ref.read(calendarSelectionProvider);
    ref.read(calendarSelectionProvider.notifier).syncToday();
    final after = ref.read(calendarSelectionProvider);
    // A new range is fetched by the rebuild.
    if (rangeFor(before.view, before.date) == rangeFor(after.view, after.date)) _reload();
  }

  void _reloadIfVisible() {
    if (_visible != false) _reload();
  }

  void _reload() => unawaited(_refresh());

  /// Completes when the reload has finished; a failure is shown by the banner.
  Future<void> _refresh() async {
    if (!mounted || _cooldown != null) return;
    final roster = _rosterQuery;
    if (roster != null && _roster.isEmpty) ref.invalidate(calendarProvider(roster));
    final query = _query;
    if (query == null) return;
    ref.invalidate(calendarProvider(query));
    try {
      await ref.read(calendarProvider(query).future);
    } catch (_) {}
  }

  /// A 429 stops polls, Retry and refresh until the time the API asked for. Only the first of a run
  /// of them reloads by itself; after that the poll and Retry do.
  void _holdIfRateLimited(AsyncValue<CalendarResult> answer) {
    final error = answer.error;
    if (answer.isLoading || error is! ApiError || error.status != 429 || _held[answer] == true) return;
    final wait = error.retryAfter;
    if (wait == null) return;
    _held[answer] = true;
    _cooldown?.cancel();
    final pause = Duration(seconds: wait);
    _cooldown = Timer(pause < _minRetryWait ? _minRetryWait : pause, () {
      setState(() => _cooldown = null);
      if (_autoRetried) return;
      _autoRetried = true;
      final app = WidgetsBinding.instance.lifecycleState;
      if (app != AppLifecycleState.paused && app != AppLifecycleState.hidden) _reloadIfVisible();
    });
  }

  /// A refused filter goes back to the own column (Everyone without one). Already there: nothing
  /// more to try, so this cannot loop.
  void _resetIfForbidden(AsyncValue<CalendarResult> answer) {
    final error = answer.error;
    if (answer.isLoading || error is! ApiError || error.status != 403) return;
    final user = ref.read(currentUserProvider);
    if (user == null || user.role == Role.specialist) return;
    if (ref.read(calendarSelectionProvider).staffId == user.staffId) return;
    // Providers cannot change while building.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || ref.read(calendarSelectionProvider).staffId == user.staffId) return;
      setState(() => _filterReset = true);
      ref.read(calendarSelectionProvider.notifier).selectStaff(user.staffId);
    });
  }

  void _selectStaff(String? staffId) {
    setState(() => _filterReset = false);
    ref.read(calendarSelectionProvider.notifier).selectStaff(staffId);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final user = ref.watch(currentUserProvider);
    if (user == null) return const SizedBox.shrink();
    // The "filter was reset" note belongs to the date and view it happened on.
    ref.listen(calendarSelectionProvider, (before, after) {
      if (before != null && (before.date != after.date || before.view != after.view)) _filterReset = false;
    });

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
    _holdIfRateLimited(async);
    _resetIfForbidden(async);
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
      _filterReset = false;
    }
    _rosterQuery = null;
    CalendarResult? unfiltered = shown?.query.staffId == null ? shown : null;
    var rosterAnswered = true;
    if (!specialist && query.staffId != null && _roster.isEmpty) {
      final today = salonToday(ref.read(clockProvider)(), user.timeZone);
      final rosterQuery = _rosterQuery = (owner: owner, from: today, to: today, view: CalendarView.day, staffId: null);
      final roster = ref.watch(calendarProvider(rosterQuery));
      _holdIfRateLimited(roster);
      unfiltered = roster.value;
      rosterAnswered = !roster.isLoading && !roster.hasError;
    }
    if (rosterAnswered && !async.isLoading && !async.hasError) _autoRetried = false;
    if (unfiltered != null) {
      _roster = [for (final s in unfiltered.data.schedules) (id: s.staffId, name: s.staffName)];
    }

    final wide = MediaQuery.sizeOf(context).width >= SbTokens.wideBreakpoint;
    final canBook = !specialist;
    // Booking creation is P-06; until then the button says it is not here yet.
    final failure = async.error;
    final offline = (shown?.isStale ?? false) || (failure is ApiError && failure.isOffline);
    final VoidCallback? newBooking = offline
        ? null
        : () => ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(SnackBar(content: Text(l10n.comingSoon)));

    final emptyAction = canBook
        ? SbPrimaryButton(label: l10n.newBooking, expand: false, compact: true, onPressed: newBooking)
        : null;

    final banners = <Widget>[
      if (shown?.isStale ?? false)
        SbErrorBanner(
          message: l10n.offlineLastUpdated(SbFormat.time(shown!.fetchedAt.toUtc(), timeZone: user.timeZone)),
        ),
      if (_filterReset) SbErrorBanner(message: l10n.calFilterReset),
      if (error != null) ...[
        SbErrorBanner(
          message: errorText(l10n, error),
          retryLabel: l10n.retry,
          onRetry: _cooldown == null ? _reload : null,
        ),
        if (shown != null && shown.query.from != query.from)
          Text(l10n.calShowing(dayText(shown.query.from)), style: context.text.bodySmall),
      ],
      if (shown != null && current == null && error == null) const LinearProgressIndicator(),
      // The phone list says this itself; the grids need it said above them.
      if (wide && shown != null && !hasBookings(shown.data, shown.query.from, shown.query.to))
        SbEmptyState(
          title: shown.query.view == CalendarView.day
              ? l10n.calEmptyDay(dayText(shown.query.from))
              : l10n.calEmptyRange(dayText(shown.query.from), dayText(shown.query.to)),
          action: emptyAction,
        ),
    ];

    final chips = specialist
        ? null
        : SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: SbTokens.screenPadding),
            child: Row(
              children: [
                for (final s in <({String? id, String name})>[(id: null, name: l10n.calEveryone), ..._roster]) ...[
                  SbChoiceChip(label: s.name, selected: selection.staffId == s.id, onTap: () => _selectStaff(s.id)),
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
      content = error != null ? const SliverToBoxAdapter() : const SliverToBoxAdapter(child: _Skeleton());
    } else {
      final q = shown.query;
      final filtered = q.staffId != null;
      if (!wide) {
        content = AgendaList(
          data: shown.data,
          from: q.from,
          to: q.to,
          view: q.view,
          filtered: filtered,
          emptyAction: emptyAction,
        );
      } else {
        const sides = EdgeInsets.symmetric(horizontal: SbTokens.screenPadding);
        final now = SalonClock.toSalonTime(ref.watch(nowProvider), user.timeZone);
        content = switch (q.view) {
          // The grid scrolls its own hours, so it takes what is left of the screen, and on a short
          // one a fixed height that the page scrolls to.
          CalendarView.day => SliverLayoutBuilder(
            builder: (context, c) => SliverToBoxAdapter(
              child: SizedBox(
                height: math.max(SbTokens.calendarMinBodyHeight, c.viewportMainAxisExtent - c.precedingScrollExtent),
                child: Padding(
                  padding: sides,
                  child: DayGrid(
                    key: const ValueKey('day-grid'),
                    data: shown.data,
                    date: q.from,
                    nowMinute: q.from == DateTime(now.year, now.month, now.day) ? now.hour * 60 + now.minute : null,
                  ),
                ),
              ),
            ),
          ),
          CalendarView.week => SliverPadding(
            padding: sides,
            sliver: SliverToBoxAdapter(
              child: WeekGrid(data: shown.data, from: q.from, filtered: filtered),
            ),
          ),
          CalendarView.list => SliverPadding(
            padding: sides,
            sliver: SliverToBoxAdapter(
              child: BookingTable(data: shown.data, from: q.from, to: q.to, filtered: filtered),
            ),
          ),
        };
      }
    }

    final header = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(SbTokens.screenPadding, SbTokens.gap16, SbTokens.screenPadding, 0),
          child: wide
              ? _Toolbar(date: selection.date, viewSwitch: viewSwitch, canBook: canBook, onNewBooking: newBooking)
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // The date drops under the title when large text leaves no room beside it.
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(l10n.navCalendar, style: context.text.headlineMedium),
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
      ],
    );

    // Header and content are one scroll view, so short screens and large text keep their room.
    final Widget page = CustomScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        SliverToBoxAdapter(child: header),
        content,
      ],
    );

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: wide
            ? page
            : Stack(
                children: [
                  Positioned.fill(
                    child: RefreshIndicator(onRefresh: _refresh, child: page),
                  ),
                  if (canBook)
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
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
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
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(SbTokens.screenPadding),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < 4; i++) ...[
          const SbSkeleton(height: SbTokens.featuredCardHeight / 5, radius: SbTokens.rCard),
          const SizedBox(height: SbTokens.gap12),
        ],
      ],
    ),
  );
}
