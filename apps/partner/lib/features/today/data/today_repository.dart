import 'package:dio/dio.dart';
import 'package:sb_api/sb_api.dart';

import 'models/today_models.dart';

/// `GET /v1/partner/today`. `X-Salon-Id` is added by the Dio interceptor, never here.
class TodayRepository {
  TodayRepository({required this.dio});
  final Dio dio;

  /// [date] and [staffId] are optional on the API. Pass [staffId] only for a Me / specialist view.
  Future<PartnerToday> fetch({DateTime? date, String? staffId}) => wrapApiCall(() async {
    final res = await dio.get<Map<String, dynamic>>(
      '/v1/partner/today',
      queryParameters: {'date': ?(date == null ? null : _ymd(date)), 'staff_id': ?staffId},
    );
    return PartnerToday.fromJson(res.data!);
  });

  static String _ymd(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}
