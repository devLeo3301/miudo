import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:miudo/main.dart';
import 'package:miudo/models/bill.dart';
import 'package:miudo/models/box_expense.dart';
import 'package:miudo/models/credit_card.dart';
import 'package:miudo/models/family.dart';
import 'package:miudo/models/family_activity.dart';
import 'package:miudo/models/income_entry.dart';
import 'package:miudo/models/monthly_override.dart';
import 'package:miudo/models/plan_deposit.dart';
import 'package:miudo/models/saving_box.dart';
import 'package:miudo/models/user_device.dart';
import 'package:miudo/models/user_profile.dart';
import 'package:miudo/services/auth_family_service.dart';
import 'package:miudo/services/plan_snapshot_service.dart';
import 'package:miudo/services/planning_service.dart';
import 'package:miudo/utils/currency_utils.dart';

class _FakeUser implements User {
  _FakeUser({
    required this.uid,
    required this.email,
    required this.displayName,
  });

  @override
  final String uid;

  @override
  final String? email;

  @override
  final String? displayName;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeAuthFamilyRepository implements AuthFamilyRepository {
  final ValueNotifier<bool> _isRegistering = ValueNotifier<bool>(false);
  final StreamController<User?> _authController =
      StreamController<User?>.broadcast();
  final StreamController<void> _storeUpdates =
      StreamController<void>.broadcast();

  User? _currentUser;
  final Map<String, UserProfile> profiles = <String, UserProfile>{};
  final Map<String, Family> families = <String, Family>{};
  final Map<String, List<FamilyMember>> membersByFamily =
      <String, List<FamilyMember>>{};
  final Map<String, List<UserDevice>> devicesByUser =
      <String, List<UserDevice>>{};
  final Map<String, String> familyIdByCode = <String, String>{};

  @override
  ValueListenable<bool> get isRegistering => _isRegistering;

  @override
  User? get currentUser => _currentUser;

  @override
  Stream<User?> get authStateChanges async* {
    yield _currentUser;
    yield* _authController.stream;
  }

  @override
  Stream<UserProfile?> watchUserProfile(String uid) async* {
    yield profiles[uid];
    await for (final _ in _storeUpdates.stream) {
      yield profiles[uid];
    }
  }

  @override
  Stream<Family?> watchFamily(String familyId) async* {
    yield families[familyId];
    await for (final _ in _storeUpdates.stream) {
      yield families[familyId];
    }
  }

  @override
  Stream<List<FamilyMember>> watchFamilyMembers(String familyId) async* {
    yield membersByFamily[familyId] ?? const <FamilyMember>[];
    await for (final _ in _storeUpdates.stream) {
      yield membersByFamily[familyId] ?? const <FamilyMember>[];
    }
  }

  @override
  Stream<List<UserDevice>> watchUserDevices(String uid) async* {
    yield devicesByUser[uid] ?? const <UserDevice>[];
    await for (final _ in _storeUpdates.stream) {
      yield devicesByUser[uid] ?? const <UserDevice>[];
    }
  }

  @override
  Future<void> signIn({
    required String email,
    required String password,
  }) async {
    if (password != '123456') {
      throw const AuthFamilyException('E-mail ou senha incorretos.');
    }
    final matching = profiles.values
        .where((p) => p.email == email.trim().toLowerCase())
        .toList();
    if (matching.isEmpty) {
      throw const AuthFamilyException('E-mail ou senha incorretos.');
    }
    final profile = matching.first;
    _currentUser = _FakeUser(
      uid: profile.uid,
      email: profile.email,
      displayName: profile.name,
    );
    _authController.add(_currentUser);
  }

  @override
  Future<void> sendPasswordResetEmail(String email) async {}

  @override
  Future<void> registerAndCreateFamily({
    required String name,
    required String email,
    required String password,
    String? familyName,
  }) async {
    _isRegistering.value = true;
    try {
      final uid = 'uid_${profiles.length + 1}';
      final familyId = 'fam_${families.length + 1}';
      const code = 'M8K4P2';
      final now = DateTime(2026, 12, 13);
      final resolvedFamilyName = (familyName?.trim().isNotEmpty ?? false)
          ? familyName!.trim()
          : 'Família de ${name.trim()}';

      families[familyId] = Family(
        id: familyId,
        name: resolvedFamilyName,
        ownerId: uid,
        inviteCode: code,
        memberIds: <String>[uid],
        createdAt: now,
        updatedAt: now,
        setupCompleted: false,
      );
      familyIdByCode[code] = familyId;
      profiles[uid] = UserProfile(
        uid: uid,
        name: name.trim(),
        email: email.trim().toLowerCase(),
        familyId: familyId,
        role: 'owner',
        inviteCodeUsed: code,
        createdAt: now,
        updatedAt: now,
        profileCompleted: false,
      );
      membersByFamily[familyId] = <FamilyMember>[
        FamilyMember(
          uid: uid,
          name: name.trim(),
          email: email.trim().toLowerCase(),
          role: 'owner',
          joinedAt: now,
        ),
      ];
      _currentUser = _FakeUser(
        uid: uid,
        email: email.trim().toLowerCase(),
        displayName: name.trim(),
      );
      _storeUpdates.add(null);
    } finally {
      _isRegistering.value = false;
      _authController.add(_currentUser);
    }
  }

  @override
  Future<void> registerAndJoinFamily({
    required String name,
    required String email,
    required String password,
    required String inviteCode,
  }) async {
    _isRegistering.value = true;
    try {
      final cleanCode = AuthFamilyService.normalizeInviteCode(inviteCode);
      final familyId = familyIdByCode[cleanCode];
      if (familyId == null) {
        throw AuthFamilyException(
          'Código de família "$cleanCode" não encontrado.',
        );
      }

      final uid = 'uid_${profiles.length + 1}';
      final now = DateTime(2026, 12, 13);
      final existing = families[familyId]!;
      families[familyId] = Family(
        id: existing.id,
        name: existing.name,
        ownerId: existing.ownerId,
        inviteCode: existing.inviteCode,
        memberIds: <String>[...existing.memberIds, uid],
        createdAt: existing.createdAt,
        updatedAt: now,
        setupCompleted: existing.setupCompleted,
        emergencyReserveMonthlyCents: existing.emergencyReserveMonthlyCents,
        groceryBudgetMonthlyCents: existing.groceryBudgetMonthlyCents,
        minWeeklyFreeCents: existing.minWeeklyFreeCents,
      );
      profiles[uid] = UserProfile(
        uid: uid,
        name: name.trim(),
        email: email.trim().toLowerCase(),
        familyId: familyId,
        role: 'member',
        inviteCodeUsed: cleanCode,
        createdAt: now,
        updatedAt: now,
        profileCompleted: false,
      );
      membersByFamily[familyId] = <FamilyMember>[
        ...?membersByFamily[familyId],
        FamilyMember(
          uid: uid,
          name: name.trim(),
          email: email.trim().toLowerCase(),
          role: 'member',
          joinedAt: now,
        ),
      ];
      _currentUser = _FakeUser(
        uid: uid,
        email: email.trim().toLowerCase(),
        displayName: name.trim(),
      );
      _storeUpdates.add(null);
    } finally {
      _isRegistering.value = false;
      _authController.add(_currentUser);
    }
  }

  @override
  Future<void> saveUserProfileSetup({
    required UserProfile currentProfile,
    required String deviceName,
    required String photoBase64,
    required IncomeFrequency incomeFrequency,
    required int incomeCents,
    String? updatedName,
    String whatsappPhone = '',
    int workDaysPerPeriod = 0,
    int paydayOfWeek = 0,
    int paydayOfMonth = 0,
  }) async {
    final now = DateTime(2026, 12, 13);
    final deviceId = 'web_dev_${currentProfile.uid}';
    final resolvedName = (updatedName?.trim().isNotEmpty ?? false)
        ? updatedName!.trim()
        : currentProfile.name;

    profiles[currentProfile.uid] = UserProfile(
      uid: currentProfile.uid,
      name: resolvedName,
      email: currentProfile.email,
      familyId: currentProfile.familyId,
      role: currentProfile.role,
      inviteCodeUsed: currentProfile.inviteCodeUsed,
      createdAt: currentProfile.createdAt,
      updatedAt: now,
      profileCompleted: true,
      photoBase64: photoBase64,
      deviceId: deviceId,
      deviceName: deviceName.trim(),
      incomeFrequency: incomeFrequency,
      incomeCents: incomeCents,
    );

    devicesByUser[currentProfile.uid] = <UserDevice>[
      UserDevice(
        deviceId: deviceId,
        uid: currentProfile.uid,
        familyId: currentProfile.familyId,
        deviceName: deviceName.trim(),
        platform: 'web',
        fcmToken: '',
        notificationsEnabled: true,
        createdAt: now,
        updatedAt: now,
      ),
    ];

    final existingMembers =
        membersByFamily[currentProfile.familyId] ?? <FamilyMember>[];
    membersByFamily[currentProfile.familyId] = existingMembers.map((m) {
      if (m.uid != currentProfile.uid) {
        return m;
      }
      return FamilyMember(
        uid: m.uid,
        name: resolvedName,
        email: m.email,
        role: m.role,
        joinedAt: m.joinedAt,
        photoBase64: photoBase64,
        deviceName: deviceName.trim(),
        incomeFrequency: incomeFrequency,
        incomeCents: incomeCents,
      );
    }).toList();

    _storeUpdates.add(null);
  }

  @override
  Future<void> toggleMissedWorkDate({
    required UserProfile currentProfile,
    required DateTime date,
  }) async {}

  @override
  Future<void> markTutorialCompleted({required String uid}) async {}

  @override
  Future<void> saveFamilyFinancialSetup({
    required String familyId,
    required int emergencyReserveMonthlyCents,
    required int groceryBudgetMonthlyCents,
    required int minWeeklyFreeCents,
  }) async {
    final existing = families[familyId]!;
    families[familyId] = Family(
      id: existing.id,
      name: existing.name,
      ownerId: existing.ownerId,
      inviteCode: existing.inviteCode,
      memberIds: existing.memberIds,
      createdAt: existing.createdAt,
      updatedAt: DateTime(2026, 12, 13),
      setupCompleted: true,
      emergencyReserveMonthlyCents: emergencyReserveMonthlyCents,
      groceryBudgetMonthlyCents: groceryBudgetMonthlyCents,
      minWeeklyFreeCents: minWeeklyFreeCents,
    );
    _storeUpdates.add(null);
  }

  @override
  Future<void> createFamilyForCurrentUser({
    required String name,
    required String email,
    String? familyName,
  }) async {}

  @override
  Future<void> joinFamilyForCurrentUser({
    required String name,
    required String email,
    required String inviteCode,
  }) async {}

  @override
  Future<void> updateFamilyName({
    required String familyId,
    required String inviteCode,
    required String newName,
  }) async {}

  @override
  Future<void> updateFamilySplit({
    required String familyId,
    required String splitMode,
    required Map<String, int> memberSplitPercents,
  }) async {}

  @override
  Future<void> updateNextMonthReservePercent({
    required String familyId,
    required int percent,
  }) async {}

  @override
  Future<void> signOut() async {
    _currentUser = null;
    _authController.add(null);
  }
}

class FakePlanningRepository implements PlanningRepository {
  @override
  Stream<List<BoxExpense>> watchBoxExpenses(String familyId) =>
      Stream<List<BoxExpense>>.value(const <BoxExpense>[]);

