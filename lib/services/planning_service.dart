import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/bill.dart';
import '../models/credit_card.dart';
import '../models/family.dart';
import '../models/income_entry.dart';
import '../models/saving_box.dart';
import '../utils/currency_utils.dart';
import 'auth_family_service.dart';

abstract class PlanningRepository {
  Stream<List<Bill>> watchBills(String familyId);
  Stream<List<SavingBox>> watchBoxes(String familyId);
  Stream<List<CreditCard>> watchCards(String familyId);
  Stream<List<IncomeEntry>> watchIncomes(String familyId);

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
  Future<void> setBillPaid({
    required String familyId,
    required Bill bill,
    required String monthKey,
    required bool paid,
    bool deductFromBox = true,
  });

  /// Creates the box when [SavingBox.id] is empty, otherwise updates it.
  Future<void> saveBox({
    required String familyId,
    required SavingBox box,
    required String uid,
  });

  Future<void> deleteBox({required String familyId, required String boxId});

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
  }) async {
    try {
      final updatedMonths = <String>{...bill.paidMonths};
      if (paid) {
        updatedMonths.add(monthKey);
      } else {
        updatedMonths.remove(monthKey);
      }

      final paidDelta = bill.isInstallment
          ? (paid
              ? bill.effectiveMonthlyAmountCents
              : -min(bill.amountCents, bill.paidInstallmentsCents))
          : 0;
      final nextPaidInstallments =
          max(0, bill.paidInstallmentsCents + paidDelta);

      final now = FieldValue.serverTimestamp();
      final batch = _db.batch();
      batch.update(_bills(familyId).doc(bill.id), <String, dynamic>{
        'paidMonths': updatedMonths.toList()..sort(),
        if (bill.isInstallment) 'paidInstallmentsCents': nextPaidInstallments,
        'updatedAt': now,
      });

      if (paid && deductFromBox) {
        final boxRef = _boxes(familyId).doc(bill.linkedBoxId);
        final boxSnap = await boxRef.get();
        if (boxSnap.exists) {
          final currentBalance =
              (boxSnap.data()?['balanceCents'] as num?)?.toInt() ?? 0;
          final deduct = bill.isInstallment
              ? bill.effectiveMonthlyAmountCents
              : bill.amountCents;
          final nextBalance = max(0, currentBalance - deduct);
          batch.update(boxRef, <String, dynamic>{
            'balanceCents': nextBalance,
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
        await _boxes(familyId).doc(box.id).update(<String, dynamic>{
          ...box.toWriteMap(),
          'updatedAt': now,
        });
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
      final current = (snap.data()?['balanceCents'] as num?)?.toInt() ?? 0;
      await ref.update(<String, dynamic>{
        'balanceCents': current + deltaCents,
        'updatedAt': FieldValue.serverTimestamp(),
      });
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
          (snap) => snap.docs
              .map(IncomeEntry.fromFirestore)
              .toList(growable: false),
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
      <String, dynamic>{
        'balanceCents': newBoxBalance,
        'updatedAt': now,
      },
    );
    batch.update(
      _db.collection('families').doc(familyId).collection('cards').doc(card.id),
      <String, dynamic>{
        'limitCents': newCardLimit,
        'updatedAt': now,
      },
    );
    try {
      await batch.commit();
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
