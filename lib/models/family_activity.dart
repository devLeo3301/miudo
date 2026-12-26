import 'package:cloud_firestore/cloud_firestore.dart';

/// A lightweight activity feed item stored at
/// `/families/{familyId}/activities/{activityId}` so everyone in the family
/// can see recent deposits, bill payments, and income confirmations on Home.
class FamilyActivity {
  const FamilyActivity({
    required this.id,
    required this.uid,
    required this.userName,
    required this.type,
    required this.title,
    required this.subtitle,
    required this.amountCents,
    required this.createdAt,
  });

  final String id;
  final String uid;
  final String userName;
  final String type;
  final String title;
  final String subtitle;
  final int amountCents;
  final DateTime createdAt;

  String get firstName {
    final clean = userName.trim();
    if (clean.isEmpty) return 'Alguém';
    return clean.split(RegExp(r'\s+')).first;
  }

  factory FamilyActivity.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final data = doc.data() ?? <String, dynamic>{};
    final createdRaw = data['createdAt'];
    return FamilyActivity(
      id: doc.id,
      uid: data['uid'] as String? ?? '',
      userName: data['userName'] as String? ?? '',
      type: data['type'] as String? ?? 'general',
      title: data['title'] as String? ?? '',
      subtitle: data['subtitle'] as String? ?? '',
      amountCents: (data['amountCents'] as num?)?.toInt() ?? 0,
      createdAt:
          createdRaw is Timestamp ? createdRaw.toDate() : DateTime.now(),
    );
  }
}
