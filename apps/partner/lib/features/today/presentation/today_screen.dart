import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:sb_core/sb_core.dart';
import 'package:sb_ui/sb_ui.dart';

import '../../../l10n/app_localizations.dart';
import '../../../shell/routes.dart';
import '../../auth/application/providers.dart';
import '../application/next_booking.dart';
import '../application/realtime_provider.dart';
import '../application/request_card_controller.dart';
import '../application/today_controller.dart';
import '../application/today_scope_provider.dart';
import '../data/models/today_models.dart';
import 'today_labels.dart';
import 'widgets/in_chair_section.dart';
import 'widgets/needs_ok_section.dart';
import 'widgets/scope_switch.dart';
import 'widgets/stat_row.dart';
import 'widgets/tablet_right_column.dart';
import 'widgets/today_header.dart';
import 'widgets/today_skeleton.dart';
import 'widgets/up_next_section.dart';

/// Home for every role. Specialists land on "My bookings"; owner / manager see the salon with an
/// All staff / Me switch. Phone follows the design PNG; >= 900 px adds the five-stat row and a
/// right column.
class TodayScreen extends ConsumerWidget {
  const TodayScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final user = ref.watch(currentUserProvider);
    if (user == null) return const SizedBox.shrink();

    if (myBookingsUnavailable(user)) {
      // Never show salon-wide data to a specialist we cannot scope (plan Gap A).
      return Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(SbTokens.screenPadding),
            child: SbEmptyState(title: l10n.myBookingsUnavailable, message: l10n.myBookingsUnavailableHint),
          ),
        ),
      );
    }

    ref.watch(todayAutoRefreshProvider);
    ref.listen(todayNoticeProvider, (_, n) {
      if (n == null) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(noticeText(l10n, n))));
    });

    final async = ref.watch(todayControllerProvider);
    final wide = MediaQuery.sizeOf(context).width >= SbTokens.wideBreakpoint;

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: switch (async) {
          AsyncData(:final value) => _Loaded(state: value, user: user, wide: wide),
          // Even when Riverpod still holds an older value: it may be the other scope's data.
          AsyncError(:final error) => _Failed(error: error, user: user),
          _ => const SingleChildScrollView(child: TodaySkeleton()),
        },
      ),
    );
  }
}

bool _hasScopeSwitch(SessionUser user) => user.role != Role.specialist && user.staffId != null;

/// Load failure: nothing to show, so Retry plus the scope switch to get back to a working view.
class _Failed extends ConsumerWidget {
  const _Failed({required this.error, required this.user});
  final Object error;
  final SessionUser user;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return ListView(
      padding: const EdgeInsets.all(SbTokens.screenPadding),
      children: [
        if (_hasScopeSwitch(user)) ...[
          const Align(alignment: Alignment.centerLeft, child: ScopeSwitch()),
          const SizedBox(height: SbTokens.gap12),
        ],
        SbErrorBanner(
          message: errorText(l10n, error),
          retryLabel: l10n.retry,
          onRetry: () => ref.read(todayControllerProvider.notifier).refresh(userRetry: true),
        ),
      ],
    );
  }
}

/// Own-bookings views list by start time (AC 7a).
List<T> _byStart<T extends TodayBooking>(List<T> items) =>
    [...items]..sort((a, b) => a.startTimeUtc.compareTo(b.startTimeUtc));

/// Content width (window minus sidebar) from which the earnings column is shown.
const _rightColumnMinContent = 800.0;

class _Loaded extends ConsumerWidget {
  const _Loaded({required this.state, required this.user, required this.wide});
  final TodayState state;
  final SessionUser user;
  final bool wide;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final data = state.data;
    final now = ref.watch(nowProvider);
    final scope = ref.watch(todayScopeProvider);
    final needs = ref.watch(visibleNeedsActionProvider);
    final tz = todayTimeZone(data, user);
    final isSpecialist = user.role == Role.specialist;
    final canManage = !isSpecialist; // owner / manager
    final hasScopeSwitch = _hasScopeSwitch(user);
    final ownList = isSpecialist || scope == TodayScope.me;
    final requests = ownList ? _byStart(needs) : needs;
    final inChair = ownList ? _byStart(data.inChair) : data.inChair;
    final upNext = ownList ? _byStart(data.upNext) : data.upNext;
    final nextId = ownList ? nextBookingId([...requests, ...inChair, ...upNext], now) : null;
    final actionsEnabled = !state.isStale;
    final title = isSpecialist ? l10n.myBookingsTitle : todayDateTitle(data.date);

