import 'package:dio/dio.dart';
import 'package:sb_api/sb_api.dart';

class StaffOption {
  const StaffOption({required this.id, required this.name});
  final String id;
  final String name;
}

/// The bits of the salon the booking panels read.
class SalonInfoRepository {
  SalonInfoRepository({required this.dio});
  final Dio dio;

  Future<int> noShowFeePercent() => wrapApiCall(() async {
    final res = await dio.get<Map<String, dynamic>>('/v1/partner/settings');
    return (res.data!['booking_rules'] as Map<String, dynamic>)['no_show_fee_percent'] as int;
  });

  /// Active staff; the first page (50) is enough for one salon.
  Future<List<StaffOption>> staff() => wrapApiCall(() async {
    final res = await dio.get<Map<String, dynamic>>('/v1/partner/staff', queryParameters: {'limit': 50});
    return [
      for (final s in res.data!['items'] as List<dynamic>)
        StaffOption(id: (s as Map<String, dynamic>)['id'] as String, name: s['full_name'] as String),
    ];
  });
}
