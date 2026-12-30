import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models/plan_deposit.dart';
import '../models/bill.dart';
import '../models/box_expense.dart';
import '../models/credit_card.dart';
import '../models/family.dart';
import '../models/family_activity.dart';
import '../models/income_entry.dart';
import '../models/monthly_override.dart';
import '../models/saving_box.dart';
import '../utils/currency_utils.dart';
import 'auth_family_service.dart';

abstract class PlanningRepository {
  Stream<List<Bill>> watchBills(String familyId);
  Stream<List<SavingBox>> watchBoxes(String familyId);
  Stream<List<CreditCard>> watchCards(String familyId);
  Stream<List<IncomeEntry>> watchIncomes(String familyId);
  Stream<List<FamilyActivity>> watchActivities(String familyId);
  Stream<List<BoxExpense>> watchBoxExpenses(String familyId) =>
      const Stream<List<BoxExpense>>.empty();
  Stream<Map<String, MonthlyOverride>> watchMonthlyOverrides(String familyId);

  /// Saves confirmed fixed/variable bill amounts for [monthKey] (`YYYY-MM`)
  /// and records variable bill history without mutating base bill amounts.
  Future<void> confirmMonthPlan({
    required String familyId,
    required String monthKey,
    required Map<String, int> billAmountOverrides,
    required Map<String, int> variableAmounts,
    required String uid,
  }) async {}

  Future<void> saveIncome({
    required String familyId,
    required IncomeEntry entry,
    required String uid,
  });

  Future<void> setIncomeReceived({
    required String familyId,
    required String incomeId,
    required bool received,
  });

  Future<void> deleteIncome({
    required String familyId,
    required String incomeId,
  });

  Future<void> saveCard({
    required String familyId,
    required CreditCard card,
    required String uid,
  });

  Future<void> deleteCard({required String familyId, required String cardId});

  Future<void> setCardPaid({
    required String familyId,
    required CreditCard card,
    required String monthKey,
    required bool paid,
    bool deductFromBox = true,
  });

  /// Moves [amountCents] from [box.balanceCents] into [card.limitCents]
  /// (e.g. Nu Limite Garantido) without creating any expense in the planner.
  Future<void> transferBoxToCardLimit({
    required String familyId,
    required SavingBox box,
    required CreditCard card,
    required int amountCents,
  });

  /// Creates the bill (and its linked caixinha) when [Bill.id] is empty,
  /// otherwise updates both while preserving the caixinha's current balance.
  Future<void> saveBill({
    required String familyId,
    required Bill bill,
    required String uid,
  });

  Future<void> deleteBill({required String familyId, required String billId});

  /// Marks [bill] as paid or unpaid for [monthKey] (`YYYY-MM`).
  /// When marking as paid and [deductFromBox] is true, subtracts the bill
  /// amount from its linked caixinha balance (clamped to 0).
  /// When [replan] is true (e.g. paid early from the Contas tab), bumps
  /// `replanVersion` on the bill so the current and following weeks are reorganized.
  Future<void> setBillPaid({
    required String familyId,
    required Bill bill,
    required String monthKey,
    required bool paid,
    bool deductFromBox = true,
    bool replan = false,
  });

  /// Creates the box when [SavingBox.id] is empty, otherwise updates it.
  Future<void> saveBox({
    required String familyId,
    required SavingBox box,
    required String uid,
  });

  Future<void> deleteBox({required String familyId, required String boxId});

  Stream<List<PlanDeposit>> watchPlanDeposits(String familyId);

  Future<void> recordPlanDeposit({
    required String familyId,
    required String boxId,
    required String weekKey,
    required String itemKey,
    required String label,
    required int amountCents,
  });

  /// **Adicionar valor**: adds [deltaCents] to the box's current balance
  /// (used when depositing the weekly/monthly separation).
  Future<void> addToBoxBalance({
    required String familyId,
    required String boxId,
    required int deltaCents,
  });

  /// **Atualizar saldo**: replaces the box's balance with [newBalanceCents]
  /// (used to reconcile money already saved in the user's bank).
  Future<void> setBoxBalance({
    required String familyId,
    required String boxId,
    required int newBalanceCents,
  });

