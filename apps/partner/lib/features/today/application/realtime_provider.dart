import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'today_controller.dart';

/// Push channel for new bookings. No WebSocket contract exists yet (plan Gap 6), so the
/// default does nothing and the 60 s poll covers "new request without refresh".
abstract class TodayEventSource {
  Stream<void> get events;
}

class NoopTodayEventSource implements TodayEventSource {
  @override
  Stream<void> get events => const Stream.empty();
}

final todayEventSourceProvider = Provider<TodayEventSource>((ref) => NoopTodayEventSource());

const kTodayPollInterval = Duration(seconds: 60);

/// Refetches every 60 s while the app is in the foreground, and on every push event.
/// Watch it from the Today screen so it only runs while Today is visible.
final todayAutoRefreshProvider = Provider<void>((ref) {
  Timer? timer;
  void start() {
    timer?.cancel();
    timer = Timer.periodic(kTodayPollInterval, (_) => ref.read(todayControllerProvider.notifier).refresh());
  }

  final observer = _Lifecycle(
    onResume: () {
      start();
      ref.read(todayControllerProvider.notifier).refresh();
    },
    onPause: () => timer?.cancel(),
  );
  WidgetsBinding.instance.addObserver(observer);
  start();
  final sub = ref
      .read(todayEventSourceProvider)
      .events
      .listen((_) => ref.read(todayControllerProvider.notifier).refresh());
  ref.onDispose(() {
    timer?.cancel();
    sub.cancel();
    WidgetsBinding.instance.removeObserver(observer);
  });
});

class _Lifecycle with WidgetsBindingObserver {
  _Lifecycle({required this.onResume, required this.onPause});
  final VoidCallback onResume;
  final VoidCallback onPause;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      onResume();
    } else if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
      onPause();
    }
  }
}
