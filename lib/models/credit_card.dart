import 'package:cloud_firestore/cloud_firestore.dart';

class CardSubscription {
  const CardSubscription({
    required this.name,
    required this.amountCents,
    this.billingDay = 1,
  });

  final String name;
  final int amountCents;

  /// Day of month (1..31) when the subscription is charged.
  final int billingDay;

  Map<String, dynamic> toMap() => <String, dynamic>{
        'name': name,
        'amountCents': amountCents,
        'billingDay': billingDay,
      };

  factory CardSubscription.fromMap(Map<String, dynamic> map) {
    return CardSubscription(
      name: map['name'] as String? ?? '',
      amountCents: (map['amountCents'] as num?)?.toInt() ?? 0,
      billingDay: (map['billingDay'] as num?)?.toInt() ?? 1,
    );
  }
}

class CardPurchase {
  const CardPurchase({
    required this.name,
    required this.totalAmountCents,
    this.installments = 1,
    this.currentInstallment = 1,
    this.purchaseDay = 1,
  });

  final String name;
  final int totalAmountCents;

  /// 1 = à vista (inteira); 2..48 = parcelada.
  final int installments;
  final int currentInstallment;
  final int purchaseDay;

  bool get isInstallment => installments > 1;

  int get monthlyAmountCents =>
      installments <= 1 ? totalAmountCents : (totalAmountCents / installments).round();

  Map<String, dynamic> toMap() => <String, dynamic>{
        'name': name,
        'totalAmountCents': totalAmountCents,
        'installments': installments,
        'currentInstallment': currentInstallment,
        'purchaseDay': purchaseDay,
      };

  factory CardPurchase.fromMap(Map<String, dynamic> map) {
    final inst = (map['installments'] as num?)?.toInt() ?? 1;
    return CardPurchase(
      name: map['name'] as String? ?? '',
      totalAmountCents: (map['totalAmountCents'] as num?)?.toInt() ?? 0,
      installments: inst < 1 ? 1 : inst,
      currentInstallment: (map['currentInstallment'] as num?)?.toInt() ?? 1,
      purchaseDay: (map['purchaseDay'] as num?)?.toInt() ?? 1,
    );
  }
}

class CreditCard {
  const CreditCard({
    required this.id,
    required this.name,
    this.last4 = '',
    this.expiry = '',
    this.limitCents = 0,
    this.closingDay = 3,
    this.dueDay = 10,
    this.currentInvoiceCents = 0,
    this.subscriptions = const <CardSubscription>[],
    this.purchases = const <CardPurchase>[],
    this.assigneeUid = '',
    this.paidMonths = const <String>[],
    this.createdBy = '',
  });

  final String id;
  final String name;
  final String last4;
  final String expiry;
  final int limitCents;
  final int closingDay;
  final int dueDay;
  final int currentInvoiceCents;
  final List<CardSubscription> subscriptions;
  final List<CardPurchase> purchases;
  final String assigneeUid;
  final List<String> paidMonths;
  final String createdBy;

  bool get isShared => assigneeUid.isEmpty;
  String get linkedBoxId => 'card_$id';

  /// True when today is past [closingDay] in the current month, meaning
  /// charges with day > [closingDay] belong to the next month's invoice.
  bool isClosedForDay(int todayDay) => closingDay > 0 && todayDay > closingDay;

  /// True when a charge on [chargeDay] happens AFTER [closingDay],
  /// meaning it falls on the NEXT month's invoice instead of the current one.
  bool landsInNextInvoice(int chargeDay) =>
      closingDay > 0 && chargeDay > closingDay;

  int get subscriptionsTotalCents =>
      subscriptions.fold<int>(0, (total, s) => total + s.amountCents);

  int get purchasesMonthlyTotalCents =>
      purchases.fold<int>(0, (total, p) => total + p.monthlyAmountCents);