  /// **Informar gasto**: deducts [amountCents] from the box balance (clamped at 0)
  /// and saves the expense record under `box_expenses` for AI financial advice.
  Future<void> recordBoxExpense({
    required String familyId,
    required SavingBox box,
    required int amountCents,
    required String description,
    required String uid,
  }) async {}

  /// Creates the default boxes (Imprevistos, Mercado, Livre semanal) from the
  /// family financial setup.
  Future<void> createSuggestedBoxes({
    required Family family,
    required String uid,
  });
}

class PlanningService implements PlanningRepository {
  PlanningService({FirebaseFirestore? firestore})
    : _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> _bills(String familyId) =>
      _db.collection('families').doc(familyId).collection('bills');

  CollectionReference<Map<String, dynamic>> _boxes(String familyId) =>
      _db.collection('families').doc(familyId).collection('boxes');

  CollectionReference<Map<String, dynamic>> _cards(String familyId) =>
      _db.collection('families').doc(familyId).collection('cards');

  @override
  Stream<List<CreditCard>> watchCards(String familyId) {
    return _cards(familyId).snapshots().map((snapshot) {
      final cards = snapshot.docs.map(CreditCard.fromFirestore).toList();
      cards.sort((a, b) => a.dueDay.compareTo(b.dueDay));
      return cards;
    });
  }

  @override
  Future<void> saveCard({
    required String familyId,
    required CreditCard card,
    required String uid,
  }) async {
    final now = FieldValue.serverTimestamp();
    final target = card.totalMonthlyDueCents;
    try {
      final batch = _db.batch();
      if (card.id.isEmpty) {
        final cardRef = _cards(familyId).doc();
        final boxRef = _boxes(familyId).doc('card_${cardRef.id}');

        batch.set(cardRef, <String, dynamic>{
          ...card.toWriteMap(),
          'createdBy': uid,
          'createdAt': now,
          'updatedAt': now,
        });
        batch.set(boxRef, <String, dynamic>{
          'name': 'Cartão ${card.name}',
          'iconKey': BoxIconKind.shield.key,
          'allocationCents': target,
          'period': IncomeFrequency.monthly.key,
          'balanceCents': 0,
          'goalCents': target,
          'assigneeUid': card.assigneeUid,
          'billId': 'card_${cardRef.id}',
          'createdBy': uid,
          'createdAt': now,
          'updatedAt': now,
        });
      } else {
        final cardRef = _cards(familyId).doc(card.id);
        final boxRef = _boxes(familyId).doc('card_${card.id}');
        final existingBox = await boxRef.get();

        batch.update(cardRef, <String, dynamic>{
          ...card.toWriteMap(),
          'updatedAt': now,
        });
        if (existingBox.exists) {
          batch.update(boxRef, <String, dynamic>{
            'name': 'Cartão ${card.name}',
            'allocationCents': target,
            'goalCents': target,
            'assigneeUid': card.assigneeUid,
            'billId': 'card_${card.id}',
            'updatedAt': now,
          });
        } else {
          batch.set(boxRef, <String, dynamic>{
            'name': 'Cartão ${card.name}',
            'iconKey': BoxIconKind.shield.key,
            'allocationCents': target,
            'period': IncomeFrequency.monthly.key,
            'balanceCents': 0,
            'goalCents': target,
            'assigneeUid': card.assigneeUid,
            'billId': 'card_${card.id}',
            'createdBy': uid,
            'createdAt': now,
            'updatedAt': now,
          });
        }
      }
      await batch.commit();
    } on FirebaseException catch (e) {
      throw AuthFamilyException(_translate(e));
    }
  }

  @override
  Future<void> deleteCard({
    required String familyId,
    required String cardId,
  }) async {
    try {
      final batch = _db.batch();
      batch.delete(_cards(familyId).doc(cardId));
      final boxRef = _boxes(familyId).doc('card_$cardId');
      final boxSnap = await boxRef.get();
      if (boxSnap.exists) {
        batch.delete(boxRef);
      }
      await batch.commit();
    } on FirebaseException catch (e) {
      throw AuthFamilyException(_translate(e));
    }
  }

