import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sb_core/sb_core.dart';

import '../../auth/application/providers.dart';

enum TodayScope { allStaff, me }

/// Owner / manager pick All staff or Me. A specialist is always Me and has no switch.
/// Session-local: rebuilt (back to the default) on sign-out or a new user.
class TodayScopeNotifier extends Notifier<TodayScope> {
  @override
  TodayScope build() {
    ref.watch(sessionEpochProvider);
    final user = ref.watch(currentUserProvider);
    return user?.role == Role.specialist ? TodayScope.me : TodayScope.allStaff;
  }

  void select(TodayScope scope) {
    if (ref.read(currentUserProvider)?.role == Role.specialist) return;
    state = scope;
  }
}

final todayScopeProvider = NotifierProvider<TodayScopeNotifier, TodayScope>(TodayScopeNotifier.new);

/// The `staff_id` query value: own id for a specialist (always) or Me; null for All staff.
/// Also null while the account has no staff id yet (plan Gap A): the param is never guessed.
String? todayStaffIdFor(SessionUser? user, TodayScope scope) {
  if (user == null || user.staffId == null) return null;
  if (user.role == Role.specialist || scope == TodayScope.me) return user.staffId;
  return null;
}

/// True when a specialist cannot be scoped to their own bookings (no staff id from the API yet).
/// The screen then shows a blocking state instead of salon-wide data.
bool myBookingsUnavailable(SessionUser? user) => user != null && user.role == Role.specialist && user.staffId == null;