  @override
  Future<void> recordBoxExpense({
    required String familyId,
    required SavingBox box,
    required int amountCents,
    required String description,
    required String uid,
  }) async {}

  @override
  Future<void> confirmMonthPlan({
    required String familyId,
    required String monthKey,
    required Map<String, int> billAmountOverrides,
    required Map<String, int> variableAmounts,
    required String uid,
  }) async {}

  final Map<String, List<Bill>> _bills = <String, List<Bill>>{};
  final Map<String, List<SavingBox>> _boxes = <String, List<SavingBox>>{};
  final Map<String, List<CreditCard>> _cards = <String, List<CreditCard>>{};
  final StreamController<void> _updates = StreamController<void>.broadcast();
  int _seq = 0;

  @override
  Stream<List<CreditCard>> watchCards(String familyId) async* {
    yield List<CreditCard>.of(_cards[familyId] ?? const <CreditCard>[]);
    await for (final _ in _updates.stream) {
      yield List<CreditCard>.of(_cards[familyId] ?? const <CreditCard>[]);
    }
  }

  @override
  Future<void> saveCard({
    required String familyId,
    required CreditCard card,
    required String uid,
  }) async {
    final list = _cards.putIfAbsent(familyId, () => <CreditCard>[]);
    final saved = CreditCard(
      id: card.id.isEmpty ? 'card_${++_seq}' : card.id,
      name: card.name,
      last4: card.last4,
      limitCents: card.limitCents,
      closingDay: card.closingDay,
      dueDay: card.dueDay,
      currentInvoiceCents: card.currentInvoiceCents,
      subscriptions: card.subscriptions,
      assigneeUid: card.assigneeUid,
      paidMonths: card.paidMonths,
      createdBy: uid,
    );
    list.removeWhere((c) => c.id == saved.id);
    list.add(saved);
    _updates.add(null);
  }

