import 'package:dio/dio.dart';
import 'package:sb_api/sb_api.dart';

import 'models/calendar_models.dart';

/// `GET /v1/partner/calendar`. `X-Salon-Id` is added by the Dio interceptor, never here.
class CalendarRepository {
  CalendarRepository({required this.dio});
  final Dio dio;

  Future<PartnerCalendar> fetch({
    required DateTime from,
    required DateTime to,
    required CalendarView view,
    String? staffId,
    required String timeZone,
  }) => wrapApiCall(() async {
    final res = await dio.get<Map<String, dynamic>>(
      '/v1/partner/calendar',
      queryParameters: {
        'from': _ymd(from),
        'to': _ymd(to),
        'view': view.name,
        'staff': ?(staffId == null ? null : [staffId]),
      },
    );
    return PartnerCalendar.fromJson(res.data!, timeZone: timeZone);
  });

  static String _ymd(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}
