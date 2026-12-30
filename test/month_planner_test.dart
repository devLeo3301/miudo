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

  test('Internet vencendo dia 01/01 (paga em Dez, pendente em Jan) aparece na Semana 4/5 e em Jan', () {
    // Renda apertada vs minWeekly (R$ 500 renda / R$ 500 mínimo -> folga zero)
    final ana = _profile('u1', frequency: IncomeFrequency.weekly, income: 50000);
    final family = _family(minWeekly: 50000);
    const bills = [
      Bill(
        id: 'internet_jan',
        name: 'Internet',
        category: BillCategory.internet,
        amountCents: 12000,
        dueDay: 1,
        assigneeUid: 'u1',
        paidMonths: ['2026-12'],
      ),
    ];

    // Dezembro/2026 visto em 26/12/2026 (Semana 4: 21/12–27/12; Semana 5: 28/12–03/01)
    final dec = MonthPlanner.build(
      profile: ana,
      family: family,
      members: [_member(ana)],
      bills: bills,
      boxes: const [],
      referenceDate: DateTime(2026, 12, 26),
      targetYear: 2026,
      targetMonth: 12,
    );

    // 1. Semana 4 pede a separação da Internet para não esquecer 01/01.
    final decW4Internet = dec.weeks[3].separations
        .where((s) => s.billId == 'internet_jan' && s.isNextMonthReserve)
        .fold<int>(0, (sum, s) => sum + s.amountCents);
    expect(decW4Internet, 12000);

    // 2. Semana 5 continua sem reservar depois do vencimento (03/01 > 01/01).
    expect(dec.weeks[4].nextMonthReserveCents, 0);

    // 3. Semana 4 exibe a Internet de Janeiro para pagar ANTES do vencimento (01/01)!
    expect(
      dec.weeks[3].billsDue.any(
        (b) => b.bill.id == 'internet_jan' && !b.isPaidThisMonth,
      ),
      isTrue,
    );

    // 4. Janeiro/2027 com a conta ainda pendente também mantém a separação na Semana 1.
    final jan = MonthPlanner.build(
      profile: ana,
      family: family,
      members: [_member(ana)],
      bills: bills,
      boxes: const [],
      referenceDate: DateTime(2027, 1, 2),
      targetYear: 2027,
      targetMonth: 1,
    );
    final janW1Internet = jan.weeks.first.separations
        .where((s) => s.billId == 'internet_jan' && !s.isNextMonthReserve)
        .fold<int>(0, (sum, s) => sum + s.amountCents);
    expect(janW1Internet, 12000);
  });

  test('Cartão com assinatura R\$ 86,99 e compra à vista: reserva do próx. mês guarda só a assinatura', () {
    final leo = _profile('leo', frequency: IncomeFrequency.weekly, income: 60000);
    const card = CreditCard(
      id: 'card_leo',
      name: 'Leonardo',
      closingDay: 8,
      dueDay: 15,
      currentInvoiceCents: 0,
      subscriptions: [
        CardSubscription(name: 'Assinaturas', amountCents: 8699, billingDay: 5),
      ],
      purchases: [
        CardPurchase(
          name: 'Compra à vista no crédito',
          totalAmountCents: 31763,
          installments: 1,
          purchaseDay: 2,
        ),
      ],
      assigneeUid: 'leo',
    );

    expect(card.recurringNextMonthCents, 8699);

    final jan = MonthPlanner.build(
      profile: leo,
      family: _family(minWeekly: 10000),
      members: [_member(leo)],
      bills: const [],
      boxes: const [],
      cards: const [card],
      referenceDate: DateTime(2027, 1, 5),
      targetYear: 2027,
      targetMonth: 1,
    );

    // Pagar em janeiro: fatura cheia R$ 404,62 (86,99 + 317,63)
    final janCard = jan.bills.firstWhere((b) => b.bill.id == card.linkedBoxId);
    expect(janCard.shareCents, 40462);

    // Reserva para fevereiro (Próx. mês): apenas a assinatura R$ 86,99 (arredondada em reais inteiros = R$ 87)!
    final nextReserve = jan.weeks
        .expand((w) => w.separations)
        .where((s) => s.billId == card.linkedBoxId && s.isNextMonthReserve)
        .fold<int>(0, (sum, s) => sum + s.amountCents);
    expect(nextReserve, lessThanOrEqualTo(8700));
    expect(nextReserve, greaterThan(0));

    // Projeção de fevereiro: também só cobra os R$ 86,99 da assinatura!
    final feb = MonthPlanner.build(
      profile: leo,
      family: _family(minWeekly: 10000),
      members: [_member(leo)],
      bills: const [],
      boxes: const [],
      cards: const [card],
      referenceDate: DateTime(2027, 1, 5),
      targetYear: 2027,
      targetMonth: 2,
    );
    final febCard = feb.bills.firstWhere((b) => b.bill.id == card.linkedBoxId);
    expect(febCard.shareCents, 8699);
  });

  test('Reserva do próximo mês por conta sobrescreve o padrão da família', () {
    final ana = _profile(
      'ana',
      frequency: IncomeFrequency.weekly,
      income: 100000,
    );
    final family = _family(minWeekly: 0, nextMonthReservePercent: 100);
    final bills = [
      const Bill(
        id: 'sem_reserva',
        name: 'Água',
        category: BillCategory.water,
        amountCents: 10000,
        dueDay: 10,
        assigneeUid: 'ana',
        nextMonthReservePercent: 0,
      ),
      const Bill(
        id: 'meia_reserva',
        name: 'Luz',
        category: BillCategory.electricity,
        amountCents: 20000,
        dueDay: 10,
        assigneeUid: 'ana',
        nextMonthReservePercent: 50,
      ),
    ];

    final plan = MonthPlanner.build(
      profile: ana,
      family: family,
      members: [_member(ana)],
      bills: bills,
      boxes: const [],
      referenceDate: DateTime(2027, 1, 5),
      targetYear: 2027,
      targetMonth: 1,
    );

    final waterReserve = plan.weeks
        .expand((w) => w.separations)
        .where((s) => s.billId == 'sem_reserva' && s.isNextMonthReserve)
        .fold<int>(0, (sum, s) => sum + s.amountCents);
    final powerReserve = plan.weeks
        .expand((w) => w.separations)
        .where((s) => s.billId == 'meia_reserva' && s.isNextMonthReserve)
        .fold<int>(0, (sum, s) => sum + s.amountCents);

    expect(waterReserve, 0);
    expect(powerReserve, 10000);
  });

  test('revisionFor ignora pagamento pelo Plano, mas invalida ao editar conta ou pagar por Contas', () {
    final ana = _profile(
      'ana',
      frequency: IncomeFrequency.weekly,
      income: 100000,
    );
    final family = _family();
    const baseBill = Bill(
      id: 'b1',
      name: 'Internet',
      category: BillCategory.internet,
      amountCents: 10000,
      dueDay: 10,
      assigneeUid: 'ana',
      nextMonthReservePercent: 100,
    );

    final rBase = PlanSnapshotService.revisionFor(
      family: family,
      cards: const [],
      members: [_member(ana)],
      bills: const [baseBill],
    );

    // Pagar pelo Plano (altera apenas paidMonths/paidInstallmentsCents) NÃO invalida.
    final rPaidInPlan = PlanSnapshotService.revisionFor(
      family: family,
      cards: const [],
      members: [_member(ana)],
      bills: [
        baseBill.copyWith(
          paidMonths: const ['2027-01'],
          paidInstallmentsCents: 10000,
        ),
      ],
    );
    expect(rPaidInPlan, rBase);

    // Alterar configuração da conta (ex.: valor ou %) INVALIDA.
    final rEdited = PlanSnapshotService.revisionFor(
      family: family,
      cards: const [],
      members: [_member(ana)],
      bills: [baseBill.copyWith(nextMonthReservePercent: 50)],
    );
    expect(rEdited, isNot(rBase));

    // Pagar antecipado pela aba Contas (incrementa replanVersion) INVALIDA.
    final rPaidEarly = PlanSnapshotService.revisionFor(
      family: family,
      cards: const [],
      members: [_member(ana)],
      bills: [
        baseBill.copyWith(
          paidMonths: const ['2027-01'],
          replanVersion: 1,
        ),
      ],
    );
    expect(rPaidEarly, isNot(rBase));
  });

  test('BillBoxAllocation: saldo de Dezembro só conta em Janeiro se Dezembro estiver pago', () {
    final decRef = DateTime(2026, 12, 28);

    // Internet (R$ 81,99): Dezembro PAGO -> em Dez já é próx. mês; em Jan conta R$ 81,99.
    final internetDec = BillBoxAllocation.compute(
      rawBoxBalanceCents: 8199,
      isPaidThisMonth: true,
      isPreviousMonthPaid: true,
      year: 2026,
      month: 12,
      referenceDate: decRef,
    );
    expect(internetDec.countedForMonthCents, 0);
    expect(internetDec.reservedForNextMonthCents, 8199);

    final internetJan = BillBoxAllocation.compute(
      rawBoxBalanceCents: 8199,
      isPaidThisMonth: false,
      isPreviousMonthPaid: true,
      year: 2027,
      month: 1,
      referenceDate: decRef,
    );
    expect(internetJan.isWaitingPreviousPayment, isFalse);
    expect(internetJan.countedForMonthCents, 8199);
    expect(internetJan.heldForPreviousMonthCents, 0);

    // Luz (R$ 34,00): Dezembro NÃO pago -> em Dez é deste mês; em Jan conta R$ 0 (preso em Dez).
    final lightDec = BillBoxAllocation.compute(
      rawBoxBalanceCents: 3400,
      isPaidThisMonth: false,
      isPreviousMonthPaid: true,
      year: 2026,
      month: 12,
      referenceDate: decRef,
    );
    expect(lightDec.countedForMonthCents, 3400);
    expect(lightDec.reservedForNextMonthCents, 0);

    final lightJan = BillBoxAllocation.compute(
      rawBoxBalanceCents: 3400,
      isPaidThisMonth: false,
      isPreviousMonthPaid: false,
      year: 2027,
      month: 1,
      referenceDate: decRef,
    );
    expect(lightJan.isWaitingPreviousPayment, isTrue);
    expect(lightJan.countedForMonthCents, 0);
    expect(lightJan.heldForPreviousMonthCents, 3400);
  });

  test('Conta compartilhada 50/50: caixinha e reserva aparecem em valor completo da família', () {
    final leo = _profile('leo', frequency: IncomeFrequency.weekly, income: 60000);
    final ana = _profile('ana', frequency: IncomeFrequency.weekly, income: 60000);
    final family = _family(minWeekly: 0, nextMonthReservePercent: 100);
    const bills = [
      Bill(
        id: 'net',
        name: 'Internet',
        category: BillCategory.internet,
        amountCents: 10000, // R$ 100,00 total (R$ 50,00 cada)
        dueDay: 10,
        paidMonths: ['2026-12'],
        nextMonthReservePercent: 100,
      ),
    ];
    const boxes = [
      SavingBox(
        id: 'bill_net',
        name: 'Internet',
        icon: BoxIconKind.savings,
        allocationCents: 10000,
        period: IncomeFrequency.monthly,
        balanceCents: 8199, // R$ 81,99 na caixinha COMPLETA da família
        billId: 'net',
      ),
    ];

    final leoPlan = MonthPlanner.build(
      profile: leo,
      family: family,
      members: [_member(leo), _member(ana)],
      bills: bills,
      boxes: boxes,
      referenceDate: DateTime(2026, 12, 15),
      targetYear: 2026,
      targetMonth: 12,
    );

    final netPlanned = leoPlan.bills.single;
    // Separação individual continua 50/50 (R$ 50,00).
    expect(netPlanned.shareCents, 5000);
    // Caixinha exibida é SEMPRE 100% (R$ 81,99), nunca R$ 41,00.
    expect(netPlanned.effectiveFullBoxBalanceCents, 8199);

    final nextSeps = leoPlan.weeks
        .expand((w) => w.separations)
        .where((s) => s.billId == 'net' && s.isNextMonthReserve)
        .toList();
    expect(nextSeps, isNotEmpty);
    expect(nextSeps.first.currentBoxBalanceCents, 8199);
    expect(nextSeps.last.expectedBoxBalanceCents, 10000);

    // Snapshot decode também preserva o valor completo real da caixinha!
    final encoded = PlanSnapshotService.buildPlansInMemory(
      family: family,
      members: [_member(leo), _member(ana)],
      bills: bills,
      boxes: boxes,
      cards: const [],
      year: 2026,
      month: 12,
      referenceDate: DateTime(2026, 12, 15),
    );
    final decoded = PlanSnapshotService.decodePlan(
      raw: Map<String, dynamic>.from(encoded['leo'] as Map),
      year: 2026,
      month: 12,
      bills: bills,
      boxes: boxes,
      cards: const [],
      profile: leo,
    );
    expect(decoded.bills.single.effectiveFullBoxBalanceCents, 8199);
    final decodedNext = decoded.weeks
        .expand((w) => w.separations)
        .where((s) => s.billId == 'net' && s.isNextMonthReserve)
        .toList();
    expect(decodedNext, isNotEmpty);
    expect(decodedNext.first.currentBoxBalanceCents, 8199);
  });

  test('Cartão fecha dia 9 e vence dia 15: compras de Dez entram em Jan e não repetem em Fev+', () {
    final leo = _profile(
      'leo',
      frequency: IncomeFrequency.weekly,
      income: 100000,
    );
    final family = _family(minWeekly: 0, nextMonthReservePercent: 100);
    const card = CreditCard(
      id: 'card_leo',
      name: 'Nubank',
      closingDay: 9,
      dueDay: 15,
      assigneeUid: 'leo',
      paidMonths: ['2026-12'],
      subscriptions: [
        CardSubscription(name: 'Netflix', amountCents: 5000, billingDay: 5),
        CardSubscription(name: 'Spotify', amountCents: 2000, billingDay: 12),
      ],
      purchases: [
        // Pós-fechamento (dez): cai em Jan/27 (fecha 09/01, vence 15/01)
        CardPurchase(
          name: 'Mercado Dez',
          totalAmountCents: 30000,
          installments: 1,
          purchaseDay: 20,
        ),
        CardPurchase(
          name: 'Tênis 3x',
          totalAmountCents: 30000,
          installments: 3,
          currentInstallment: 1,
          purchaseDay: 18,
        ),
        // Pré-fechamento (dez): já pertencia à fatura de Dez/26
        CardPurchase(
          name: 'Padaria Dez',
          totalAmountCents: 5000,
          installments: 1,
          purchaseDay: 5,
        ),
        CardPurchase(
          name: 'Celular 2x',
          totalAmountCents: 40000,
          installments: 2,
          currentInstallment: 1,
          purchaseDay: 4,
        ),
      ],
    );

    final ref = DateTime(2026, 12, 28); // Após fechamento dia 9

    final jan = MonthPlanner.build(
      profile: leo,
      family: family,
      members: [_member(leo)],
      bills: const [],
      boxes: const [],
      cards: const [card],
      referenceDate: ref,
      targetYear: 2027,
      targetMonth: 1,
    );
    final janCard = jan.bills.firstWhere((b) => b.bill.id == card.linkedBoxId);
    // Jan/27: 50 (Netflix) + 20 (Spotify) + 300 (Mercado) + 100 (Tênis 1/3) + 200 (Celular 2/2)
    expect(janCard.shareCents, 67000);
    // Reserva em Jan para Fev: apenas 50 + 20 + 100 (Tênis 2/3)
    expect(janCard.effectiveNextMonthShareCents, 17000);

    final feb = MonthPlanner.build(
      profile: leo,
      family: family,
      members: [_member(leo)],
      bills: const [],
      boxes: const [],
      cards: const [card],
      referenceDate: ref,
      targetYear: 2027,
      targetMonth: 2,
    );
    final febCard = feb.bills.firstWhere((b) => b.bill.id == card.linkedBoxId);
    expect(febCard.shareCents, 17000);

    final mar = MonthPlanner.build(
      profile: leo,
      family: family,
      members: [_member(leo)],
      bills: const [],
      boxes: const [],
      cards: const [card],
      referenceDate: ref,
      targetYear: 2027,
      targetMonth: 3,
    );
    final marCard = mar.bills.firstWhere((b) => b.bill.id == card.linkedBoxId);
    expect(marCard.shareCents, 17000);

    final apr = MonthPlanner.build(
      profile: leo,
      family: family,
      members: [_member(leo)],
      bills: const [],
      boxes: const [],
      cards: const [card],
      referenceDate: ref,
      targetYear: 2027,
      targetMonth: 4,
    );
    final aprCard = apr.bills.firstWhere((b) => b.bill.id == card.linkedBoxId);
    expect(aprCard.shareCents, 7000); // Só assinaturas!

    // Projeção direta usada na aba Cartões também segue a mesma regra:
    expect(
      card
          .projectForMonthOffset(1, todayDay: 28, currentMonthPaid: true)
          .totalMonthlyDueCents,
      67000,
    );
    expect(
      card
          .projectForMonthOffset(2, todayDay: 28, currentMonthPaid: true)
          .totalMonthlyDueCents,
      17000,
    );
    expect(
      card
          .projectForMonthOffset(3, todayDay: 28, currentMonthPaid: true)
          .totalMonthlyDueCents,
      17000,
    );
    expect(
      card
          .projectForMonthOffset(4, todayDay: 28, currentMonthPaid: true)
          .totalMonthlyDueCents,
      7000,
    );
  });

  test('Cartão vencendo dia 15/01 (sexta) com pagamento toda sexta separa na Semana 1 (antes do vencimento)', () {
    final leo = UserProfile(
      uid: 'leo',
      name: 'Leo',
      email: 'leo@miudo.app',
      familyId: 'fam',
      role: 'owner',
      inviteCodeUsed: 'ABC234',
      createdAt: _now,
      updatedAt: _now,
      profileCompleted: true,
      incomeFrequency: IncomeFrequency.weekly,
      incomeCents: 100000,
      paydayOfWeek: 5, // Sexta-feira (em Jan/27 cai em 08/01 e 15/01)
    );
    const card = CreditCard(
      id: 'card_due15',
      name: 'Nubank',
      closingDay: 9,
      dueDay: 15,
      assigneeUid: 'leo',
      currentInvoiceCents: 40000,
    );

    final jan = MonthPlanner.build(
      profile: leo,
      family: _family(minWeekly: 0, nextMonthReservePercent: 0),
      members: [_member(leo)],
      bills: const [],
      boxes: const [],
      cards: const [card],
      referenceDate: DateTime(2027, 1, 4), // Semana 1 de Jan/27 (04/01–10/01)
      targetYear: 2027,
      targetMonth: 1,
    );

    final w1Card = jan.weeks[0].separations
        .where((s) => s.billId == card.linkedBoxId && !s.isNextMonthReserve)
        .fold<int>(0, (sum, s) => sum + s.amountCents);
    final w2Card = jan.weeks[1].separations
        .where((s) => s.billId == card.linkedBoxId && !s.isNextMonthReserve)
        .fold<int>(0, (sum, s) => sum + s.amountCents);

    expect(w1Card, 40000);
    expect(w2Card, 0);
  });

  test('revisionFor invalida snapshot quando purchaseDay ou parcelas do cartão mudam', () {
    final leo = _profile('leo', frequency: IncomeFrequency.weekly, income: 100000);
    final fam = _family();
    const c1 = CreditCard(
      id: 'c1',
      name: 'Card',
      closingDay: 9,
      dueDay: 15,
      purchases: [
        CardPurchase(
          name: 'Compra',
          totalAmountCents: 30000,
          installments: 1,
          purchaseDay: 5,
        ),
      ],
    );
    const c2 = CreditCard(
      id: 'c1',
      name: 'Card',
      closingDay: 9,
      dueDay: 15,
      purchases: [
        CardPurchase(
          name: 'Compra',
          totalAmountCents: 30000,
          installments: 1,
          purchaseDay: 20,
        ),
      ],
    );
    final r1 = PlanSnapshotService.revisionFor(
      family: fam,
      cards: const [c1],
      members: [_member(leo)],
    );
    final r2 = PlanSnapshotService.revisionFor(
      family: fam,
      cards: const [c2],
      members: [_member(leo)],
    );
    expect(r2, isNot(r1));
  });

  test('Conta de luz dia 21 em Janeiro aparece para pagamento antes do vencimento com data 21/01', () {
    final leo = _profile(
      'leo',
      frequency: IncomeFrequency.weekly,
      income: 80000,
    );
    final family = _family(minWeekly: 20000, nextMonthReservePercent: 0);
    const bills = [
      Bill(
        id: 'luz',
        name: 'Luz',
        category: BillCategory.electricity,
        amountCents: 15000,
        dueDay: 21,
        paidMonths: [],
      ),
    ];
    const boxes = [
      SavingBox(
        id: 'bill_luz',
        name: 'Luz',
        icon: BoxIconKind.savings,
        allocationCents: 15000,
        period: IncomeFrequency.monthly,
        balanceCents: 3400, // R$ 34,00 guardados ainda de Dez
        billId: 'luz',
      ),
    ];

    final janPlan = MonthPlanner.build(
      profile: leo,
      family: family,
      members: [_member(leo)],
      bills: bills,
      boxes: boxes,
      referenceDate: DateTime(2026, 12, 29),
      targetYear: 2027,
      targetMonth: 1,
    );

    final dueWeeks = janPlan.weeks
        .where((w) => w.billsDue.any((d) => d.bill.id == 'luz'))
        .toList();
    expect(dueWeeks, hasLength(1));
    final dueWeek = dueWeeks.single;
    final dueItem = dueWeek.billsDue.singleWhere((d) => d.bill.id == 'luz');
    expect(dueItem.isPaidThisMonth, isFalse);
    expect(dueItem.dueYear, 2027);
    expect(dueItem.dueMonth, 1);
    expect(dueItem.dueDateLabel(1), '21/01');
    // Deve estar agendada estritamente antes de 21/01/2027.
    expect(dueWeek.calendarWeek.end.isBefore(DateTime(2027, 1, 21)), isTrue);
  });

  test('Pagamento ocorre na semana em que a caixinha completa e reserva do próximo mês começa logo depois', () {
    final leo = _profile(
      'leo',
      frequency: IncomeFrequency.weekly,
      income: 70000, // R$ 700/semana
    );
    final family = _family(minWeekly: 20000, nextMonthReservePercent: 100);
    const bills = [
      Bill(
        id: 'internet',
        name: 'Internet',
        category: BillCategory.internet,
        amountCents: 60000, // R$ 600 vence dia 25
        dueDay: 25,
        assigneeUid: 'leo',
      ),
    ];
    const boxes = [
      SavingBox(
        id: 'bill_internet',
        name: 'Internet',
        icon: BoxIconKind.savings,
        allocationCents: 60000,
        period: IncomeFrequency.monthly,
        balanceCents: 60000, // Já está 100% completa na Semana 1!
        billId: 'internet',
      ),
    ];

    final plan = MonthPlanner.build(
      profile: leo,
      family: family,
      members: [_member(leo)],
      bills: bills,
      boxes: boxes,
      referenceDate: DateTime(2026, 12, 1), // Semana 1 de Dez/26
      targetYear: 2026,
      targetMonth: 12,
    );

    // Caixinha completa na Semana 1 -> pagamento agendado na Semana 1.
    expect(plan.weeks[0].billsDue.any((d) => d.bill.id == 'internet'), isTrue);
    expect(plan.weeks[0].nextMonthReserveCents, 0);
    // Reserva do próximo mês começa logo na semana seguinte (Semana 2), sem esperar o dia 25!
    expect(plan.weeks[1].nextMonthReserveCents, greaterThan(0));
  });

  test('Conta que completa na Semana 2 agenda pagamento na Semana 2 e reserva próx. mês a partir da Semana 3', () {
    final leo = _profile(
      'leo',
      frequency: IncomeFrequency.weekly,
      income: 70000, // R$ 700/semana
    );
    final family = _family(minWeekly: 25000, nextMonthReservePercent: 100);
    const bills = [
      Bill(
        id: 'curso',
        name: 'Curso',
        category: BillCategory.other,
        amountCents: 60000, // R$ 600 vence dia 28 (Semana 5 em Dez/26)
        dueDay: 28,
        assigneeUid: 'leo',
      ),
    ];

    final plan = MonthPlanner.build(
      profile: leo,
      family: family,
      members: [_member(leo)],
      bills: bills,
      boxes: const [],
      referenceDate: DateTime(2026, 12, 1),
      targetYear: 2026,
      targetMonth: 12,
      // Força preenchimento equilibrado entre as semanas antes do vencimento
      spreadEvenly: true,
    );

    final sepWeeks = [
      for (var i = 0; i < plan.weeks.length; i++)
        if (plan.weeks[i].separations.any(
          (s) => s.billId == 'curso' && !s.isNextMonthReserve,
        ))
          i,
    ];
    expect(sepWeeks, isNotEmpty);
    final completionWeek = sepWeeks.last;
    final payWeekIdx = plan.weeks.indexWhere(
      (w) => w.billsDue.any((d) => d.bill.id == 'curso'),
    );
    expect(payWeekIdx, completionWeek);
    // Nenhuma reserva do próximo mês acontece antes ou na mesma semana do pagamento.
    for (var w = 0; w <= payWeekIdx; w++) {
      expect(
        plan.weeks[w].separations.where(
          (s) => s.billId == 'curso' && s.isNextMonthReserve,
        ),
        isEmpty,
      );
    }
    // Logo após a semana do pagamento (payWeekIdx + 1), a reserva pode começar.
    expect(
      plan.weeks
          .skip(payWeekIdx + 1)
          .any(
            (w) => w.separations.any(
              (s) => s.billId == 'curso' && s.isNextMonthReserve,
            ),
          ),
      isTrue,
    );
  });

  test('Objetivo com goalStartDate futuro não aparece antes do mês de início e entra no mês escolhido', () {
    final leo = _profile(
      'leo',
      frequency: IncomeFrequency.monthly,
      income: 300000,
    );
    const bills = [
      Bill(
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
      ),
    ];

    final janPlan = MonthPlanner.build(
      profile: leo,
      family: _family(),
      members: [_member(leo)],
      bills: bills,
      boxes: const [],
      referenceDate: DateTime(2026, 12, 29),
      targetYear: 2027,
      targetMonth: 1,
    );
    expect(janPlan.bills.any((b) => b.bill.id == 'moto'), isFalse);

    final febPlan = MonthPlanner.build(
      profile: leo,
      family: _family(),
      members: [_member(leo)],
      bills: bills,
      boxes: const [],
      referenceDate: DateTime(2026, 12, 29),
      targetYear: 2027,
      targetMonth: 2,
    );
    expect(febPlan.bills.any((b) => b.bill.id == 'moto'), isTrue);
  });
}