  @override
  Future<void> deleteCard({
    required String familyId,
    required String cardId,
  }) async {
    _cards[familyId]?.removeWhere((c) => c.id == cardId);
    _updates.add(null);
  }

  @override
  Future<void> setCardPaid({
    required String familyId,
    required CreditCard card,
    required String monthKey,
    required bool paid,
    bool deductFromBox = true,
  }) async {
    _updates.add(null);
  }

  @override
  Future<void> transferBoxToCardLimit({
    required String familyId,
    required SavingBox box,
    required CreditCard card,
    required int amountCents,
  }) async {
    _updates.add(null);
  }

  @override
  Stream<List<IncomeEntry>> watchIncomes(String familyId) async* {
    yield const <IncomeEntry>[];
  }

  @override
  Stream<List<FamilyActivity>> watchActivities(String familyId) async* {
    yield const <FamilyActivity>[];
  }

  @override
  Stream<Map<String, MonthlyOverride>> watchMonthlyOverrides(
    String familyId,
  ) async* {
    yield const <String, MonthlyOverride>{};
  }

  @override
  Stream<List<PlanDeposit>> watchPlanDeposits(String familyId) async* {
    yield const <PlanDeposit>[];
  }

  @override
  Future<void> recordPlanDeposit({
    required String familyId,
    required String boxId,
    required String weekKey,
    required String itemKey,
    required String label,
    required int amountCents,
  }) async {}

