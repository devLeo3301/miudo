import 'package:flutter_test/flutter_test.dart';
import 'package:miudo/models/bill.dart';
import 'package:miudo/models/family.dart';
import 'package:miudo/models/saving_box.dart';
import 'package:miudo/models/user_profile.dart';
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

Family _family({int minWeekly = 0}) {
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
    expect(plan.billsCents, 15000);
    expect(plan.boxesCents, 25000);
    expect(plan.freeMonthlyCents, 360000);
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
    expect(plan.weeks[2].nextMonthReserveCents, 8000);
    expect(plan.weeks[2].nextMonthReserveCents % 100, 0);

    // Aluguel abatido automaticamente na última semana do mês
    final lastWeek = plan.weeks.last;
    expect(lastWeek.autoDeductedCents, 80000);
    expect(lastWeek.belowMinimum, isTrue);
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
}
