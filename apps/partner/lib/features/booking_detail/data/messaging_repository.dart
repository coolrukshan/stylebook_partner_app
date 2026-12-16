import 'package:dio/dio.dart';
import 'package:sb_api/sb_api.dart';

class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.content,
    required this.senderRole,
    required this.createdAt,
    this.senderId,
    this.senderName,
    this.isImage = false,
  });

  final String id;
  final String content;

  /// `client`, `salon` or `system`.
  final String senderRole;
  final String? senderId;
  final String? senderName;
  final DateTime createdAt;
  final bool isImage;

  factory ChatMessage.fromJson(Map<String, dynamic> j) => ChatMessage(
    id: j['id'] as String,
    content: j['content'] as String? ?? '',
    senderRole: j['sender_role'] as String,
    senderId: j['sender_id'] as String?,
    senderName: j['sender_name'] as String?,
    createdAt: DateTime.parse(j['created_at'] as String),
    isImage: j['msg_type'] == 'image',
  );
}

class MessagePage {
  const MessagePage(this.items, this.nextCursor);

  /// Newest first.
  final List<ChatMessage> items;
  final String? nextCursor;
}

/// The `/v1/threads` routes: one thread per salon and client.
class MessagingRepository {
  MessagingRepository({required this.dio});
  final Dio dio;

  Future<String> openThread({required String salonId, required String userId}) => wrapApiCall(() async {
    final res = await dio.post<Map<String, dynamic>>('/v1/threads', data: {'salon_id': salonId, 'user_id': userId});
    return res.data!['id'] as String;
  });

  Future<MessagePage> messages(String threadId, {String? cursor}) => wrapApiCall(() async {
    final res = await dio.get<Map<String, dynamic>>(
      '/v1/threads/$threadId/messages',
      queryParameters: {'cursor': ?cursor},
    );
    final json = res.data!;
    return MessagePage([
      for (final m in json['items'] as List<dynamic>) ChatMessage.fromJson(m as Map<String, dynamic>),
    ], json['next_cursor'] as String?);
  });

  Future<ChatMessage> send(String threadId, {required String content, required String idempotencyKey}) =>
      wrapApiCall(() async {
        final res = await dio.post<Map<String, dynamic>>(
          '/v1/threads/$threadId/messages',
          data: {'content': content, 'msg_type': 'text', 'idempotency_key': idempotencyKey},
        );
        return ChatMessage.fromJson(res.data!);
      });
}
