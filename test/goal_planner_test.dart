import 'package:flutter_test/flutter_test.dart';
import 'package:miudo/models/bill.dart';
import 'package:miudo/models/family.dart';
import 'package:miudo/models/user_profile.dart';
import 'package:miudo/services/plan_snapshot_service.dart';
import 'package:miudo/utils/currency_utils.dart';
import 'package:miudo/utils/goal_planner.dart';

final DateTime _refDate = DateTime(2026, 12, 29);

UserProfile _soloProfile({int monthlyIncome = 400000}) {
  return UserProfile(
    uid: 'leo',
    name: 'Leo',
    email: 'leo@miudo.app',
    familyId: 'fam',
    role: 'owner',
    inviteCodeUsed: 'ABC123',
    createdAt: _refDate,
    updatedAt: _refDate,
    profileCompleted: true,
    incomeFrequency: IncomeFrequency.monthly,
    incomeCents: monthlyIncome,
  );
}

FamilyMember _member(UserProfile p) {
  return FamilyMember(
    uid: p.uid,
    name: p.name,
    email: p.email,
    role: p.role,
    joinedAt: _refDate,
    incomeFrequency: p.incomeFrequency,
    incomeCents: p.incomeCents,
  );
}

Family _family({int minWeekly = 10000}) {
  return Family(
    id: 'fam',
    name: 'Silva',
    ownerId: 'leo',
    inviteCode: 'ABC123',
    memberIds: const ['leo'],
    createdAt: _refDate,
    updatedAt: _refDate,
    setupCompleted: true,
    minWeeklyFreeCents: minWeekly,
  );
}

