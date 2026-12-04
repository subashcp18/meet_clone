import 'package:freezed_annotation/freezed_annotation.dart';

import '../../../../core/utils/date_time_utils.dart';

part 'chat_message.freezed.dart';
part 'chat_message.g.dart';

enum ChatDeliveryStatus { sending, sent, failed }

@freezed
abstract class ChatMessage with _$ChatMessage {
  const ChatMessage._();

  const factory ChatMessage({
    required String id,
    required String meetingId,
    required String userId,
    required String body,
    @LocalDateTimeConverter() required DateTime createdAt,
    @Default('') String senderName,
    @Default(false) bool isSelf,
    @Default(ChatDeliveryStatus.sent) ChatDeliveryStatus deliveryStatus,
  }) = _ChatMessage;

  factory ChatMessage.fromJson(Map<String, dynamic> json) =>
      _$ChatMessageFromJson(json);

  String get displaySender =>
      senderName.isNotEmpty ? senderName : 'Participant';
}
