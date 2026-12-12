import '../data/models/today_models.dart';

/// Last good response per scope, for the offline banner. In memory for now; the interface is
/// what a drift-backed store would implement.
abstract class TodayCache {
  CachedToday? read(String key);
  void write(String key, PartnerToday data, DateTime fetchedAt);

  /// Applies a change made on this device to every cached scope.
  void updateAll(PartnerToday Function(PartnerToday data) change);
  void clear();
}

class CachedToday {
  const CachedToday(this.data, this.fetchedAt);
  final PartnerToday data;
  final DateTime fetchedAt;
}

class InMemoryTodayCache implements TodayCache {
  final _store = <String, CachedToday>{};

  @override
  CachedToday? read(String key) => _store[key];

  @override
  void write(String key, PartnerToday data, DateTime fetchedAt) => _store[key] = CachedToday(data, fetchedAt);

  @override
  void updateAll(PartnerToday Function(PartnerToday data) change) =>
      _store.updateAll((_, c) => CachedToday(change(c.data), c.fetchedAt));

  @override
  void clear() => _store.clear();
}
