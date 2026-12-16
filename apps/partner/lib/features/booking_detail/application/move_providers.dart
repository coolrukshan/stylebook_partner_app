import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sb_core/sb_core.dart';

import '../../../shared/availability/availability_repository.dart';
import '../../auth/application/providers.dart';
import '../data/salon_info_repository.dart';

final availabilityRepositoryProvider = Provider<AvailabilityRepository>(
  (ref) => AvailabilityRepository(dio: ref.watch(dioProvider)),
);

final salonInfoRepositoryProvider = Provider<SalonInfoRepository>(
  (ref) => SalonInfoRepository(dio: ref.watch(dioProvider)),
);

/// What a slot list was asked for. [services] is the service ids joined by commas, so that equal
/// queries are equal.
typedef SlotQuery = ({String staffId, DateTime date, String services});

final freeSlotsProvider = FutureProvider.autoDispose.family<List<FreeSlot>, SlotQuery>((ref, query) async {
  ref.watch(sessionEpochProvider);
  final salonId = ref.watch(currentUserProvider)?.salonId;
  if (salonId == null) return const [];
  return ref
      .watch(availabilityRepositoryProvider)
      .slots(salonId: salonId, staffId: query.staffId, date: query.date, serviceIds: query.services.split(','));
}, retry: (_, _) => null);

/// Null when the settings cannot be read: the fee is then not quoted.
final noShowPercentProvider = FutureProvider.autoDispose<int?>((ref) async {
  ref.watch(sessionEpochProvider);
  try {
    return await ref.watch(salonInfoRepositoryProvider).noShowFeePercent();
  } on ApiError {
    return null;
  }
}, retry: (_, _) => null);

/// Empty when the list cannot be read: the booking's own specialist is still offered.
final moveStaffProvider = FutureProvider.autoDispose<List<StaffOption>>((ref) async {
  ref.watch(sessionEpochProvider);
  try {
    return await ref.watch(salonInfoRepositoryProvider).staff();
  } on ApiError {
    return const [];
  }
}, retry: (_, _) => null);
