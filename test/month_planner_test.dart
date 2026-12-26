import 'package:flutter_test/flutter_test.dart';
import 'package:miudo/models/bill.dart';
import 'package:miudo/models/credit_card.dart';
import 'package:miudo/models/family.dart';
import 'package:miudo/models/saving_box.dart';
import 'package:miudo/models/user_profile.dart';
import 'package:miudo/services/plan_snapshot_service.dart';
import 'package:miudo/utils/currency_utils.dart';
import 'package:miudo/utils/month_planner.dart';
import 'package:miudo/utils/week_calendar.dart';

final DateTime _now = DateTime(2026, 12, 13);

UserProfile _profile(
  String uid, {
  required IncomeFrequency frequency,
  required int income,
}) {
  return UserProfile(
    uid: uid,
    name: uid,
    email: '$uid@miudo.app',
    familyId: 'fam',
    role: 'member',
    inviteCodeUsed: 'ABC234',
    createdAt: _now,
    updatedAt: _now,
    profileCompleted: true,
    incomeFrequency: frequency,
    incomeCents: income,
  );
}

FamilyMember _member(UserProfile p) {
  return FamilyMember(
    uid: p.uid,
    name: p.name,
    email: p.email,
    role: p.role,
    joinedAt: _now,
    incomeFrequency: p.incomeFrequency,
    incomeCents: p.incomeCents,
  );
}

Family _family({int minWeekly = 0, int nextMonthReservePercent = 100}) {
  return Family(
    id: 'fam',
    name: 'Silva',
    ownerId: 'leo',
    inviteCode: 'ABC234',
    memberIds: const ['leo', 'ana'],
    createdAt: _now,
    updatedAt: _now,
    setupCompleted: true,
    minWeeklyFreeCents: minWeekly,
    nextMonthReservePercent: nextMonthReservePercent,
  );
}