  /// Amount expected to recur on the NEXT month's invoice:
  /// ONLY recurring subscriptions + installments that still have at least
  /// one more installment after the current month.
  /// Excludes [currentInvoiceCents] and one-time credit purchases.
  int get recurringNextMonthCents {
    final recurringPurchases = purchases
        .where((p) => p.isInstallment && p.currentInstallment < p.installments)
        .fold<int>(0, (total, p) => total + p.monthlyAmountCents);
    return subscriptionsTotalCents + recurringPurchases;
  }

  /// Projects this card one month ahead.
  ///
  /// When [cycleAlreadyClosed] is true (e.g. today > [closingDay] while
  /// moving from the current month to the next invoice), purchases made AFTER
  /// [closingDay] carry INTO that next invoice (keeping their current
  /// installment number) instead of being dropped. When [currentMonthPaid] is
  /// also true, [currentInvoiceCents] carries into that next invoice too.
  ///
  /// For all subsequent months ([cycleAlreadyClosed] = false), one-time
  /// purchases and [currentInvoiceCents] are ALWAYS cleared — only recurring
  /// subscriptions and active installments carry forward.
  CreditCard advanceOneMonth({
    bool cycleAlreadyClosed = false,
    bool currentMonthPaid = false,
  }) {
    final nextPurchases = <CardPurchase>[];
    for (final p in purchases) {
      if (cycleAlreadyClosed && landsInNextInvoice(p.purchaseDay)) {
        nextPurchases.add(p);
        continue;
      }
      if (p.isInstallment && p.currentInstallment < p.installments) {
        nextPurchases.add(
          CardPurchase(
            name: p.name,
            totalAmountCents: p.totalAmountCents,
            installments: p.installments,
            currentInstallment: p.currentInstallment + 1,
            purchaseDay: p.purchaseDay,
          ),
        );
      }
    }
    return CreditCard(
      id: id,
      name: name,
      last4: last4,
      expiry: expiry,
      limitCents: limitCents,
      closingDay: closingDay,
      dueDay: dueDay,
      currentInvoiceCents:
          (cycleAlreadyClosed && currentMonthPaid) ? currentInvoiceCents : 0,
      subscriptions: subscriptions,
      purchases: nextPurchases,
      assigneeUid: assigneeUid,
      paidMonths: paidMonths,
      createdBy: createdBy,
    );
  }

  /// Projects this card [monthOffset] months ahead from the current month.
  /// Returns `this` when [monthOffset] <= 0.
  CreditCard projectForMonthOffset(
    int monthOffset, {
    int? todayDay,
    bool currentMonthPaid = false,
  }) {
    if (monthOffset <= 0) {
      return this;
    }
    final day = todayDay ?? DateTime.now().day;
    var projected = advanceOneMonth(
      cycleAlreadyClosed: isClosedForDay(day),
      currentMonthPaid: currentMonthPaid,
    );
    for (var i = 1; i < monthOffset; i++) {
      projected = projected.advanceOneMonth();
    }
    return projected;
  }

  /// Amount due for the invoice of [year]/[month], respecting [closingDay].
  /// When [isCurrentMonth] is true and today is already past [closingDay],
  /// charges after [closingDay] belong to next month's invoice.
  int dueCentsForMonth({
    required bool isCurrentMonth,
    required int todayDay,
  }) {
    final closedAlready = isCurrentMonth && closingDay > 0 && todayDay > closingDay;
    final subs = subscriptions
        .where((s) => !closedAlready || !landsInNextInvoice(s.billingDay))
        .fold<int>(0, (total, s) => total + s.amountCents);
    final purch = purchases
        .where((p) => !closedAlready || !landsInNextInvoice(p.purchaseDay))
        .fold<int>(0, (total, p) => total + p.monthlyAmountCents);
    return currentInvoiceCents + subs + purch;
  }

  /// Total amount to separate this month for the card (manual invoice + subscriptions + purchases).
  int get totalMonthlyDueCents =>
      currentInvoiceCents + subscriptionsTotalCents + purchasesMonthlyTotalCents;

