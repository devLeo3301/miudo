import 'package:cloud_firestore/cloud_firestore.dart';

enum AiMessageRole { user, assistant, system }

enum AiMessageStatus { sent, error }

class AiMessage {
  const AiMessage({
    required this.id,
    required this.role,
    required this.content,
    required this.createdAt,
    this.status = AiMessageStatus.sent,
  });

  final String id;
  final AiMessageRole role;
  final String content;
  final DateTime createdAt;
  final AiMessageStatus status;

  bool get isUser => role == AiMessageRole.user;
  bool get isAssistant => role == AiMessageRole.assistant;
  bool get hasError => status == AiMessageStatus.error;

  static DateTime _parseDate(Object? value) {
    if (value is Timestamp) return value.toDate();
    if (value is DateTime) return value;
    if (value is String) {
      return DateTime.tryParse(value) ?? DateTime.now();
    }
    return DateTime.now();
  }

  factory AiMessage.fromMap(String id, Map<String, dynamic> map) {
    final rawRole = map['role'] as String? ?? 'user';
    final rawStatus = map['status'] as String? ?? 'sent';
    return AiMessage(
      id: id,
      role: switch (rawRole) {
        'assistant' => AiMessageRole.assistant,
        'system' => AiMessageRole.system,
        _ => AiMessageRole.user,
      },
      content: map['content'] as String? ?? '',
      createdAt: _parseDate(map['createdAt']),
      status: rawStatus == 'error'
          ? AiMessageStatus.error
          : AiMessageStatus.sent,
    );
  }

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'role': switch (role) {
        AiMessageRole.assistant => 'assistant',
        AiMessageRole.system => 'system',
        AiMessageRole.user => 'user',
      },
      'content': content,
      'createdAt': Timestamp.fromDate(createdAt),
      'status': hasError ? 'error' : 'sent',
    };
  }

  AiMessage copyWith({
    String? id,
    AiMessageRole? role,
    String? content,
    DateTime? createdAt,
    AiMessageStatus? status,
  }) {
    return AiMessage(
      id: id ?? this.id,
      role: role ?? this.role,
      content: content ?? this.content,
      createdAt: createdAt ?? this.createdAt,
      status: status ?? this.status,
    );
  }
}