  @override
  Future<void> setCardPaid({
    required String familyId,
    required CreditCard card,
    required String monthKey,
    required bool paid,
    bool deductFromBox = true,
  }) async {
    try {
      final months = <String>{...card.paidMonths};
      if (paid) {
        months.add(monthKey);
      } else {
        months.remove(monthKey);
      }
      final now = FieldValue.serverTimestamp();
      final batch = _db.batch();
      batch.update(_cards(familyId).doc(card.id), <String, dynamic>{
        'paidMonths': months.toList()..sort(),
        'updatedAt': now,
      });
      if (paid && deductFromBox) {
        final boxRef = _boxes(familyId).doc(card.linkedBoxId);
        final boxSnap = await boxRef.get();
        if (boxSnap.exists) {
          final current =
              (boxSnap.data()?['balanceCents'] as num?)?.toInt() ?? 0;
          batch.update(boxRef, <String, dynamic>{
            'balanceCents': max(0, current - card.totalMonthlyDueCents),
            'updatedAt': now,
          });
        }
      }
      await batch.commit();
    } on FirebaseException catch (e) {
      throw AuthFamilyException(_translate(e));
    }
  }

  static BoxIconKind _iconForCategory(BillCategory category) {
    switch (category) {
      case BillCategory.rent:
      case BillCategory.condo:
        return BoxIconKind.shield;
      case BillCategory.electricity:
      case BillCategory.water:
      case BillCategory.internet:
      case BillCategory.gas:
      case BillCategory.phone:
      case BillCategory.other:
        return BoxIconKind.savings;
    }
  }

  @override
  Stream<List<Bill>> watchBills(String familyId) {
    return _bills(familyId).snapshots().map((snapshot) {
      final bills = snapshot.docs.map(Bill.fromFirestore).toList();
      bills.sort((a, b) {
        final byDay = a.dueDay.compareTo(b.dueDay);
        return byDay != 0 ? byDay : a.name.compareTo(b.name);
      });
      return bills;
    });
  }

  @override
  Stream<List<SavingBox>> watchBoxes(String familyId) {
    return _boxes(familyId).snapshots().map((snapshot) {
      final boxes = snapshot.docs.map(SavingBox.fromFirestore).toList();
      boxes.sort((a, b) {
        if (a.isBillBox != b.isBillBox) {
          return a.isBillBox ? 1 : -1;
        }
        return a.name.compareTo(b.name);
      });
      return boxes;
    });
  }

  @override
  Future<void> saveBill({
    required String familyId,
    required Bill bill,
    required String uid,
  }) async {
    final now = FieldValue.serverTimestamp();
    try {
      final monthlyTarget = bill.isInstallment
          ? bill.effectiveMonthlyAmountCents
          : bill.amountCents;
      final batch = _db.batch();
      if (bill.id.isEmpty) {
        final billRef = _bills(familyId).doc();
        final boxRef = _boxes(familyId).doc('bill_${billRef.id}');

        batch.set(billRef, <String, dynamic>{
          ...bill.toWriteMap(),
          'createdBy': uid,
          'createdAt': now,
          'updatedAt': now,
        });

        batch.set(boxRef, <String, dynamic>{
          'name': bill.name,
          'iconKey': _iconForCategory(bill.category).key,
          'allocationCents': monthlyTarget,
          'period': IncomeFrequency.monthly.key,
          'balanceCents': 0,
          'goalCents': monthlyTarget,
          'assigneeUid': bill.assigneeUid,
          'billId': billRef.id,
          'createdBy': uid,
          'createdAt': now,
          'updatedAt': now,
        });
      } else {
        final billRef = _bills(familyId).doc(bill.id);
        final boxRef = _boxes(familyId).doc('bill_${bill.id}');
        final existingBox = await boxRef.get();

        batch.update(billRef, <String, dynamic>{
          ...bill.toWriteMap(),
          'updatedAt': now,
        });

        if (existingBox.exists) {
          batch.update(boxRef, <String, dynamic>{
            'name': bill.name,
            'iconKey': _iconForCategory(bill.category).key,
            'allocationCents': monthlyTarget,
            'goalCents': monthlyTarget,
            'assigneeUid': bill.assigneeUid,
            'billId': bill.id,
            'updatedAt': now,
          });
        } else {
          batch.set(boxRef, <String, dynamic>{
            'name': bill.name,
            'iconKey': _iconForCategory(bill.category).key,
            'allocationCents': monthlyTarget,
            'period': IncomeFrequency.monthly.key,
            'balanceCents': 0,
            'goalCents': monthlyTarget,
            'assigneeUid': bill.assigneeUid,
            'billId': bill.id,
            'createdBy': uid,
            'createdAt': now,
            'updatedAt': now,
          });
        }
      }
      await batch.commit();
    } on FirebaseException catch (e) {
      throw AuthFamilyException(_translate(e));
    }
  }

