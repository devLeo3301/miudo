import 'package:cloud_firestore/cloud_firestore.dart';

/// A single expected or confirmed payment for a user with variable income
/// (e.g. freelance service of R$ 5.000 expected on 2026-12-20).
class IncomeEntry {
  const IncomeEntry({
    required this.id,
    required this.uid,
    required this.title,
    required this.amountCents,
    required this.expectedDate,
    this.received = false,
    this.createdBy = '',
  });

  final String id;
  final String uid;
  final String title;
  final int amountCents;

  /// ISO date string `YYYY-MM-DD`.
  final String expectedDate;
  final bool received;
  final String createdBy;

  DateTime? get parsedDate => DateTime.tryParse(expectedDate);

  String get shortDateLabel {
    final d = parsedDate;
    if (d == null) return expectedDate;
    return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}';
  }

  Map<String, dynamic> toWriteMap() => <String, dynamic>{
        'uid': uid,
        'title': title,
        'amountCents': amountCents,
        'expectedDate': expectedDate,
        'received': received,
      };

  factory IncomeEntry.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final data = doc.data() ?? <String, dynamic>{};
    return IncomeEntry(
      id: doc.id,
      uid: data['uid'] as String? ?? '',
      title: data['title'] as String? ?? '',
      amountCents: (data['amountCents'] as num?)?.toInt() ?? 0,
      expectedDate: data['expectedDate'] as String? ?? '',
      received: data['received'] as bool? ?? false,
      createdBy: data['createdBy'] as String? ?? '',
    );
  }
}
