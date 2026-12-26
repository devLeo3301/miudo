import 'package:cloud_firestore/cloud_firestore.dart';

class PlanDeposit {
  const PlanDeposit({
    required this.uid,
    required this.weekKey,
    required this.itemKey,
    required this.label,
    required this.amountCents,
  });

  final String uid;
  final String weekKey;
  final String itemKey;
  final String label;
  final int amountCents;

  factory PlanDeposit.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final data = doc.data()!;
    return PlanDeposit(
      uid: data['uid'] as String,
      weekKey: data['weekKey'] as String,
      itemKey: data['itemKey'] as String,
      label: data['label'] as String,
      amountCents: (data['amountCents'] as num).toInt(),
    );
  }
}