  @override
  Future<void> saveIncome({
    required String familyId,
    required IncomeEntry entry,
    required String uid,
  }) async {}

  @override
  Future<void> setIncomeReceived({
    required String familyId,
    required String incomeId,
    required bool received,
  }) async {}

  @override
  Future<void> deleteIncome({
    required String familyId,
    required String incomeId,
  }) async {}

  @override
  Stream<List<Bill>> watchBills(String familyId) async* {
    yield List<Bill>.of(_bills[familyId] ?? const <Bill>[]);
    await for (final _ in _updates.stream) {
      yield List<Bill>.of(_bills[familyId] ?? const <Bill>[]);
    }
  }

  @override
  Stream<List<SavingBox>> watchBoxes(String familyId) async* {
    yield List<SavingBox>.of(_boxes[familyId] ?? const <SavingBox>[]);
    await for (final _ in _updates.stream) {
      yield List<SavingBox>.of(_boxes[familyId] ?? const <SavingBox>[]);
    }
  }

  @override
  Future<void> saveBill({
    required String familyId,
    required Bill bill,
    required String uid,
  }) async {
    final list = _bills.putIfAbsent(familyId, () => <Bill>[]);
    final saved = Bill(
      id: bill.id.isEmpty ? 'bill_${++_seq}' : bill.id,
      name: bill.name,
      category: bill.category,
      amountCents: bill.amountCents,
      dueDay: bill.dueDay,
      assigneeUid: bill.assigneeUid,
      autoDeduct: bill.autoDeduct,
      paidWeek: bill.paidWeek,
      isVariable: bill.isVariable,
      amountInputDay: bill.amountInputDay,
      paidMonths: bill.paidMonths,
      createdBy: uid,
    );
    list.removeWhere((b) => b.id == saved.id);
    list.add(saved);

    // Mirror production: create/sync linked caixinha automatically
    final boxList = _boxes.putIfAbsent(familyId, () => <SavingBox>[]);
    final existingIdx = boxList.indexWhere((b) => b.billId == saved.id);
    final existingBalance =
        existingIdx >= 0 ? boxList[existingIdx].balanceCents : 0;
    final linked = SavingBox(
      id: saved.linkedBoxId,
      name: saved.name,
      icon: BoxIconKind.savings,
      allocationCents: saved.amountCents,
      period: IncomeFrequency.monthly,
      balanceCents: existingBalance,
      goalCents: saved.amountCents,
      assigneeUid: saved.assigneeUid,
      billId: saved.id,
      createdBy: uid,
    );
    if (existingIdx >= 0) {
      boxList[existingIdx] = linked;
    } else {
      boxList.add(linked);
    }
    _updates.add(null);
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
    final list = _bills[familyId];
    if (list == null) {
      return;
    }
    final idx = list.indexWhere((b) => b.id == bill.id);
    if (idx < 0) {
      return;
    }
    final months = <String>{...list[idx].paidMonths};
    if (paid) {
      months.add(monthKey);
    } else {
      months.remove(monthKey);
    }
    list[idx] = Bill(
      id: bill.id,
      name: bill.name,
      category: bill.category,
      amountCents: bill.amountCents,
      dueDay: bill.dueDay,
      assigneeUid: bill.assigneeUid,
      autoDeduct: bill.autoDeduct,
      paidWeek: bill.paidWeek,
      isVariable: bill.isVariable,
      amountInputDay: bill.amountInputDay,
      paidMonths: months.toList(),
      monthlyAmounts: list[idx].monthlyAmounts,
      nextMonthReservePercent: list[idx].nextMonthReservePercent,
      replanVersion:
          replan ? list[idx].replanVersion + 1 : list[idx].replanVersion,
      createdBy: bill.createdBy,
    );
    if (paid && deductFromBox) {
      final boxList = _boxes[familyId];
      if (boxList != null) {
        final bIdx = boxList.indexWhere((b) => b.id == bill.linkedBoxId);
        if (bIdx >= 0) {
          final b = boxList[bIdx];
          final next = b.balanceCents - bill.amountCents;
          boxList[bIdx] = SavingBox(
            id: b.id,
            name: b.name,
            icon: b.icon,
            allocationCents: b.allocationCents,
            period: b.period,
            balanceCents: next < 0 ? 0 : next,
            goalCents: b.goalCents,
            assigneeUid: b.assigneeUid,
            billId: b.billId,
            createdBy: b.createdBy,
          );
        }
      }
    }
    _updates.add(null);
  }