  @override
  Future<void> deleteBill({
    required String familyId,
    required String billId,
  }) async {
    try {
      final batch = _db.batch();
      batch.delete(_bills(familyId).doc(billId));
      final boxRef = _boxes(familyId).doc('bill_$billId');
      final boxSnap = await boxRef.get();
      if (boxSnap.exists) {
        batch.delete(boxRef);
      }
      await batch.commit();
    } on FirebaseException catch (e) {
      throw AuthFamilyException(_translate(e));
    }
  }

  @override
  Future<void> setBillPaid({
    required String familyId,
    required Bill bill,
    required String monthKey,
    required bool paid,
    bool deductFromBox = true,
    bool replan = false,
  }) async {
    try {
      final changed = await _db.runTransaction<bool>((tx) async {
        final billRef = _bills(familyId).doc(bill.id);
        final snap = await tx.get(billRef);
        if (!snap.exists) return false;
        final live = Bill.fromFirestore(snap);
        final months = <String>{...live.paidMonths};
        if (months.contains(monthKey) == paid) return false;
        final boxRef = _boxes(familyId).doc(live.linkedBoxId);
        final boxSnap = paid && deductFromBox ? await tx.get(boxRef) : null;
        final amount = live.isInstallment
            ? (paid
                  ? live.effectiveMonthlyAmountCents
                  : _installmentToReverse(live))
            : live.amountCents;
        if (paid) {
          months.add(monthKey);
        } else {
          months.remove(monthKey);
        }
        tx.update(billRef, <String, dynamic>{
          'paidMonths': months.toList()..sort(),
          if (live.isInstallment)
            'paidInstallmentsCents': max(
              0,
              live.paidInstallmentsCents + (paid ? amount : -amount),
            ),
          if (replan) 'replanVersion': live.replanVersion + 1,
          'updatedAt': FieldValue.serverTimestamp(),
        });
        if (boxSnap != null && boxSnap.exists) {
          final balance =
              (boxSnap.data()?['balanceCents'] as num?)?.toInt() ?? 0;
          tx.update(boxRef, <String, dynamic>{
            'balanceCents': max(0, balance - amount),
            'updatedAt': FieldValue.serverTimestamp(),
          });
        }
        return true;
      });
      if (paid && changed) {
        await _logActivitySafe(
          familyId: familyId,
          type: 'bill_paid',
          title: bill.name,
          subtitle: bill.isGoal ? 'Comprou objetivo' : 'Pagou conta',
          amountCents: bill.effectiveMonthlyAmountCents,
        );
      }
    } on FirebaseException catch (e) {
      throw AuthFamilyException(_translate(e));
    }
  }

  static int _installmentToReverse(Bill bill) {
    if (bill.amountCents <= 0) return 0;
    final remainder = bill.paidInstallmentsCents % bill.amountCents;
    return min(
      bill.paidInstallmentsCents,
      remainder == 0 ? bill.amountCents : remainder,
    );
  }

  @override
  Future<void> saveBox({
    required String familyId,
    required SavingBox box,
    required String uid,
  }) async {
    final now = FieldValue.serverTimestamp();
    try {
      if (box.id.isEmpty) {
        await _boxes(familyId).add(<String, dynamic>{
          ...box.toWriteMap(),
          'createdBy': uid,
          'createdAt': now,
          'updatedAt': now,
        });
      } else {
        await _boxes(familyId)
            .doc(box.id)
            .update(<String, dynamic>{...box.toWriteMap(), 'updatedAt': now});
      }
    } on FirebaseException catch (e) {
      throw AuthFamilyException(_translate(e));
    }
  }

