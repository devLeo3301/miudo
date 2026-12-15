import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../utils/currency_utils.dart';

enum BoxIconKind {
  shield('shield', 'Imprevistos', Icons.health_and_safety_rounded),
  cart('cart', 'Mercado', Icons.shopping_cart_rounded),
  savings('savings', 'Poupança', Icons.savings_rounded),
  beach('beach', 'Lazer', Icons.beach_access_rounded),
  car('car', 'Carro', Icons.directions_car_rounded),
  school('school', 'Estudos', Icons.school_rounded),
  health('health', 'Saúde', Icons.favorite_rounded),
  star('star', 'Outros', Icons.star_rounded);

  const BoxIconKind(this.key, this.label, this.icon);

  final String key;
  final String label;
  final IconData icon;

  static BoxIconKind fromKey(String? raw) {
    for (final k in BoxIconKind.values) {
      if (k.key == raw) {
        return k;
      }
    }
    return BoxIconKind.star;
  }
}

class SavingBox {
  const SavingBox({
    required this.id,
    required this.name,
    required this.icon,
    required this.allocationCents,
    required this.period,
    this.balanceCents = 0,
    this.goalCents = 0,
    this.assigneeUid = '',
    this.billId = '',
    this.isReplacement = false,
    this.intervalCount = 1,
    this.createdBy = '',
  });

  final String id;
  final String name;
  final BoxIconKind icon;

  /// Amount separated per [period] (monthly or weekly).
  final int allocationCents;
  final IncomeFrequency period;
  final int balanceCents;
  final int goalCents;

  /// Empty = shared by the family (split proportionally to income).
  final String assigneeUid;

  /// Non-empty when this caixinha is automatically linked to a [Bill].
  final String billId;

  /// True for recurring replacement boxes (e.g. gas every 3 months, pet food every 2 weeks).
  final bool isReplacement;

  /// Number of [period] units between replacements (e.g. 3 months, 2 weeks).
  final int intervalCount;
  final String createdBy;

  bool get isBillBox => billId.isNotEmpty;

  String get replacementCycleLabel {
    final n = intervalCount <= 1 ? 1 : intervalCount;
    if (period == IncomeFrequency.weekly) {
      return n == 1 ? 'Toda semana' : 'A cada $n semanas';
    }
    return n == 1 ? 'Todo mês' : 'A cada $n meses';
  }

  double? get progress {
    if (goalCents <= 0) {
      return null;
    }
    return (balanceCents / goalCents).clamp(0.0, 1.0).toDouble();
  }

  Map<String, dynamic> toWriteMap() => <String, dynamic>{
        'name': name,
        'iconKey': icon.key,
        'allocationCents': allocationCents,
        'period': period.key,
        'balanceCents': balanceCents,
        'goalCents': goalCents,
        'assigneeUid': assigneeUid,
        'billId': billId,
        'isReplacement': isReplacement,
        'intervalCount': isReplacement ? (intervalCount < 1 ? 1 : intervalCount) : 1,
      };

  factory SavingBox.fromFirestore(DocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data() ?? <String, dynamic>{};
    return SavingBox(
      id: doc.id,
      name: data['name'] as String? ?? '',
      icon: BoxIconKind.fromKey(data['iconKey'] as String?),
      allocationCents: (data['allocationCents'] as num?)?.toInt() ?? 0,
      period: IncomeFrequency.fromKey(data['period'] as String?),
      balanceCents: (data['balanceCents'] as num?)?.toInt() ?? 0,
      goalCents: (data['goalCents'] as num?)?.toInt() ?? 0,
      assigneeUid: data['assigneeUid'] as String? ?? '',
      billId: data['billId'] as String? ?? '',
      isReplacement: data['isReplacement'] as bool? ?? false,
      intervalCount: (data['intervalCount'] as num?)?.toInt() ?? 1,
      createdBy: data['createdBy'] as String? ?? '',
    );
  }
}