  /// Remaining available limit after accounting for [totalMonthlyDueCents].
  int get availableLimitCents {
    if (limitCents <= 0) return 0;
    final remaining = limitCents - totalMonthlyDueCents;
    return remaining > 0 ? remaining : 0;
  }

  /// Ratio of [limitCents] currently consumed (0.0 when no limit is set).
  double get limitUtilization {
    if (limitCents <= 0) return 0.0;
    return totalMonthlyDueCents / limitCents;
  }

  bool get isOverLimit => limitCents > 0 && totalMonthlyDueCents > limitCents;

  static String monthKey(int year, int month) =>
      '$year-${month.toString().padLeft(2, '0')}';

  bool isPaidFor(int year, int month) =>
      paidMonths.contains(monthKey(year, month));

  CreditCard copyWith({
    String? name,
    String? last4,
    String? expiry,
    int? limitCents,
    int? closingDay,
    int? dueDay,
    int? currentInvoiceCents,
    List<CardSubscription>? subscriptions,
    List<CardPurchase>? purchases,
    String? assigneeUid,
    List<String>? paidMonths,
  }) {
    return CreditCard(
      id: id,
      name: name ?? this.name,
      last4: last4 ?? this.last4,
      expiry: expiry ?? this.expiry,
      limitCents: limitCents ?? this.limitCents,
      closingDay: closingDay ?? this.closingDay,
      dueDay: dueDay ?? this.dueDay,
      currentInvoiceCents: currentInvoiceCents ?? this.currentInvoiceCents,
      subscriptions: subscriptions ?? this.subscriptions,
      purchases: purchases ?? this.purchases,
      assigneeUid: assigneeUid ?? this.assigneeUid,
      paidMonths: paidMonths ?? this.paidMonths,
      createdBy: createdBy,
    );
  }

  Map<String, dynamic> toWriteMap() => <String, dynamic>{
        'name': name,
        'last4': last4,
        'expiry': expiry,
        'limitCents': limitCents,
        'closingDay': closingDay,
        'dueDay': dueDay,
        'currentInvoiceCents': currentInvoiceCents,
        'subscriptions': subscriptions.map((s) => s.toMap()).toList(),
        'purchases': purchases.map((p) => p.toMap()).toList(),
        'assigneeUid': assigneeUid,
        'paidMonths': paidMonths,
      };

  factory CreditCard.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final data = doc.data() ?? <String, dynamic>{};
    final rawSubs = data['subscriptions'];
    final subs = rawSubs is Iterable
        ? rawSubs
            .whereType<Map>()
            .map((m) => CardSubscription.fromMap(Map<String, dynamic>.from(m)))
            .toList(growable: false)
        : const <CardSubscription>[];
    final rawPurchases = data['purchases'];
    final purchases = rawPurchases is Iterable
        ? rawPurchases
            .whereType<Map>()
            .map((m) => CardPurchase.fromMap(Map<String, dynamic>.from(m)))
            .toList(growable: false)
        : const <CardPurchase>[];
    final rawPaid = data['paidMonths'];
    final paid = rawPaid is Iterable
        ? rawPaid.whereType<String>().toList(growable: false)
        : const <String>[];

    return CreditCard(
      id: doc.id,
      name: data['name'] as String? ?? '',
      last4: data['last4'] as String? ?? '',
      expiry: data['expiry'] as String? ?? '',
      limitCents: (data['limitCents'] as num?)?.toInt() ?? 0,
      closingDay: (data['closingDay'] as num?)?.toInt() ?? 3,
      dueDay: (data['dueDay'] as num?)?.toInt() ?? 10,
      currentInvoiceCents: (data['currentInvoiceCents'] as num?)?.toInt() ?? 0,
      subscriptions: subs,
      purchases: purchases,
      assigneeUid: data['assigneeUid'] as String? ?? '',
      paidMonths: paid,
      createdBy: data['createdBy'] as String? ?? '',
    );
  }
}
