import 'package:dio/dio.dart';
import 'package:sb_api/sb_api.dart';

/// `yyyy-MM-dd`, for a plain date.
String apiDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// A time the API says is free. [startMinute] is on the salon's clock.
class FreeSlot {
  const FreeSlot({required this.startMinute, required this.durationMinutes});

  final int startMinute;

  /// How long the API assumed the visit takes.
  final int durationMinutes;

  factory FreeSlot.fromJson(Map<String, dynamic> j) {
    final parts = (j['start_time'] as String).split(':');
    return FreeSlot(
      startMinute: int.parse(parts[0]) * 60 + int.parse(parts[1]),
      durationMinutes: j['duration_minutes'] as int,
    );
  }
}

/// `POST /v1/availability/slots`. The app never works out free times itself.
class AvailabilityRepository {
  AvailabilityRepository({required this.dio});
  final Dio dio;

  Future<List<FreeSlot>> slots({
    required String salonId,
    required String staffId,
    required DateTime date,
    required List<String> serviceIds,
  }) => wrapApiCall(() async {
    final res = await dio.post<Map<String, dynamic>>(
      '/v1/availability/slots',
      data: {
        'salon_id': salonId,
        'staff_id': staffId,
        'date': apiDate(date),
        'mode': 'single',
        'services': [
          for (final id in serviceIds) {'service_id': id},
        ],
      },
    );
    return [for (final s in res.data!['slots'] as List<dynamic>) FreeSlot.fromJson(s as Map<String, dynamic>)];
  });
}