void main() {
  test('Moto R\$ 3.000,00 em 6 meses: viável confortável com cronograma exato', () {
    final leo = _soloProfile(monthlyIncome: 400000); // R$ 4.000/mês
    final analysis = GoalPlanner.analyze(
      targetAmountCents: 300000, // R$ 3.000
      alreadySavedCents: 0,
      mode: GoalDeadlineMode.byMonths,
      selectedMonths: 6,
      targetDate: null,
      profile: leo,
      family: _family(minWeekly: 10000), // R$ 400/mês de folga mínima
      members: [_member(leo)],
      bills: const [
        Bill(
          id: 'aluguel',
          name: 'Aluguel',
          category: BillCategory.rent,
          amountCents: 180000, // R$ 1.800
          dueDay: 10,
          assigneeUid: 'leo',
        ),
      ],
      boxes: const [],
      cards: const [],
      referenceDate: _refDate,
    );

    expect(analysis.status, GoalFeasibilityStatus.comfortable);
    expect(analysis.isFeasible, isTrue);
    expect(analysis.requiredMonthlyCents, 50000); // R$ 500/mês
    expect(analysis.monthlySchedule, hasLength(6));
    expect(analysis.monthlySchedule.last.cumulativeSavedCents, 300000);
  });

  test('Casamento 14/12/2027 R\$ 8.000,00 usa média de contas variáveis não confirmadas', () {
    final leo = _soloProfile(monthlyIncome: 300000); // R$ 3.000/mês
    final analysis = GoalPlanner.analyze(
      targetAmountCents: 800000, // R$ 8.000
      alreadySavedCents: 0,
      mode: GoalDeadlineMode.byDate,
      selectedMonths: 12,
      targetDate: DateTime(2027, 12, 14),
      profile: leo,
      family: _family(minWeekly: 10000), // R$ 400/mês de folga mínima
      members: [_member(leo)],
      bills: const [
        Bill(
          id: 'aluguel',
          name: 'Aluguel',
          category: BillCategory.rent,
          amountCents: 150000, // R$ 1.500
          dueDay: 10,
          assigneeUid: 'leo',
        ),
        // Conta variável ainda sem confirmação em Dez/26: amountCents baixo (R$ 100),
        // mas média real dos últimos 3 meses é R$ 300!
        Bill(
          id: 'luz',
          name: 'Luz',
          category: BillCategory.electricity,
          amountCents: 10000,
          dueDay: 20,
          isVariable: true,
          amountInputDay: 5,
          assigneeUid: 'leo',
          monthlyAmounts: {
            '2026-09': 28000,
            '2026-10': 30000,
            '2026-11': 32000,
          },
        ),
      ],
      boxes: const [],
      cards: const [],
      referenceDate: _refDate,
    );

    // 3.000 - 1.500 - 300 (média Luz) = 1.200 máx / 800 confortável.
    // Precisa de ~667/mês em 12 meses -> confortável!
    expect(analysis.targetMonths, 12);
    expect(analysis.estimatedVariableBillNames, contains('Luz'));
    expect(analysis.avgMaxCapacityCents, 120000);
    expect(analysis.avgComfortableCapacityCents, 80000);
    expect(analysis.status, GoalFeasibilityStatus.comfortable);
    expect(analysis.monthlySchedule.last.cumulativeSavedCents, 800000);
  });

  test('Objetivo inviável no prazo curto retorna alternativas e datas viáveis', () {
    final leo = _soloProfile(monthlyIncome: 250000); // R$ 2.500/mês
    final analysis = GoalPlanner.analyze(
      targetAmountCents: 800000, // R$ 8.000
      alreadySavedCents: 0,
      mode: GoalDeadlineMode.byDate,
      selectedMonths: 6,
      targetDate: DateTime(2027, 6, 14), // Apenas 6 meses
      profile: leo,
      family: _family(minWeekly: 10000), // R$ 400/mês folga mínima
      members: [_member(leo)],
      bills: const [
        Bill(
          id: 'aluguel',
          name: 'Aluguel',
          category: BillCategory.rent,
          amountCents: 150000, // R$ 1.500 -> máx R$ 1.000/mês, conf. R$ 600/mês
          dueDay: 10,
          assigneeUid: 'leo',
        ),
      ],
      boxes: const [],
      cards: const [],
      referenceDate: _refDate,
    );

    expect(analysis.status, GoalFeasibilityStatus.unfeasible);
    expect(analysis.isFeasible, isFalse);
    expect(analysis.maxAchievableInDeadlineCents, 600000); // R$ 6.000 em 6 meses
    expect(analysis.monthlyShortfallCents, greaterThan(0));
    expect(analysis.alternatives, isNotEmpty);
    // Deve sugerir 8 meses (apertado: 8 x 1.000) e 14 meses (confortável: 14 x 600 >= 8.000)
    expect(analysis.alternatives.any((a) => a.months == 8), isTrue);
    expect(
      analysis.alternatives.any(
        (a) => a.months == 14 && a.status == GoalFeasibilityStatus.comfortable,
      ),
      isTrue,
    );
    // Mantém o dia escolhido (14) nas datas sugeridas.
    expect(analysis.alternatives.first.targetDate.day, 14);
  });

  test('Parcela acabando no meio do prazo libera folga para cumprir o objetivo', () {
    final leo = _soloProfile(monthlyIncome: 250000); // R$ 2.500/mês
    final analysis = GoalPlanner.analyze(
      targetAmountCents: 600000, // R$ 6.000 em 6 meses
      alreadySavedCents: 0,
      mode: GoalDeadlineMode.byMonths,
      selectedMonths: 6,
      targetDate: null,
      profile: leo,
      family: _family(minWeekly: 0),
      members: [_member(leo)],
      bills: const [
        Bill(
          id: 'tv',
          name: 'TV 2x',
          category: BillCategory.other,
          amountCents: 100000, // R$ 1.000/mês por apenas 2 meses
          dueDay: 15,
          isInstallment: true,
          totalDebtCents: 200000,
          assigneeUid: 'leo',
        ),
        Bill(
          id: 'aluguel',
          name: 'Aluguel',
          category: BillCategory.rent,
          amountCents: 100000,
          dueDay: 5,
          assigneeUid: 'leo',
        ),
      ],
      boxes: const [],
      cards: const [],
      referenceDate: _refDate,
    );

    // Meses 1-2: sobram R$ 500/mês (total 1.000). Meses 3-6: sobram R$ 1.500/mês (total 6.000).
    // Total no prazo = R$ 7.000 >= R$ 6.000 -> viável!
    expect(analysis.isFeasible, isTrue);
    expect(analysis.monthlySchedule.last.cumulativeSavedCents, 600000);
    expect(analysis.monthlySchedule[0].plannedCents, lessThanOrEqualTo(50000));
  });

  test('Bill serializa goalTargetDate e revisionFor invalida ao mudar data alvo', () {
    const b1 = Bill(
      id: 'casamento',
      name: 'Casamento',
      category: BillCategory.other,
      amountCents: 66700,
      dueDay: 14,
      isGoal: true,
      goalMonths: 12,
      goalTargetDate: '2027-12-14',
      totalDebtCents: 800000,
    );
    final roundTrip = Bill.fromMap('casamento', b1.toWriteMap());
    expect(roundTrip.goalMonths, 12);
    expect(roundTrip.goalTargetDate, '2027-12-14');
    expect(roundTrip.parsedGoalTargetDate, DateTime(2027, 12, 14));

    final b2 = b1.copyWith(goalTargetDate: '2028-06-14');
    final fam = _family();
    final leo = _soloProfile();
    final r1 = PlanSnapshotService.revisionFor(
      family: fam,
      members: [_member(leo)],
      bills: const [b1],
      cards: const [],
    );
    final r2 = PlanSnapshotService.revisionFor(
      family: fam,
      members: [_member(leo)],
      bills: [b2],
      cards: const [],
    );
    expect(r2, isNot(r1));
  });

  test('goalStartDate adia o início do plano e ajusta o prazo até a data alvo', () {
    final leo = _soloProfile(monthlyIncome: 350000); // R$ 3.500/mês
    final analysis = GoalPlanner.analyze(
      targetAmountCents: 800000, // R$ 8.000
      alreadySavedCents: 0,
      mode: GoalDeadlineMode.byDate,
      selectedMonths: 12,
      startDate: DateTime(2027, 3, 1), // Começa só em Março/2027
      targetDate: DateTime(2027, 12, 14), // Casamento em 14/12/2027
      profile: leo,
      family: _family(minWeekly: 10000), // R$ 400/mês folga mínima
      members: [_member(leo)],
      bills: const [
        Bill(
          id: 'aluguel',
          name: 'Aluguel',
          category: BillCategory.rent,
          amountCents: 150000,
          dueDay: 10,
          assigneeUid: 'leo',
        ),
      ],
      boxes: const [],
      cards: const [],
      referenceDate: _refDate, // 29/12/2026
    );

    // De 01/03/2027 até 14/12/2027 = 9 meses!
    expect(analysis.targetMonths, 9);
    expect(analysis.startOffsetMonths, 3); // Jan(1), Fev(2), Mar(3)
    expect(analysis.monthlySchedule.first.year, 2027);
    expect(analysis.monthlySchedule.first.month, 3);
    expect(analysis.monthlySchedule.first.shortLabel, 'Mar/27');
    expect(analysis.isFeasible, isTrue);
    expect(analysis.monthlySchedule.last.cumulativeSavedCents, 800000);
  });

  test('goalStartDate depois da data alvo sinaliza startAfterTarget', () {
    final leo = _soloProfile(monthlyIncome: 350000);
    final analysis = GoalPlanner.analyze(
      targetAmountCents: 300000,
      alreadySavedCents: 0,
      mode: GoalDeadlineMode.byDate,
      selectedMonths: 6,
      startDate: DateTime(2028, 1, 1),
      targetDate: DateTime(2027, 12, 14),
      profile: leo,
      family: _family(),
      members: [_member(leo)],
      bills: const [],
      boxes: const [],
      cards: const [],
      referenceDate: _refDate,
    );

    expect(analysis.startAfterTarget, isTrue);
    expect(analysis.isFeasible, isFalse);
  });

  test('Bill serializa goalStartDate e MonthPlanner só cobra objetivo a partir do mês de início', () {
    const goal = Bill(
      id: 'moto',
      name: 'Moto',
      category: BillCategory.other,
      amountCents: 50000,
      dueDay: 28,
      isGoal: true,
      goalMonths: 6,
      goalStartDate: '2027-02-01',
      totalDebtCents: 300000,
      assigneeUid: 'leo',
    );
    final roundTrip = Bill.fromMap('moto', goal.toWriteMap());
    expect(roundTrip.goalStartDate, '2027-02-01');
    expect(roundTrip.parsedGoalStartDate, DateTime(2027, 2, 1));
    expect(roundTrip.hasGoalStartedFor(2027, 1), isFalse);
    expect(roundTrip.hasGoalStartedFor(2027, 2), isTrue);

    final leo = _soloProfile(monthlyIncome: 300000);
    final fam = _family();
    final r1 = PlanSnapshotService.revisionFor(
      family: fam,
      members: [_member(leo)],
      bills: const [goal],
      cards: const [],
    );
    final r2 = PlanSnapshotService.revisionFor(
      family: fam,
      members: [_member(leo)],
      bills: [goal.copyWith(goalStartDate: '2027-03-01')],
      cards: const [],
    );
    expect(r2, isNot(r1));
  });
}
