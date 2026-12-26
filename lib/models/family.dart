import 'package:cloud_firestore/cloud_firestore.dart';

import '../utils/currency_utils.dart';

class Family {
  const Family({
    required this.id,
    required this.name,
    required this.ownerId,
    required this.inviteCode,
    required this.memberIds,
    required this.createdAt,
    required this.updatedAt,
    this.setupCompleted = false,
    this.emergencyReserveMonthlyCents = 0,
    this.groceryBudgetMonthlyCents = 0,
    this.minWeeklyFreeCents = 0,
    this.splitMode = 'proportional',
    this.memberSplitPercents = const <String, int>{},
    this.nextMonthReservePercent = 0,
  });

  final String id;
  final String name;
  final String ownerId;
  final String inviteCode;
  final List<String> memberIds;
  final DateTime createdAt;
  final DateTime updatedAt;

  final bool setupCompleted;
  final int emergencyReserveMonthlyCents;
  final int groceryBudgetMonthlyCents;
  final int minWeeklyFreeCents;
  final String splitMode;
  final Map<String, int> memberSplitPercents;

  /// Percentage (0..100) of a bill/installment to pre-save for next month
  /// after it is paid in the current month (0 = do not pre-save).
  final int nextMonthReservePercent;

  bool get isCustomSplit =>
      splitMode == 'custom' &&
      memberSplitPercents.values.fold<int>(0, (s, v) => s + v) > 0;

  /// Monthly equivalent of the weekly minimum free balance (52 weeks / 12 months).
  int get minMonthlyFreeEquivalentCents =>
      CurrencyUtils.toMonthlyCents(minWeeklyFreeCents, IncomeFrequency.weekly);

  Family copyWith({
    String? id,
    String? name,
    String? ownerId,
    String? inviteCode,
    List<String>? memberIds,
    DateTime? createdAt,
    DateTime? updatedAt,
    bool? setupCompleted,
    int? emergencyReserveMonthlyCents,
    int? groceryBudgetMonthlyCents,
    int? minWeeklyFreeCents,
    String? splitMode,
    Map<String, int>? memberSplitPercents,
    int? nextMonthReservePercent,
  }) {
    return Family(
      id: id ?? this.id,
      name: name ?? this.name,
      ownerId: ownerId ?? this.ownerId,
      inviteCode: inviteCode ?? this.inviteCode,
      memberIds: memberIds ?? this.memberIds,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      setupCompleted: setupCompleted ?? this.setupCompleted,
      emergencyReserveMonthlyCents:
          emergencyReserveMonthlyCents ?? this.emergencyReserveMonthlyCents,
      groceryBudgetMonthlyCents:
          groceryBudgetMonthlyCents ?? this.groceryBudgetMonthlyCents,
      minWeeklyFreeCents: minWeeklyFreeCents ?? this.minWeeklyFreeCents,
      splitMode: splitMode ?? this.splitMode,
      memberSplitPercents: memberSplitPercents ?? this.memberSplitPercents,
      nextMonthReservePercent:
          nextMonthReservePercent ?? this.nextMonthReservePercent,
    );
  }

  factory Family.fromFirestore(DocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data() ?? <String, dynamic>{};
    final rawMembers = data['memberIds'];
    final members = rawMembers is Iterable
        ? rawMembers.whereType<String>().toList(growable: false)
        : const <String>[];

    final rawPercents = data['memberSplitPercents'];
    final splitPercents = <String, int>{};
    if (rawPercents is Map) {
      for (final entry in rawPercents.entries) {
        final key = entry.key;
        final val = entry.value;
        if (key is String && val is num && val >= 0) {
          splitPercents[key] = val.toInt();
        }
      }
    }

    return Family(
      id: doc.id,
      name: data['name'] as String? ?? 'Minha Família',
      ownerId: data['ownerId'] as String? ?? '',
      inviteCode: data['inviteCode'] as String? ?? '',
      memberIds: members,
      createdAt: _parseTimestamp(data['createdAt']),
      updatedAt: _parseTimestamp(data['updatedAt']),
      setupCompleted: data['setupCompleted'] as bool? ?? false,
      emergencyReserveMonthlyCents:
          (data['emergencyReserveMonthlyCents'] as num?)?.toInt() ?? 0,
      groceryBudgetMonthlyCents:
          (data['groceryBudgetMonthlyCents'] as num?)?.toInt() ?? 0,
      minWeeklyFreeCents: (data['minWeeklyFreeCents'] as num?)?.toInt() ?? 0,
      splitMode: data['splitMode'] as String? ?? 'proportional',
      memberSplitPercents: splitPercents,
      nextMonthReservePercent:
          (data['nextMonthReservePercent'] as num?)?.toInt() ?? 0,
    );
  }

  static DateTime _parseTimestamp(Object? value) {
    if (value is Timestamp) {
      return value.toDate();
    }
    return DateTime.now();
  }
}

class FamilyMember {
  const FamilyMember({
    required this.uid,
    required this.name,
    required this.email,
    required this.role,
    required this.joinedAt,
    this.photoBase64 = '',
    this.deviceName = '',
    this.incomeFrequency = IncomeFrequency.monthly,
    this.incomeCents = 0,
    this.paydayOfWeek = 0,
    this.paydayOfMonth = 0,
    this.workDaysPerPeriod = 0,
    this.missedWorkDates = const <String>[],
  });

  final String uid;
  final String name;
  final String email;
  final String role;
  final DateTime joinedAt;

  final String photoBase64;
  final String deviceName;
  final IncomeFrequency incomeFrequency;
  final int incomeCents;
  final int paydayOfWeek;
  final int paydayOfMonth;
  final int workDaysPerPeriod;
  final List<String> missedWorkDates;

  bool get isOwner => role == 'owner';

  int get monthlyIncomeCents =>
      CurrencyUtils.toMonthlyCents(incomeCents, incomeFrequency);

  int get weeklyIncomeCents =>
      CurrencyUtils.toWeeklyCents(incomeCents, incomeFrequency);

  String get initials => initialsOfName(name);

  static String initialsOfName(String rawName) {
    final parts = rawName
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) {
      return '?';
    }
    if (parts.length == 1) {
      return parts.first.substring(0, 1).toUpperCase();
    }
    return '${parts.first.substring(0, 1)}${parts.last.substring(0, 1)}'
        .toUpperCase();
  }

  factory FamilyMember.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final data = doc.data() ?? <String, dynamic>{};
    final joinedRaw = data['joinedAt'];
    return FamilyMember(
      uid: data['uid'] as String? ?? doc.id,
      name: data['name'] as String? ?? '',
      email: data['email'] as String? ?? '',
      role: data['role'] as String? ?? 'member',
      joinedAt: joinedRaw is Timestamp ? joinedRaw.toDate() : DateTime.now(),
      photoBase64: data['photoBase64'] as String? ?? '',
      deviceName: data['deviceName'] as String? ?? '',
      incomeFrequency: IncomeFrequency.fromKey(
        data['incomeFrequency'] as String?,
      ),
      incomeCents: (data['incomeCents'] as num?)?.toInt() ?? 0,
      paydayOfWeek: (data['paydayOfWeek'] as num?)?.toInt() ?? 0,
      paydayOfMonth: (data['paydayOfMonth'] as num?)?.toInt() ?? 0,
      workDaysPerPeriod: (data['workDaysPerPeriod'] as num?)?.toInt() ?? 0,
      missedWorkDates:
          (data['missedWorkDates'] as Iterable?)
              ?.whereType<String>()
              .toList() ??
          const <String>[],
    );
  }
}
