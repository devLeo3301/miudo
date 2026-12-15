import '../../models/bill.dart';
import '../../models/credit_card.dart';
import '../../models/family.dart';
import '../../models/income_entry.dart';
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
  }) : plan = MonthPlanner.build(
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
  final MonthPlan plan;

  int get familyMonthlyIncomeCents =>
      members.fold<int>(0, (sum, m) => sum + m.monthlyIncomeCents);

  String memberName(String uid) {
    for (final m in members) {
      if (m.uid == uid) {
        return m.name.trim().split(RegExp(r'\s+')).first;
      }
    }
    return 'Alguém';
  }
}