  @override
  Future<void> addToBoxBalance({
    required String familyId,
    required String boxId,
    required int deltaCents,
  }) async {
    final boxList = _boxes[familyId];
    if (boxList == null) {
      return;
    }
    final idx = boxList.indexWhere((b) => b.id == boxId);
    if (idx < 0) {
      return;
    }
    final b = boxList[idx];
    boxList[idx] = SavingBox(
      id: b.id,
      name: b.name,
      icon: b.icon,
      allocationCents: b.allocationCents,
      period: b.period,
      balanceCents: b.balanceCents + deltaCents,
      goalCents: b.goalCents,
      assigneeUid: b.assigneeUid,
      billId: b.billId,
      createdBy: b.createdBy,
    );
    _updates.add(null);
  }

  @override
  Future<void> setBoxBalance({
    required String familyId,
    required String boxId,
    required int newBalanceCents,
  }) async {
    final boxList = _boxes[familyId];
    if (boxList == null) {
      return;
    }
    final idx = boxList.indexWhere((b) => b.id == boxId);
    if (idx < 0) {
      return;
    }
    final b = boxList[idx];
    boxList[idx] = SavingBox(
      id: b.id,
      name: b.name,
      icon: b.icon,
      allocationCents: b.allocationCents,
      period: b.period,
      balanceCents: newBalanceCents,
      goalCents: b.goalCents,
      assigneeUid: b.assigneeUid,
      billId: b.billId,
      createdBy: b.createdBy,
    );
    _updates.add(null);
  }

  @override
  Future<void> deleteBill({
    required String familyId,
    required String billId,
  }) async {
    _bills[familyId]?.removeWhere((b) => b.id == billId);
    _updates.add(null);
  }