void main() {
  test('Renda mensal: abate automático, divisão proporcional e sobra', () {
    final leo = _profile('leo', frequency: IncomeFrequency.monthly, income: 500000);
    final ana = _profile('ana', frequency: IncomeFrequency.monthly, income: 500000);

    final plan = MonthPlanner.build(
      profile: leo,
      family: _family(),
      members: [_member(leo), _member(ana)],
      bills: const [
        // Aluguel pago direto pelo Leo: abatido da renda dele.
        Bill(
          id: 'rent',
          name: 'Aluguel',
          category: BillCategory.rent,
          amountCents: 100000,
          dueDay: 28,
          assigneeUid: 'leo',
          autoDeduct: true,
        ),
        // Aluguel da Ana com abate automático: não pesa no plano do Leo.
        Bill(
          id: 'ana-bill',
          name: 'Faculdade',
          category: BillCategory.other,
          amountCents: 80000,
          dueDay: 5,
          assigneeUid: 'ana',
          autoDeduct: true,
        ),
        // Conta compartilhada: rendas iguais, cada um paga metade.
        Bill(
          id: 'light',
          name: 'Luz',
          category: BillCategory.electricity,
          amountCents: 30000,
          dueDay: 10,
        ),
      ],
      boxes: const [
        SavingBox(
          id: 'emergency',
          name: 'Imprevistos',
          icon: BoxIconKind.shield,
          allocationCents: 50000,
          period: IncomeFrequency.monthly,
        ),
      ],
    );

    expect(plan.isWeekly, isFalse);
    expect(plan.autoDeductedCents, 100000);
    expect(plan.netIncomeCents, 400000);
    // Shared bills/boxes are split proportionally to net income after exclusive bills.
    expect(plan.billsCents, 14634);
    expect(plan.boxesCents, 24390);
    expect(plan.freeMonthlyCents, 360976);
    expect(plan.bills.length, 2);
  });

  test('Regra da semana: 3 dias em Nov + 4 dias em Dez pertence a Dezembro', () {
    // 2022-11-28 (Mon), 29, 30 (3 days in Nov) + Dec 1, 2, 3, 4 (4 days in Dec)
    final owner = WeekCalendar.ownerMonthOf(DateTime(2022, 11, 28));
    expect(owner.year, 2022);
    expect(owner.month, 12);
    final decWeeks = WeekCalendar.weeksOfMonth(2022, 12);
    expect(decWeeks.first.start, DateTime(2022, 11, 28));
    expect(decWeeks.first.end, DateTime(2022, 12, 4));
  });

  test('Renda semanal: parcela antes do vencimento, reserva próx. mês e abate na última semana', () {
    final leo = _profile('leo', frequency: IncomeFrequency.weekly, income: 100000);

    final plan = MonthPlanner.build(
      profile: leo,
      family: _family(minWeekly: 20000),
      members: [_member(leo)],
      referenceDate: DateTime(2026, 12, 1), // Início do mês (Semana 1)
      targetYear: 2026,
      targetMonth: 12,
      bills: const [
        Bill(
          id: 'internet',
          name: 'Internet',
          category: BillCategory.internet,
          amountCents: 40000,
          dueDay: 10,
          assigneeUid: 'leo',
        ),
        Bill(
          id: 'rent',
          name: 'Aluguel',
          category: BillCategory.rent,
          amountCents: 80000,
          dueDay: 5,
          assigneeUid: 'leo',
          autoDeduct: true,
          paidWeek: 4,
        ),
      ],
      boxes: const [
        SavingBox(
          id: 'free',
          name: 'Livre',
          icon: BoxIconKind.savings,
          allocationCents: 5000,
          period: IncomeFrequency.weekly,
        ),
      ],
    );

    expect(plan.isWeekly, isTrue);
    expect(plan.weeks.length, 5); // Dezembro 2026 tem 5 semanas reais (Seg-Dom)

    // Internet (R$ 400, vence dia 10 = Semana 2 que termina em 13/12):
    // Como a Semana 2 termina DEPOIS de 10/12, o dinheiro precisa estar pronto
    // na Semana 1 (que termina em 06/12 < 10/12), evitando juros!
    expect(plan.weeks[0].billsProvisionCents, 40000);
    expect(plan.weeks[1].billsProvisionCents, 0);
    expect(plan.weeks[2].billsProvisionCents, 0);
    // Semanas após o vencimento já reservam para o próximo mês em reais inteiros
    expect(plan.weeks[2].nextMonthReserveCents, greaterThan(0));
    expect(plan.weeks[2].nextMonthReserveCents % 100, 0);

    // Aluguel abatido automaticamente na última semana que começa e termina no mês
    final lastFullWeek = plan.weeks.lastWhere(
      (w) =>
          w.calendarWeek.start.month == plan.month &&
          w.calendarWeek.end.month == plan.month,
    );
    expect(lastFullWeek.autoDeductedCents, 80000);
    expect(lastFullWeek.belowMinimum, isTrue);
    expect(plan.belowMinimum, isTrue);
  });

  test('Conta grande que aperta o mínimo semanal é dividida antes do vencimento em reais inteiros', () {
    final leo = _profile('leo', frequency: IncomeFrequency.weekly, income: 100000);

    final plan = MonthPlanner.build(
      profile: leo,
      family: _family(minWeekly: 40000),
      members: [_member(leo)],
      referenceDate: DateTime(2026, 12, 1), // Início do mês (Semana 1)
      targetYear: 2026,
      targetMonth: 12,
      bills: const [
        Bill(
          id: 'big-bill',
          name: 'Parcela Carro',
          category: BillCategory.other,
          amountCents: 90000, // R$ 900 vence dia 18 (Semana 3)
          dueDay: 18,
          assigneeUid: 'leo',
        ),
      ],
      boxes: const [],
    );

    // Como vence dia 18 (Semana 3 termina em 20/12 > 18/12), precisa estar pronto
    // até a Semana 2 (termina em 13/12 < 18/12): divide entre Semanas 1 e 2 (R$ 450 cada)
    expect(plan.weeks[0].billsProvisionCents, 45000);
    expect(plan.weeks[1].billsProvisionCents, 45000);
    expect(plan.weeks[2].billsProvisionCents, 0);
    expect(plan.weeks[3].billsProvisionCents, 0);
    expect(plan.weeks[0].billsProvisionCents % 100, 0);
  });

  test('Compra parcelada (PS5): saldo restante, divisão pela família e foco apenas na parte do usuário', () {
    final leo = _profile('leo', frequency: IncomeFrequency.monthly, income: 500000);
    final ana = _profile('ana', frequency: IncomeFrequency.monthly, income: 500000);

    const ps5 = Bill(
      id: 'ps5',
      name: 'PS5',
      category: BillCategory.other,
      amountCents: 100000, // R$ 1.000/mês
      dueDay: 30,
      isInstallment: true,
      totalDebtCents: 440000, // R$ 4.400 total
      downPaymentCents: 100000, // R$ 1.000 de entrada
    );

    expect(ps5.remainingDebtCents, 340000); // Faltam R$ 3.400
    expect(ps5.remainingInstallmentsCount, 4); // 3x R$ 1.000 + 1x R$ 400
    expect(ps5.effectiveMonthlyAmountCents, 100000);
    expect(ps5.hasNextMonthInstallment, isTrue);

    final plan = MonthPlanner.build(
      profile: leo,
      family: _family(),
      members: [_member(leo), _member(ana)],
      bills: const [ps5],
      boxes: const [],
    );

    // Dividido entre os dois (rendas iguais): no planejamento do Leo aparece só a parte dele (R$ 500)
    expect(plan.bills.single.shareCents, 50000);
    expect(plan.billsCents, 50000);
  });

  test('Iniciando na Semana 3: semanas passadas ficam zeradas e planejamento começa da Semana 3', () {
    final leo = _profile('leo', frequency: IncomeFrequency.weekly, income: 100000);

    final plan = MonthPlanner.build(
      profile: leo,
      family: _family(minWeekly: 20000),
      members: [_member(leo)],
      referenceDate: DateTime(2026, 12, 14), // Segunda-feira da Semana 3 de Dez/2026
      targetYear: 2026,
      targetMonth: 12,
      bills: const [
        Bill(
          id: 'aluguel',
          name: 'Aluguel',
          category: BillCategory.rent,
          amountCents: 60000,
          dueDay: 28,
          assigneeUid: 'leo',
        ),
      ],
      boxes: const [],
    );

    // Semanas 1 e 2 são passadas e não recebem nenhuma alocação
    expect(plan.weeks[0].isPastWeek, isTrue);
    expect(plan.weeks[1].isPastWeek, isTrue);
    expect(plan.weeks[0].billsProvisionCents, 0);
    expect(plan.weeks[1].billsProvisionCents, 0);
    expect(plan.weeks[2].isPastWeek, isFalse);
    expect(plan.weeks[2].isCurrentWeek, isTrue);
    // Toda a separação ocorre apenas a partir da Semana 3
    final totalFromWeek3 = plan.weeks
        .skip(2)
        .fold<int>(0, (sum, w) => sum + w.billsProvisionCents);
    expect(totalFromWeek3, 60000);
  });

  test('Vencimento 01/01 nunca usa Semana 5 que termina em 03/01 (evita juros)', () {
    final leo = _profile('leo', frequency: IncomeFrequency.weekly, income: 100000);

    final plan = MonthPlanner.build(
      profile: leo,
      family: _family(minWeekly: 20000),
      members: [_member(leo)],
      referenceDate: DateTime(2026, 12, 14), // Semana 3 de Dez/2026
      targetYear: 2026,
      targetMonth: 12,
      bills: const [
        Bill(
          id: 'net',
          name: 'Internet',
          category: BillCategory.internet,
          amountCents: 15000,
          dueDay: 1, // Próximo vencimento: 01/01/2027 (antes do fim da Semana 5 em 03/01!)
          assigneeUid: 'leo',
          paidMonths: ['2026-12'], // Dezembro já pago, foco em 01/01
        ),
      ],
      boxes: const [],
    );

    // Semana 5 termina em 03/01/2027 (> 01/01/2027) -> NÃO pode receber reserva para 01/01!
    expect(plan.weeks[4].nextMonthReserveCents, 0);
    // Semanas 3 (termina 20/12) e 4 (termina 27/12) guardam antes de 01/01!
    expect(
      plan.weeks[2].nextMonthReserveCents + plan.weeks[3].nextMonthReserveCents,
      15000,
    );
  });

  test('Projeção futura acumula objetivo mês a mês e para quando quita', () {
    final leo = _profile(
      'leo',
      frequency: IncomeFrequency.weekly,
      income: 100000, // R$ 1.000/semana
    );

    const goal = Bill(
      id: 'goal_tv',
      name: 'TV Nova',
      category: BillCategory.other,
      amountCents: 60000, // R$ 600/mês
      dueDay: 28,
      assigneeUid: 'leo',
      isGoal: true,
      goalMonths: 2,
      totalDebtCents: 120000, // R$ 1.200 total -> 2 meses (Dez + Jan)
    );

    // Mês 1 (Dez/2026): junta R$ 600
    final dec = MonthPlanner.build(
      profile: leo,
      family: _family(minWeekly: 20000),
      members: [_member(leo)],
      referenceDate: DateTime(2026, 12, 14), // Semana 3
      targetYear: 2026,
      targetMonth: 12,
      bills: const [goal],
      boxes: const [],
    );
    final decGoalAdded = dec.weeks
        .expand((w) => w.separations)
        .where((s) => s.billId == 'goal_tv' && !s.isNextMonthReserve)
        .fold<int>(0, (sum, s) => sum + s.amountCents);
    expect(decGoalAdded, 60000);

    // Mês 2 (Jan/2027): começa com R$ 600 projetados de Dez, junta mais R$ 600 e atinge R$ 1.200!
    final jan = MonthPlanner.build(
      profile: leo,
      family: _family(minWeekly: 20000),
      members: [_member(leo)],
      referenceDate: DateTime(2026, 12, 14),
      targetYear: 2027,
      targetMonth: 1,
      bills: const [goal],
      boxes: const [],
    );
    final janGoalSeps = jan.weeks
        .expand((w) => w.separations)
        .where((s) => s.billId == 'goal_tv' && !s.isNextMonthReserve)
        .toList();
    expect(janGoalSeps.isNotEmpty, isTrue);
    expect(janGoalSeps.last.totalProgressAfterCents, 120000);

    // Mês 3 (Fev/2027): objetivo já quitado -> 0 reais para separar!
    final feb = MonthPlanner.build(
      profile: leo,
      family: _family(minWeekly: 20000),
      members: [_member(leo)],
      referenceDate: DateTime(2026, 12, 14),
      targetYear: 2027,
      targetMonth: 2,
      bills: const [goal],
      boxes: const [],
    );
    final febGoalAdded = feb.weeks
        .expand((w) => w.separations)
        .where((s) => s.billId == 'goal_tv' && !s.isNextMonthReserve)
        .fold<int>(0, (sum, s) => sum + s.amountCents);
    expect(febGoalAdded, 0);
  });

  test('Família com 2 membros + caixinha com saldo R\$ 385 soma exatos R\$ 1.000 no PS5', () {
    final leo = _profile('leo', frequency: IncomeFrequency.weekly, income: 60000);
    final esposa = _profile('esposa', frequency: IncomeFrequency.weekly, income: 50000);
    final members = [_member(leo), _member(esposa)];

    const ps5 = Bill(
      id: 'ps5',
      name: 'PS5',
      category: BillCategory.other,
      amountCents: 100000, // R$ 1.000/mês
      dueDay: 30,
      assigneeUid: '', // compartilhada pela família
      isInstallment: true,
      totalDebtCents: 440000,
      downPaymentCents: 100000,
    );
    const ps5Box = SavingBox(
      id: 'bill_ps5',
      name: 'PS5',
      icon: BoxIconKind.savings,
      allocationCents: 100000,
      period: IncomeFrequency.monthly,
      balanceCents: 38500, // R$ 385 já guardados na caixinha da família
      billId: 'ps5',
    );

    final leoPlan = MonthPlanner.build(
      profile: leo,
      family: _family(minWeekly: 20000),
      members: members,
      referenceDate: DateTime(2026, 12, 15),
      targetYear: 2026,
      targetMonth: 12,
      bills: const [ps5],
      boxes: const [ps5Box],
    );
    final esposaPlan = MonthPlanner.build(
      profile: esposa,
      family: _family(minWeekly: 20000),
      members: members,
      referenceDate: DateTime(2026, 12, 15),
      targetYear: 2026,
      targetMonth: 12,
      bills: const [ps5],
      boxes: const [ps5Box],
    );

    final leoAdded = leoPlan.weeks
        .expand((w) => w.separations)
        .where((s) => s.billId == 'ps5' && !s.isNextMonthReserve)
        .fold<int>(0, (sum, s) => sum + s.amountCents);
    final esposaAdded = esposaPlan.weeks
        .expand((w) => w.separations)
        .where((s) => s.billId == 'ps5' && !s.isNextMonthReserve)
        .fold<int>(0, (sum, s) => sum + s.amountCents);

    // 385 (já na caixinha) + parte do Leo + parte da Esposa = R$ 1.000,00 (tolerância de 1 centavo de arredondamento)
    expect((38500 + leoAdded + esposaAdded - 100000).abs() <= 1, isTrue);
  });

  test('Métricas financeiras do MonthPlan: saúde, comprometimento, poupança e diário', () {
    final leo = _profile('leo', frequency: IncomeFrequency.monthly, income: 500000);
    final plan = MonthPlanner.build(
      profile: leo,
      family: _family(minWeekly: 20000),
      members: [_member(leo)],
      referenceDate: _now,
      targetYear: 2026,
      targetMonth: 12,
      bills: const [
        Bill(
          id: 'b1',
          name: 'Internet',
          category: BillCategory.internet,
          amountCents: 10000,
          dueDay: 10,
          paidMonths: ['2026-12'],
        ),
        Bill(
          id: 'b2',
          name: 'Luz',
          category: BillCategory.electricity,
          amountCents: 20000,
          dueDay: 20,
        ),
      ],
      boxes: const [
        SavingBox(
          id: 'box1',
          name: 'Reserva',
          icon: BoxIconKind.shield,
          allocationCents: 50000,
          period: IncomeFrequency.monthly,
        ),
      ],
    );

    expect(plan.paidBillsCount, 1);
    expect(plan.pendingBillsCount, 1);
    expect(plan.upcomingPendingBills.single.bill.id, 'b2');
    expect(plan.committedCents, 70000); // 200 luz + 500 reserva
    expect(plan.commitmentRatio, closeTo(0.14, 0.001));
    expect(plan.savingsRate, closeTo(0.10, 0.001));
    expect(plan.dailyFreeCents, (430000) ~/ 31);
    expect(plan.healthStatus, PlanHealthStatus.healthy);
  });

  test('PlanSnapshotService.decodePlan trata cartão pago, semanas passadas e boxAmounts ausente', () {
    final leo = _profile('leo', frequency: IncomeFrequency.weekly, income: 100000);
    final fam = _family(minWeekly: 30000);
    const card = CreditCard(
      id: 'c1',
      name: 'Nubank',
      limitCents: 200000,
      closingDay: 20,
      dueDay: 28,
      currentInvoiceCents: 40000,
    );

    final rawPlans = PlanSnapshotService.buildPlansInMemory(
      family: fam,
      members: [_member(leo)],
      bills: const [],
      boxes: const [],
      cards: const [card],
      year: 2026,
      month: 12,
      referenceDate: DateTime(2026, 12, 16),
    );
    final leoRaw = Map<String, dynamic>.from(rawPlans['leo'] as Map);
    final weeks = (leoRaw['weeks'] as List)
        .map((w) => Map<String, dynamic>.from(w as Map)..remove('boxAmounts'))
        .toList();
    leoRaw['weeks'] = weeks;

    final paidCard = card.copyWith(paidMonths: const ['2026-12']);
    final decoded = PlanSnapshotService.decodePlan(
      raw: leoRaw,
      year: 2026,
      month: 12,
      bills: const [],
      boxes: const [],
      cards: [paidCard],
      profile: leo,
    );

    for (final w in decoded.weeks) {
      if (w.isPastWeek) {
        expect(w.belowMinimum, isFalse);
      }
      expect(w.boxAmountsById, isEmpty);
      expect(
        w.separations.where((s) => s.billId == paidCard.linkedBoxId && !s.isNextMonthReserve),
        isEmpty,
      );
    }
  });

  test('Helpers de modelo e moeda: CreditCard, SavingBox, CurrencyUtils e copyWith', () {
    const card = CreditCard(
      id: 'c2',
      name: 'Inter',
      limitCents: 100000,
      currentInvoiceCents: 75000,
    );
    expect(card.availableLimitCents, 25000);
    expect(card.limitUtilization, closeTo(0.75, 0.001));
    expect(card.isOverLimit, isFalse);
    expect(card.copyWith(currentInvoiceCents: 120000).isOverLimit, isTrue);

    const box = SavingBox(
      id: 'b1',
      name: 'Viagem',
      icon: BoxIconKind.beach,
      allocationCents: 30000,
      period: IncomeFrequency.monthly,
      balanceCents: 25000,
      goalCents: 100000,
    );
    expect(box.remainingToGoalCents, 75000);
    expect(box.estimatedPeriodsToGoal, 3);
    expect(box.copyWith(balanceCents: 100000).estimatedPeriodsToGoal, 0);

    expect(CurrencyUtils.formatCompactCents(45000), 'R\$ 450');
    expect(CurrencyUtils.formatCompactCents(125000), 'R\$ 1,3k');
    expect(CurrencyUtils.formatCompactCents(200000), 'R\$ 2k');
    expect(CurrencyUtils.ratioOf(50, 0), 0.0);
    expect(FamilyMember.initialsOfName('Ana Maria Souza'), 'AS');
  });
}
