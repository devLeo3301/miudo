import 'package:cloud_firestore/cloud_firestore.dart';

class UserDevice {
  const UserDevice({
    required this.deviceId,
    required this.uid,
    required this.familyId,
    required this.deviceName,
    required this.platform,
    required this.fcmToken,
    required this.notificationsEnabled,
    required this.createdAt,
    required this.updatedAt,
  });

  final String deviceId;
  final String uid;
  final String familyId;
  final String deviceName;
  final String platform;
  final String fcmToken;
  final bool notificationsEnabled;
  final DateTime createdAt;
  final DateTime updatedAt;

  factory UserDevice.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final data = doc.data() ?? <String, dynamic>{};
    return UserDevice(
      deviceId: data['deviceId'] as String? ?? doc.id,
      uid: data['uid'] as String? ?? '',
      familyId: data['familyId'] as String? ?? '',
      deviceName: data['deviceName'] as String? ?? '',
      platform: data['platform'] as String? ?? 'web',
      fcmToken: data['fcmToken'] as String? ?? '',
      notificationsEnabled: data['notificationsEnabled'] as bool? ?? true,
      createdAt: _parseTimestamp(data['createdAt']),
      updatedAt: _parseTimestamp(data['updatedAt']),
    );
  }

  static DateTime _parseTimestamp(Object? value) {
    if (value is Timestamp) {
      return value.toDate();
    }
    return DateTime.now();
  }
}