  @override
  Future<void> deleteBox({
    required String familyId,
    required String boxId,
  }) async {
    try {
      await _boxes(familyId).doc(boxId).delete();
    } on FirebaseException catch (e) {
      throw AuthFamilyException(_translate(e));
    }
  }

  @override
  Stream<List<PlanDeposit>> watchPlanDeposits(String familyId) => _db
      .collection('families')
      .doc(familyId)
      .collection('plan_deposits')
      .snapshots()
      .map((snap) => snap.docs.map(PlanDeposit.fromFirestore).toList());

  @override
  Future<void> recordPlanDeposit({
    required String familyId,
    required String boxId,
    required String weekKey,
    required String itemKey,
    required String label,
    required int amountCents,
  }) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null || amountCents <= 0) return;
    final ref = _db
        .collection('families')
        .doc(familyId)
        .collection('plan_deposits')
        .doc(Uri.encodeComponent('$uid|$weekKey|$itemKey'));
    final boxRef = _boxes(familyId).doc(boxId);
    try {
      await _db.runTransaction((tx) async {
        final existing = await tx.get(ref);
        if (existing.exists) return;
        final box = await tx.get(boxRef);
        if (!box.exists) {
          throw const AuthFamilyException('Caixinha não encontrada.');
        }
        final balance = (box.data()?['balanceCents'] as num?)?.toInt() ?? 0;
        tx.update(boxRef, {
          'balanceCents': balance + amountCents,
          'updatedAt': FieldValue.serverTimestamp(),
        });
        tx.set(ref, {
          'uid': uid,
          'weekKey': weekKey,
          'itemKey': itemKey,
          'label': label,
          'amountCents': amountCents,
          'createdAt': FieldValue.serverTimestamp(),
        });
      });
    } on FirebaseException catch (e) {
      throw AuthFamilyException(_translate(e));
    }
  }

  @override
  Future<void> addToBoxBalance({
    required String familyId,
    required String boxId,
    required int deltaCents,
  }) async {
    if (deltaCents <= 0) {
      return;
    }
    try {
      final ref = _boxes(familyId).doc(boxId);
      final snap = await ref.get();
      if (!snap.exists) {
        return;
      }
      final boxName = (snap.data()?['name'] as String?) ?? 'Caixinha';
      await ref.update(<String, dynamic>{
        'balanceCents': FieldValue.increment(deltaCents),
        'updatedAt': FieldValue.serverTimestamp(),
      });
      await _logActivitySafe(
        familyId: familyId,
        type: 'box_deposit',
        title: boxName,
        subtitle: 'Guardou na caixinha',
        amountCents: deltaCents,
      );
    } on FirebaseException catch (e) {
      throw AuthFamilyException(_translate(e));
    }
  }

  @override
  Future<void> setBoxBalance({
    required String familyId,
    required String boxId,
    required int newBalanceCents,
  }) async {
    try {
      await _boxes(familyId).doc(boxId).update(<String, dynamic>{
        'balanceCents': max(0, newBalanceCents),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } on FirebaseException catch (e) {
      throw AuthFamilyException(_translate(e));
    }
  }

  @override
  Future<void> createSuggestedBoxes({
    required Family family,
    required String uid,
  }) async {
    final suggestions = <SavingBox>[
      if (family.emergencyReserveMonthlyCents > 0)
        SavingBox(
          id: '',
          name: 'Imprevistos',
          icon: BoxIconKind.shield,
          allocationCents: family.emergencyReserveMonthlyCents,
          period: IncomeFrequency.monthly,
        ),
      if (family.groceryBudgetMonthlyCents > 0)
        SavingBox(
          id: '',
          name: 'Mercado',
          icon: BoxIconKind.cart,
          allocationCents: family.groceryBudgetMonthlyCents,
          period: IncomeFrequency.monthly,
        ),
      if (family.minWeeklyFreeCents > 0)
        SavingBox(
          id: '',
          name: 'Livre da semana',
          icon: BoxIconKind.savings,
          allocationCents: family.minWeeklyFreeCents,
          period: IncomeFrequency.weekly,
        ),
    ];
    if (suggestions.isEmpty) {
      throw const AuthFamilyException(
        'Defina os valores da família antes de gerar as caixinhas sugeridas.',
      );
    }

    final now = FieldValue.serverTimestamp();
    final batch = _db.batch();
    for (final box in suggestions) {
      batch.set(_boxes(family.id).doc(), <String, dynamic>{
        ...box.toWriteMap(),
        'createdBy': uid,
        'createdAt': now,
        'updatedAt': now,
      });
    }
    try {
      await batch.commit();
    } on FirebaseException catch (e) {
      throw AuthFamilyException(_translate(e));
    }
  }

  CollectionReference<Map<String, dynamic>> _incomesRef(String familyId) =>
      _db.collection('families').doc(familyId).collection('incomes');

  @override
  Stream<List<IncomeEntry>> watchIncomes(String familyId) {
    return _incomesRef(familyId)
        .orderBy('expectedDate', descending: true)
        .snapshots()
        .map(
          (snap) =>
              snap.docs.map(IncomeEntry.fromFirestore).toList(growable: false),
        );
  }

  @override
  Future<void> saveIncome({
    required String familyId,
    required IncomeEntry entry,
    required String uid,
  }) async {
    final now = FieldValue.serverTimestamp();
    final ref = entry.id.isEmpty
        ? _incomesRef(familyId).doc()
        : _incomesRef(familyId).doc(entry.id);
    try {
      if (entry.id.isEmpty) {
        await ref.set(<String, dynamic>{
          ...entry.toWriteMap(),
          'createdBy': uid,
          'createdAt': now,
          'updatedAt': now,
        });
      } else {
        await ref.update(<String, dynamic>{
          ...entry.toWriteMap(),
          'updatedAt': now,
        });
      }
    } on FirebaseException catch (e) {
      throw AuthFamilyException(_translate(e));
    }
  }

  @override
  Future<void> setIncomeReceived({
    required String familyId,
    required String incomeId,
    required bool received,
  }) async {
    try {
      await _incomesRef(familyId).doc(incomeId).update(<String, dynamic>{
        'received': received,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } on FirebaseException catch (e) {
      throw AuthFamilyException(_translate(e));
    }
  }

  @override
  Future<void> transferBoxToCardLimit({
    required String familyId,
    required SavingBox box,
    required CreditCard card,
    required int amountCents,
  }) async {
    if (amountCents <= 0) return;
    final now = FieldValue.serverTimestamp();
    final newBoxBalance = max(0, box.balanceCents - amountCents);
    final newCardLimit = card.limitCents + amountCents;
    final batch = _db.batch();
    batch.update(
      _db.collection('families').doc(familyId).collection('boxes').doc(box.id),
      <String, dynamic>{'balanceCents': newBoxBalance, 'updatedAt': now},
    );
    batch.update(
      _db.collection('families').doc(familyId).collection('cards').doc(card.id),
      <String, dynamic>{'limitCents': newCardLimit, 'updatedAt': now},
    );
    try {
      await batch.commit();
      await _logActivitySafe(
        familyId: familyId,
        type: 'limit_transfer',
        title: '${box.name} → ${card.name}',
        subtitle: 'Aumentou limite do cartão',
        amountCents: amountCents,
      );
    } on FirebaseException catch (e) {
      throw AuthFamilyException(_translate(e));
    }
  }

  @override
  Future<void> deleteIncome({
    required String familyId,
    required String incomeId,
  }) async {
    try {
      await _incomesRef(familyId).doc(incomeId).delete();
    } on FirebaseException catch (e) {
      throw AuthFamilyException(_translate(e));
    }
  }

  CollectionReference<Map<String, dynamic>> _activitiesRef(String familyId) =>
      _db.collection('families').doc(familyId).collection('activities');

  @override
  Stream<List<FamilyActivity>> watchActivities(String familyId) {
    return _activitiesRef(familyId)
        .orderBy('createdAt', descending: true)
        .limit(12)
        .snapshots()
        .map(
          (snap) => snap.docs
              .map(FamilyActivity.fromFirestore)
              .toList(growable: false),
        );
  }

  @override
  Stream<Map<String, MonthlyOverride>> watchMonthlyOverrides(String familyId) {
    return _db
        .collection('families')
        .doc(familyId)
        .collection('monthly_overrides')
        .snapshots()
        .map(
          (snap) => <String, MonthlyOverride>{
            for (final doc in snap.docs)
              doc.id: MonthlyOverride.fromFirestore(doc),
          },
        );
  }

  @override
  Stream<List<BoxExpense>> watchBoxExpenses(String familyId) {
    return _db
        .collection('families')
        .doc(familyId)
        .collection('box_expenses')
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map(
          (snap) => snap.docs
              .map(BoxExpense.fromFirestore)
              .toList(growable: false),
        );
  }

  @override
  Future<void> recordBoxExpense({
    required String familyId,
    required SavingBox box,
    required int amountCents,
    required String description,
    required String uid,
  }) async {
    if (amountCents <= 0) return;
    final nextBalance = max(0, box.balanceCents - amountCents);
    try {
      final batch = _db.batch();
      final boxRef = _boxes(familyId).doc(box.id);
      batch.update(boxRef, <String, dynamic>{
        'balanceCents': nextBalance,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      final expenseRef = _db
          .collection('families')
          .doc(familyId)
          .collection('box_expenses')
          .doc();
      batch.set(expenseRef, <String, dynamic>{
        'boxId': box.id,
        'boxName': box.name,
        'amountCents': amountCents,
        'description': description.trim(),
        'uid': uid,
        'createdAt': FieldValue.serverTimestamp(),
      });
      await batch.commit();
      await _logActivitySafe(
        familyId: familyId,
        type: 'box_expense',
        title: 'Gasto em ${box.name}',
        subtitle: description.trim().isEmpty
            ? 'Saída registrada da caixinha'
            : description.trim(),
        amountCents: amountCents,
      );
    } on FirebaseException catch (e) {
      throw AuthFamilyException(_translate(e));
    }
  }

  @override
  Future<void> confirmMonthPlan({
    required String familyId,
    required String monthKey,
    required Map<String, int> billAmountOverrides,
    required Map<String, int> variableAmounts,
    required String uid,
  }) async {
    try {
      final batch = _db.batch();
      final overrideRef = _db
          .collection('families')
          .doc(familyId)
          .collection('monthly_overrides')
          .doc(monthKey);
      batch.set(
        overrideRef,
        <String, dynamic>{
          'monthKey': monthKey,
          'confirmed': true,
          'confirmedBy': uid,
          'confirmedAt': FieldValue.serverTimestamp(),
          'billAmountOverrides': billAmountOverrides,
        },
        SetOptions(merge: true),
      );
      for (final entry in variableAmounts.entries) {
        final billRef = _bills(familyId).doc(entry.key);
        batch.set(
          billRef,
          <String, dynamic>{
            'monthlyAmounts': <String, int>{monthKey: entry.value},
          },
          SetOptions(merge: true),
        );
      }
      await batch.commit();
      await _logActivitySafe(
        familyId: familyId,
        type: 'month_confirmed',
        title: 'Mês confirmado',
        subtitle: 'Valores das contas confirmados para $monthKey',
        amountCents: 0,
      );
    } on FirebaseException catch (e) {
      throw AuthFamilyException(_translate(e));
    }
  }

  Future<void> _logActivitySafe({
    required String familyId,
    required String type,
    required String title,
    required String subtitle,
    required int amountCents,
  }) async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) return;
      final userName = (user.displayName ?? '').trim().isNotEmpty
          ? user.displayName!.trim()
          : (user.email ?? 'Membro').split('@').first;
      await _activitiesRef(familyId).add(<String, dynamic>{
        'uid': user.uid,
        'userName': userName,
        'type': type,
        'title': title,
        'subtitle': subtitle,
        'amountCents': amountCents,
        'createdAt': FieldValue.serverTimestamp(),
      });
    } catch (_) {
      // Never block primary financial actions if activity logging fails.
    }
  }

  static String _translate(FirebaseException e) {
    switch (e.code) {
      case 'permission-denied':
        return 'Permissão negada. Verifique se você ainda faz parte da família.';
      case 'unavailable':
        return 'Serviço indisponível. Verifique sua conexão.';
      default:
        return 'Erro ao salvar (${e.code}). Tente novamente.';
    }
  }
}
