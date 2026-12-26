import 'package:cloud_firestore/cloud_firestore.dart';

import '../utils/currency_utils.dart';
import 'family.dart';

class UserProfile {
  const UserProfile({
    required this.uid,
    required this.name,
    required this.email,
    required this.familyId,
    required this.role,
    required this.inviteCodeUsed,
    required this.createdAt,
    required this.updatedAt,
    this.profileCompleted = false,
    this.tutorialCompleted = false,
    this.photoBase64 = '',
    this.deviceId = '',
    this.deviceName = '',
    this.whatsappPhone = '',
    this.incomeFrequency = IncomeFrequency.monthly,
    this.incomeCents = 0,
    this.workDaysPerPeriod = 0,
    this.missedWorkDates = const <String>[],
    this.paydayOfWeek = 0,
    this.paydayOfMonth = 0,
  });

  final String uid;
  final String name;
  final String email;
  final String familyId;
  final String role;
  final String inviteCodeUsed;
  final DateTime createdAt;
  final DateTime updatedAt;

  final bool profileCompleted;
  final bool tutorialCompleted;
  final String photoBase64;
  final String deviceId;
  final String deviceName;
  final String whatsappPhone;
  final IncomeFrequency incomeFrequency;
  final int incomeCents;

  /// Number of work days per [incomeFrequency] (e.g. 5 or 6/week, 22/month).
  /// 0 = not configured.
  final int workDaysPerPeriod;

  /// ISO dates (`YYYY-MM-DD`) when the user did not work.
  final List<String> missedWorkDates;

  /// Day of week the user receives salary (1=Mon .. 7=Sun; 0=unset).
  final int paydayOfWeek;

  /// Day of month the user receives salary (1..31; 0=unset).
  final int paydayOfMonth;

  bool get isOwner => role == 'owner';

  /// Daily rate in cents based on [incomeCents] / [workDaysPerPeriod].
  int get dailyIncomeCents =>
      (workDaysPerPeriod > 0 && incomeCents > 0)
          ? (incomeCents / workDaysPerPeriod).round()
          : 0;

  static String dateKey(DateTime date) =>
      '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

  bool isMissedWorkDate(DateTime date) =>
      missedWorkDates.contains(dateKey(date));

  int missedDaysInRange(DateTime start, DateTime end) {
    if (missedWorkDates.isEmpty) return 0;
    final startDay = DateTime(start.year, start.month, start.day);
    final endDay = DateTime(end.year, end.month, end.day);
    var count = 0;
    for (final raw in missedWorkDates) {
      final parsed = DateTime.tryParse(raw);
      if (parsed == null) continue;
      final d = DateTime(parsed.year, parsed.month, parsed.day);
      if (!d.isBefore(startDay) && !d.isAfter(endDay)) {
        count++;
      }
    }
    return count;
  }

  int missedDaysInMonth(int year, int month) {
    final prefix = '$year-${month.toString().padLeft(2, '0')}-';
    return missedWorkDates.where((d) => d.startsWith(prefix)).length;
  }

  int missedDeductionCentsForRange(DateTime start, DateTime end) =>
      missedDaysInRange(start, end) * dailyIncomeCents;

  int missedDeductionCentsForMonth(int year, int month) =>
      missedDaysInMonth(year, month) * dailyIncomeCents;

  int get monthlyIncomeCents =>
      CurrencyUtils.toMonthlyCents(incomeCents, incomeFrequency);

  int get weeklyIncomeCents =>
      CurrencyUtils.toWeeklyCents(incomeCents, incomeFrequency);

  String get initials => FamilyMember.initialsOfName(name);

  factory UserProfile.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final data = doc.data() ?? <String, dynamic>{};
    return UserProfile(
      uid: data['uid'] as String? ?? doc.id,
      name: data['name'] as String? ?? '',
      email: data['email'] as String? ?? '',
      familyId: data['familyId'] as String? ?? '',
      role: data['role'] as String? ?? 'member',
      inviteCodeUsed: data['inviteCodeUsed'] as String? ?? '',
      createdAt: _parseTimestamp(data['createdAt']),
      updatedAt: _parseTimestamp(data['updatedAt']),
      profileCompleted: data['profileCompleted'] as bool? ?? false,
      tutorialCompleted: data['tutorialCompleted'] as bool? ?? false,
      photoBase64: data['photoBase64'] as String? ?? '',
      deviceId: data['deviceId'] as String? ?? '',
      deviceName: data['deviceName'] as String? ?? '',
      whatsappPhone: data['whatsappPhone'] as String? ?? '',
      incomeFrequency:
          IncomeFrequency.fromKey(data['incomeFrequency'] as String?),
      incomeCents: (data['incomeCents'] as num?)?.toInt() ?? 0,
      workDaysPerPeriod: (data['workDaysPerPeriod'] as num?)?.toInt() ?? 0,
      missedWorkDates: (data['missedWorkDates'] is Iterable)
          ? (data['missedWorkDates'] as Iterable)
              .whereType<String>()
              .toList(growable: false)
          : const <String>[],
      paydayOfWeek: (data['paydayOfWeek'] as num?)?.toInt() ?? 0,
      paydayOfMonth: (data['paydayOfMonth'] as num?)?.toInt() ?? 0,
    );
  }

  static DateTime _parseTimestamp(Object? value) {
    if (value is Timestamp) {
      return value.toDate();
    }
    return DateTime.now();
  }
}