  @override
  Future<void> saveBox({
    required String familyId,
    required SavingBox box,
    required String uid,
  }) async {
    final list = _boxes.putIfAbsent(familyId, () => <SavingBox>[]);
    final saved = SavingBox(
      id: box.id.isEmpty ? 'box_${++_seq}' : box.id,
      name: box.name,
      icon: box.icon,
      allocationCents: box.allocationCents,
      period: box.period,
      balanceCents: box.balanceCents,
      goalCents: box.goalCents,
      assigneeUid: box.assigneeUid,
      createdBy: uid,
    );
    list.removeWhere((b) => b.id == saved.id);
    list.add(saved);
    _updates.add(null);
  }

  @override
  Future<void> deleteBox({
    required String familyId,
    required String boxId,
  }) async {
    _boxes[familyId]?.removeWhere((b) => b.id == boxId);
    _updates.add(null);
  }

  @override
  Future<void> createSuggestedBoxes({
    required Family family,
    required String uid,
  }) async {
    await saveBox(
      familyId: family.id,
      uid: uid,
      box: SavingBox(
        id: '',
        name: 'Imprevistos',
        icon: BoxIconKind.shield,
        allocationCents: family.emergencyReserveMonthlyCents,
        period: IncomeFrequency.monthly,
      ),
    );
  }
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  testWidgets(
    'Fluxo completo com menu inferior: onboarding, contas, mês e família',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final fakeRepo = FakeAuthFamilyRepository();
      final fakePlanning = FakePlanningRepository();

      Future<void> goTab(String label) async {
        await tester.tap(
          find.descendant(
            of: find.byType(NavigationBar),
            matching: find.text(label),
          ),
        );
        await tester.pumpAndSettle();
      }

      Future<void> tapKey(String key) async {
        final finder = find.byKey(ValueKey(key));
        await tester.ensureVisible(finder);
        await tester.pumpAndSettle();
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      await tester.pumpWidget(
        MiudoApp(
          repository: fakeRepo,
          planning: fakePlanning,
          planLoader: ({
            required family,
            required members,
            required bills,
            required boxes,
            required cards,
            required year,
            required month,
            override,
          }) async =>
              PlanSnapshotService.buildPlansInMemory(
                family: family,
                members: members,
                bills: bills,
                boxes: boxes,
                cards: cards,
                year: year,
                month: month,
                override: override,
              ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Login screen -> register creating a family
      expect(find.text('Bem-vindo de volta ao Miúdo'), findsOneWidget);
      await tapKey('tab_register');

      await tester.enterText(
        find.byKey(const ValueKey('register_name_field')),
        'Leonardo Silva',
      );
      await tester.enterText(
        find.byKey(const ValueKey('auth_email_field')),
        'leo@miudo.app',
      );
      await tester.enterText(
        find.byKey(const ValueKey('auth_password_field')),
        '123456',
      );
      await tester.enterText(
        find.byKey(const ValueKey('family_name_field')),
        'Família Silva',
      );
      await tapKey('auth_submit_button');

      // 2. Profile onboarding (step 1/2)
      expect(find.text('Configure seu perfil no Miúdo'), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('profile_device_name_field')),
        'iPhone do Leo',
      );
      await tester.enterText(
        find.byKey(const ValueKey('profile_income_field')),
        '500000',
      );
      await tapKey('save_profile_setup_button');
      expect(fakeRepo.devicesByUser['uid_1']!.single.uid, 'uid_1');

      // 3. Family financial onboarding (step 2/2)
      expect(
        find.text('Configure a base financeira da família'),
        findsOneWidget,
      );
      await tester.enterText(
        find.byKey(const ValueKey('family_emergency_field')),
        '50000',
      );
      await tester.enterText(
        find.byKey(const ValueKey('family_grocery_field')),
        '120000',
      );
      await tester.enterText(
        find.byKey(const ValueKey('family_min_weekly_field')),
        '30000',
      );
      await tapKey('save_family_setup_button');

      // 4. Bottom navigation is visible with all five destinations + light mode default
      expect(find.byType(NavigationBar), findsOneWidget);
      final materialApp = tester.widget<MaterialApp>(find.byType(MaterialApp));
      expect(materialApp.themeMode, ThemeMode.light);

      // Toggle to dark mode and back to light mode via SettingsScreen
      await tapKey('profile_menu_button');
      await tapKey('theme_toggle_button');
      expect(
        tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
        ThemeMode.dark,
      );
      await tapKey('theme_toggle_button');
      expect(
        tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
        ThemeMode.light,
      );
      await tester.pageBack();
      await tester.pumpAndSettle();
      for (final label in [
        'Início',
        'Plano',
        'Contas',
        'Cartões',
        'Caixinhas',
      ]) {
        expect(
          find.descendant(
            of: find.byType(NavigationBar),
            matching: find.text(label),
          ),
          findsOneWidget,
        );
      }
      expect(find.text('Comece cadastrando suas contas'), findsOneWidget);

      // 5. Contas: add a bill
      await goTab('Contas');
      await tapKey('add_bill_button');
      await tester.enterText(
        find.byKey(const ValueKey('bill_name_field')),
        'Luz',
      );
      await tester.enterText(
        find.byKey(const ValueKey('bill_amount_field')),
        '15000',
      );
      await tester.enterText(
        find.byKey(const ValueKey('bill_due_day_field')),
        '10',
      );
      await tapKey('save_bill_button');
      expect(find.text('Luz'), findsOneWidget);
      expect(find.text('R\$ 150,00'), findsWidgets);

      // 6. Plano: plan for the current month
      await goTab('Plano');
      expect(find.text('Contas por vencimento'), findsOneWidget);

      // 7. Família (via SettingsScreen): code and member
      await tapKey('profile_menu_button');
      await tapKey('open_family_button');
      expect(find.text('M8K4P2'), findsOneWidget);
      expect(find.text('Família Silva'), findsOneWidget);
      expect(find.text('1 membro conectado'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();

      // 8. Caixinhas: linked bill caixinha was auto-created for Luz!
      await goTab('Caixinhas');
      expect(find.text('CAIXINHAS DAS CONTAS'), findsOneWidget);
      expect(find.byTooltip('Adicionar valor'), findsOneWidget);
      expect(find.byTooltip('Atualizar saldo'), findsOneWidget);

      // 9. Sign out and register second user with the code
      await tester.tap(find.byKey(const ValueKey('profile_menu_button')));
      await tester.pumpAndSettle();
      final signOutFinder = find.text('Sair da conta');
      await tester.ensureVisible(signOutFinder);
      await tester.pumpAndSettle();
      await tester.tap(signOutFinder);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sair'));
      await tester.pumpAndSettle();

      await tapKey('tab_register');
      await tapKey('option_join_family');
      await tester.enterText(
        find.byKey(const ValueKey('register_name_field')),
        'Mariana Silva',
      );
      await tester.enterText(
        find.byKey(const ValueKey('auth_email_field')),
        'mariana@miudo.app',
      );
      await tester.enterText(
        find.byKey(const ValueKey('auth_password_field')),
        '123456',
      );
      await tester.ensureVisible(find.byKey(const ValueKey('invite_code_field')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('invite_code_field')),
        'M8K4P2',
      );
      await tapKey('auth_submit_button');

      // 10. Member only does profile step (weekly income)
      expect(find.text('Configure seu perfil no Miúdo'), findsOneWidget);
      expect(find.text('1/2'), findsNothing);
      await tester.enterText(
        find.byKey(const ValueKey('profile_device_name_field')),
        'Samsung Mariana',
      );
      await tapKey('freq_weekly_option');
      await tester.enterText(
        find.byKey(const ValueKey('profile_income_field')),
        '100000',
      );
      await tapKey('save_profile_setup_button');

      // 11. Weekly user sees the week selector and can switch weeks
      await tapKey('profile_menu_button');
      await tapKey('open_family_button');
      expect(find.text('2 membros conectados'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await goTab('Plano');
      expect(find.byKey(const ValueKey('week_pill_1')), findsOneWidget);
      expect(find.byKey(const ValueKey('week_pill_4')), findsOneWidget);
      await tapKey('week_pill_4');
      expect(find.text('O que separar nesta semana'), findsOneWidget);
    },
  );
}