    final banners = <Widget>[
      if (state.isStale)
        SbErrorBanner(message: l10n.offlineLastUpdated(SbFormat.time(state.fetchedAt.toUtc(), timeZone: tz)))
      else if (state.refreshError != null)
        SbErrorBanner(
          message: errorText(l10n, state.refreshError!),
          retryLabel: l10n.retry,
          onRetry: () => ref.read(todayControllerProvider.notifier).refresh(),
        ),
    ];

    final newBooking = canManage
        ? SbPrimaryButton(
            label: l10n.newBooking,
            expand: false,
            compact: true,
            // Booking creation is P-06; until then the pill tells the user it is not here yet.
            onPressed: () => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(l10n.comingSoon))),
          )
        : null;

    final isEmpty = data.isEmpty && needs.isEmpty;
    final emptyState = SbEmptyState(title: l10n.emptyToday, action: wide ? null : newBooking);

    Widget body;
    if (wide) {
      // The right column only fits when the content area (window minus sidebar) is wide enough.
      final showRight = canManage && MediaQuery.sizeOf(context).width - SbSidebar.width >= _rightColumnMinContent;
      final left = <Widget>[
        SbTabs(labels: [l10n.tabBookingRequests], index: 0, onChanged: (_) {}),
        NeedsOkSection(
          items: requests,
          timeZone: tz,
          now: now,
          nextId: nextId,
          highlightToday: !ownList,
          actionsEnabled: actionsEnabled,
          title: l10n.needsActionTitle,
          showCaption: false,
        ),
        InChairSection(items: inChair, timeZone: tz, nextId: nextId, actionsEnabled: actionsEnabled),
        UpNextSection(items: upNext, timeZone: tz, nextId: nextId, onCalendar: () => context.go(kCalendarPath)),
      ];
      body = Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: left),
          ),
          if (showRight) ...[const SizedBox(width: SbTokens.gap24), TabletRightColumn(stats: data.stats)],
        ],
      );
    } else {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          NeedsOkSection(
            items: requests,
            timeZone: tz,
            now: now,
            nextId: nextId,
            highlightToday: !ownList,
            actionsEnabled: actionsEnabled,
          ),
          InChairSection(items: inChair, timeZone: tz, nextId: nextId, actionsEnabled: actionsEnabled),
          UpNextSection(items: upNext, timeZone: tz, nextId: nextId, onCalendar: () => context.go(kCalendarPath)),
        ],
      );
    }

    return RefreshIndicator(
      onRefresh: () => ref.read(todayControllerProvider.notifier).refresh(),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(
          SbTokens.screenPadding,
          SbTokens.gap16,
          SbTokens.screenPadding,
          SbTokens.navHeight + SbTokens.gap32 + SbTokens.gap16,
        ),
        children: [
          TodayHeader(user: user, title: title, trailing: wide ? newBooking : null),
          if (hasScopeSwitch) ...[
            const SizedBox(height: SbTokens.gap12),
            const Align(alignment: Alignment.centerLeft, child: ScopeSwitch()),
          ],
          // Always one child: adding a banner must not shift the list and reset an open form.
          Column(
            children: [
              for (final b in banners) ...[const SizedBox(height: SbTokens.gap12), b],
            ],
          ),
          const SizedBox(height: SbTokens.gap16),
          StatRow(data: data, needsCount: needs.length, wide: wide),
          // Phone sections bring their own top spacing; the wide columns need it here.
          if (wide || isEmpty) const SizedBox(height: SbTokens.gap16),
          isEmpty ? emptyState : body,
        ],
      ),
    );
  }
}
