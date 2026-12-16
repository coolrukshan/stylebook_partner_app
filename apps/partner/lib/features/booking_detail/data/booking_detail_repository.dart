import 'package:dio/dio.dart';
import 'package:sb_api/sb_api.dart';
import 'package:sb_core/sb_core.dart';

import 'models/booking_detail.dart';

class BookingDetailRepository {
  BookingDetailRepository({required this.dio});
  final Dio dio;

  Future<BookingDetail> fetch(String bookingId) => wrapApiCall(() async {
    final res = await dio.get<Map<String, dynamic>>('/v1/partner/bookings/$bookingId');
    return BookingDetail.fromJson(res.data!);
  });

  /// Null for a client without a completed visit at this salon (404).
  Future<ClientSummary?> fetchClient(String userId) async {
    try {
      return await wrapApiCall(() async {
        final res = await dio.get<Map<String, dynamic>>('/v1/partner/clients/$userId');
        return ClientSummary.fromJson(res.data!);
      });
    } on ApiError catch (e) {
      if (e.status == 404) return null;
      rethrow;
    }
  }
}
