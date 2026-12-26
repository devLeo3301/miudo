import 'package:cloud_firestore/cloud_firestore.dart';

enum AiTicketStatus { open, closed }

class AiTicket {
  const AiTicket({
    required this.id,
    required this.ownerUid,
    required this.title,
    required this.status,
    required this.createdAt,
    required this.updatedAt,
    this.protocol,
    this.summary,
    this.closedAt,
    this.messageCount = 0,
    this.lastMessagePreview,
  });

  final String id;
  final String ownerUid;
  final String title;
  final AiTicketStatus status;
  final DateTime createdAt;
  final DateTime updatedAt;
  final String? protocol;
  final String? summary;
  final DateTime? closedAt;
  final int messageCount;
  final String? lastMessagePreview;

  bool get isOpen => status == AiTicketStatus.open;
  bool get isClosed => status == AiTicketStatus.closed;

  static DateTime _parseDate(Object? value) {
    if (value is Timestamp) return value.toDate();
    if (value is DateTime) return value;
    if (value is String) {
      return DateTime.tryParse(value) ?? DateTime.now();
    }
    return DateTime.now();
  }

  factory AiTicket.fromMap(String id, Map<String, dynamic> map) {
    final rawStatus = map['status'] as String? ?? 'open';
    return AiTicket(
      id: id,
      ownerUid: map['ownerUid'] as String? ?? '',
      title: map['title'] as String? ?? 'Atendimento',
      status: rawStatus == 'closed'
          ? AiTicketStatus.closed
          : AiTicketStatus.open,
      createdAt: _parseDate(map['createdAt']),
      updatedAt: _parseDate(map['updatedAt']),
      protocol: map['protocol'] as String?,
      summary: map['summary'] as String?,
      closedAt: map['closedAt'] == null ? null : _parseDate(map['closedAt']),
      messageCount: (map['messageCount'] as num?)?.toInt() ?? 0,
      lastMessagePreview: map['lastMessagePreview'] as String?,
    );
  }

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'ownerUid': ownerUid,
      'title': title,
      'status': isClosed ? 'closed' : 'open',
      'protocol': protocol,
      'summary': summary,
      'createdAt': Timestamp.fromDate(createdAt),
      'updatedAt': Timestamp.fromDate(updatedAt),
      'closedAt': closedAt == null ? null : Timestamp.fromDate(closedAt!),
      'messageCount': messageCount,
      'lastMessagePreview': lastMessagePreview,
    };
  }

  AiTicket copyWith({
    String? id,
    String? ownerUid,
    String? title,
    AiTicketStatus? status,
    DateTime? createdAt,
    DateTime? updatedAt,
    String? protocol,
    String? summary,
    DateTime? closedAt,
    int? messageCount,
    String? lastMessagePreview,
  }) {
    return AiTicket(
      id: id ?? this.id,
      ownerUid: ownerUid ?? this.ownerUid,
      title: title ?? this.title,
      status: status ?? this.status,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      protocol: protocol ?? this.protocol,
      summary: summary ?? this.summary,
      closedAt: closedAt ?? this.closedAt,
      messageCount: messageCount ?? this.messageCount,
      lastMessagePreview: lastMessagePreview ?? this.lastMessagePreview,
    );
  }
}
