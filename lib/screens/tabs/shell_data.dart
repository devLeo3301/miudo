import '../../models/plan_deposit.dart';
import '../../models/bill.dart';
import '../../models/box_expense.dart';
import '../../models/credit_card.dart';
import '../../models/family.dart';
import '../../models/family_activity.dart';
import '../../models/income_entry.dart';
import '../../models/monthly_override.dart';
import '../../models/saving_box.dart';
import '../../models/user_profile.dart';
import '../../utils/month_planner.dart';

/// Everything the navigation tabs need, computed once per update.
class ShellData {
  ShellData({
    required this.profile,
    required this.family,
    required this.members,
    required this.bills,
    required this.boxes,
    this.cards = const <CreditCard>[],
    this.incomes = const <IncomeEntry>[],
    this.activities = const <FamilyActivity>[],
    this.boxExpenses = const <BoxExpense>[],
    this.monthlyOverrides = const <String, MonthlyOverride>{},
    MonthPlan? planOverride,
    this.loadPlans,
    this.planDeposits = const <PlanDeposit>[],
  }) : plan =
           planOverride ??
           MonthPlanner.build(
             profile: profile,
             family: family,
             members: members,
             bills: bills,
             boxes: boxes,
             cards: cards,
           );

  final UserProfile profile;
  final Family family;
  final List<FamilyMember> members;
  final List<Bill> bills;
  final List<SavingBox> boxes;
  final List<CreditCard> cards;
  final List<IncomeEntry> incomes;
  final List<FamilyActivity> activities;
  final List<BoxExpense> boxExpenses;
  final Map<String, MonthlyOverride> monthlyOverrides;
  final MonthPlan plan;
  final List<PlanDeposit> planDeposits;
  final Future<Map<String, dynamic>> Function(int year, int month)? loadPlans;

  int get familyMonthlyIncomeCents =>
      members.fold<int>(0, (sum, m) => sum + m.monthlyIncomeCents);

  int get familyWeeklyIncomeCents =>
      members.fold<int>(0, (sum, m) => sum + m.weeklyIncomeCents);

  String memberName(String uid) {
    for (final m in members) {
      if (m.uid == uid) {
        return m.name.trim().split(RegExp(r'\s+')).first;
      }
    }
    return 'Alguém';
  }
}
