import '../models/plan_deposit.dart';

import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../models/bill.dart';
import '../models/box_expense.dart';
import '../models/credit_card.dart';
import '../models/family.dart';
import '../models/family_activity.dart';
import '../models/income_entry.dart';
import '../models/monthly_override.dart';
import '../models/saving_box.dart';
import '../models/user_profile.dart';
import '../services/app_update_service.dart';
import '../services/auth_family_service.dart';
import '../services/notification_service.dart';
import '../services/plan_snapshot_service.dart';
import '../services/planning_service.dart';
import '../utils/month_planner.dart';
import '../utils/week_calendar.dart';
import '../theme/miudo_theme.dart';
import '../theme/theme_controller.dart';
import '../widgets/common.dart';
import '../widgets/guided_tutorial_dialog.dart';
import '../widgets/miudo_avatar.dart';
import '../widgets/miudo_backdrop.dart';
import '../widgets/miudo_logo.dart';
import 'onboarding_screen.dart';
import 'settings_screen.dart';
import 'tabs/bills_tab.dart';
import 'tabs/boxes_tab.dart';
import 'tabs/cards_tab.dart';
import 'tabs/family_tab.dart';
import 'tabs/home_tab.dart';
import 'tabs/month_tab.dart';
import 'tabs/shell_data.dart';

class MainShell extends StatefulWidget {
  const MainShell({
    super.key,
    required this.repository,
    required this.planning,
    required this.themeController,
    required this.profile,
    required this.family,
    this.planLoader,
  });

  final AuthFamilyRepository repository;
  final PlanningRepository planning;
  final ThemeController themeController;
  final UserProfile profile;
  final Family family;
  final PlanSnapshotLoader? planLoader;

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _index = 0;
  int? _tourStepIndex;

  List<FamilyMember> _members = const <FamilyMember>[];
  List<Bill> _bills = const <Bill>[];
  List<SavingBox> _boxes = const <SavingBox>[];
  List<CreditCard> _cards = const <CreditCard>[];
  List<IncomeEntry> _incomes = const <IncomeEntry>[];
  List<FamilyActivity> _activities = const <FamilyActivity>[];
  List<BoxExpense> _boxExpenses = const <BoxExpense>[];
  Map<String, MonthlyOverride> _monthlyOverrides =
      const <String, MonthlyOverride>{};
  List<PlanDeposit> _planDeposits = const <PlanDeposit>[];
  final _ready = <String>{};
  String? _syncError;
  String? _cachedPlanKey;
  Future<Map<String, dynamic>>? _cachedPlanFuture;

  Future<Map<String, dynamic>> _loadPlans(int year, int month) {
    final key = '$year-${month.toString().padLeft(2, '0')}';
    final loader = widget.planLoader ?? PlanSnapshotService.instance.loadOrCreate;
    return loader(
      family: widget.family,
      members: _membersWithMe,
      bills: _bills,
      boxes: _boxes,
      cards: _cards,
      year: year,
      month: month,
      override: _monthlyOverrides[key],
    );
  }

  Future<Map<String, dynamic>> _ensurePlanFuture(int year, int month) {
    final monthKey = '$year-${month.toString().padLeft(2, '0')}';
    final revision = PlanSnapshotService.revisionFor(
      family: widget.family,
      override: _monthlyOverrides[monthKey],
      cards: _cards,
      members: _membersWithMe,
      bills: _bills,
    );
    final nextKey = '$monthKey|$revision';
    if (_cachedPlanFuture == null || _cachedPlanKey != nextKey) {
      _cachedPlanKey = nextKey;
      _cachedPlanFuture = _loadPlans(year, month);
    }
    return _cachedPlanFuture!;
  }

  final List<StreamSubscription<dynamic>> _subs =
      <StreamSubscription<dynamic>>[];

  void _handleSyncError(String source, Object error) {
    if (!mounted) return;
    setState(() {
      _syncError = 'Não conseguimos sincronizar seus dados ($source). Verifique sua conexão.';
    });
  }

  void _subscribeAllStreams() {
    for (final sub in _subs) {
      sub.cancel();
    }
    _subs.clear();
    final familyId = widget.family.id;
    _subs.add(
      widget.repository.watchFamilyMembers(familyId).listen((value) {
        if (mounted) {
          setState(() {
            _members = value;
            _ready.add('_members');
          });
        }
      }, onError: (Object error) => _handleSyncError('membros', error)),
    );
    _subs.add(
      widget.planning.watchBills(familyId).listen((value) {
        if (mounted) {
          setState(() {
            _bills = value;
            _ready.add('_bills');
          });
        }
        NotificationService.instance.syncVariableBillReminders(value);
      }, onError: (Object error) => _handleSyncError('contas', error)),
    );
    _subs.add(
      widget.planning.watchBoxes(familyId).listen((value) {
        if (mounted) {
          setState(() {
            _boxes = value;
            _ready.add('_boxes');
          });
        }
      }, onError: (Object error) => _handleSyncError('caixinhas', error)),
    );
    _subs.add(
      widget.planning.watchCards(familyId).listen((value) {
        if (mounted) {
          setState(() {
            _cards = value;
            _ready.add('_cards');
          });
        }
        NotificationService.instance.syncCardReminders(value);
      }, onError: (Object error) => _handleSyncError('cartões', error)),
    );
    _subs.add(
      widget.planning.watchIncomes(familyId).listen((value) {
        if (mounted) {
          setState(() => _incomes = value);
        }
        NotificationService.instance.syncIncomeReminders(value);
      }, onError: (Object error) => _handleSyncError('entradas', error)),
    );
    _subs.add(
      widget.planning.watchActivities(familyId).listen((value) {
        if (mounted) {
          setState(() => _activities = value);
        }
      }, onError: (Object error) => _handleSyncError('atividades', error)),
    );
    _subs.add(
      widget.planning.watchBoxExpenses(familyId).listen((value) {
        if (mounted) {
          setState(() => _boxExpenses = value);
        }
      }, onError: (Object error) => _handleSyncError('gastos', error)),
    );
    _subs.add(
      widget.planning.watchMonthlyOverrides(familyId).listen((value) {
        if (mounted) {
          setState(() {
            _monthlyOverrides = value;
            _ready.add('_monthlyOverrides');
          });
        }
      }, onError: (Object error) => _handleSyncError('ajustes', error)),
    );
    _subs.add(
      widget.planning.watchPlanDeposits(familyId).listen((value) {
        if (mounted) {
          setState(() {
            _planDeposits = value;
            _ready.add('_planDeposits');
          });
        }
      }, onError: (Object error) => _handleSyncError('separações', error)),
    );
  }

  @override
  void initState() {
    super.initState();
    _subscribeAllStreams();
    _maybeShowFirstSessionTutorial();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        AppUpdateService.instance.checkAndPrompt(context);
      }
    });
  }

  Future<void> _maybeShowFirstSessionTutorial() async {
    // Avoid interrupting automated widget tests.
    if (WidgetsBinding.instance.runtimeType.toString().contains('Test')) {
      return;
    }
    if (widget.profile.tutorialCompleted) {
      return;
    }
    if (mounted) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _openTutorial();
        }
      });
    }
  }

  void _openTutorial() {
    setState(() {
      _index = 0;
      _tourStepIndex = 0;
    });
  }

  Future<void> _completeTutorial() async {
    setState(() => _tourStepIndex = null);
    if (!widget.profile.tutorialCompleted) {
      try {
        await widget.repository.markTutorialCompleted(uid: widget.profile.uid);
      } catch (_) {}
    }
  }

  void _onSelectTab(int i) {
    setState(() {
      _index = i;
      if (_tourStepIndex != null) {
        final step = InteractiveTourBanner.steps[_tourStepIndex!];
        if (step.nextTabIndex == i &&
            _tourStepIndex! + 1 < InteractiveTourBanner.steps.length) {
          _tourStepIndex = _tourStepIndex! + 1;
        }
      }
    });
  }

  @override
  void dispose() {
    for (final sub in _subs) {
      sub.cancel();
    }
    super.dispose();
  }

  List<FamilyMember> get _membersWithMe {
    if (_members.any((m) => m.uid == widget.profile.uid)) {
      return _members;
    }
    final p = widget.profile;
    return <FamilyMember>[
      FamilyMember(
        uid: p.uid,
        name: p.name,
        email: p.email,
        role: p.role,
        joinedAt: p.createdAt,
        photoBase64: p.photoBase64,
        deviceName: p.deviceName,
        incomeFrequency: p.incomeFrequency,
        incomeCents: p.incomeCents,
        paydayOfWeek: p.paydayOfWeek,
        paydayOfMonth: p.paydayOfMonth,
        workDaysPerPeriod: p.workDaysPerPeriod,
        missedWorkDates: p.missedWorkDates,
      ),
      ..._members,
    ];
  }

  void _openEditProfile() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => OnboardingScreen(
          repository: widget.repository,
          profile: widget.profile,
          family: widget.family,
          step: OnboardingStepType.userProfile,
          isEditing: true,
        ),
      ),
    );
  }

  void _openEditFamily() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => OnboardingScreen(
          repository: widget.repository,
          profile: widget.profile,
          family: widget.family,
          step: OnboardingStepType.familyFinancials,
          isEditing: true,
        ),
      ),
    );
  }

  void _openFamilyScreen(ShellData data) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          appBar: AppBar(title: const Text('Família')),
          body: FamilyTab(
            data: data,
            repository: widget.repository,
            onEditFamily: _openEditFamily,
          ),
        ),
      ),
    );
  }

  void _openSettings(ShellData data) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SettingsScreen(
          profile: widget.profile,
          family: widget.family,
          themeController: widget.themeController,
          onEditProfile: _openEditProfile,
          onOpenFamily: () => _openFamilyScreen(data),
          onEditFamily: _openEditFamily,
          onOpenTutorial: _openTutorial,
          onSignOut: widget.repository.signOut,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_syncError != null) {
      return Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _syncError!,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
                FilledButton(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(180, 46),
                  ),
                  onPressed: () {
                    setState(() {
                      _syncError = null;
                      _cachedPlanFuture = null;
                      _cachedPlanKey = null;
                    });
                    _subscribeAllStreams();
                  },
                  child: const Text('Tentar novamente'),
                ),
              ],
            ),
          ),
        ),
      );
    }
    if (!_ready.containsAll({
      '_members',
      '_bills',
      '_boxes',
      '_cards',
      '_monthlyOverrides',
      '_planDeposits',
    })) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final owner = WeekCalendar.ownerMonthOf(DateTime.now());
    final planFuture = _ensurePlanFuture(owner.year, owner.month);
    return FutureBuilder<Map<String, dynamic>>(
      key: ValueKey('plan_${owner.year}_${owner.month}'),
      future: planFuture,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Scaffold(
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'Não conseguimos carregar o plano da família agora. Verifique sua internet e tente novamente.',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 12),
                    FilledButton(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(180, 46),
                      ),
                      onPressed: () => setState(() {
                        _cachedPlanFuture = null;
                        _cachedPlanKey = null;
                      }),
                      child: const Text('Tentar novamente'),
                    ),
                  ],
                ),
              ),
            ),
          );
        }
        if (snapshot.connectionState != ConnectionState.done ||
            !snapshot.hasData) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        final raw = snapshot.data![widget.profile.uid];
        if (raw is! Map) {
          return const Scaffold(
            body: Center(child: Text('Perfil ausente no plano familiar.')),
          );
        }
        final plan = PlanSnapshotService.decodePlan(
          raw: Map<String, dynamic>.from(raw),
          year: owner.year,
          month: owner.month,
          bills: _bills,
          boxes: _boxes,
          cards: _cards,
          profile: widget.profile,
        );
        return _buildContent(context, plan);
      },
    );
  }

  Widget _buildContent(BuildContext context, MonthPlan effectivePlan) {
    final data = ShellData(
      profile: widget.profile,
      family: widget.family,
      members: _membersWithMe,
      bills: _bills,
      boxes: _boxes,
      cards: _cards,
      incomes: _incomes,
      activities: _activities,
      boxExpenses: _boxExpenses,
      monthlyOverrides: _monthlyOverrides,
      planOverride: effectivePlan,
      loadPlans: _loadPlans,
      planDeposits: _planDeposits,
    );
    final uid = widget.profile.uid;
    final familyId = widget.family.id;

    final pages = <Widget>[
      HomeTab(
        data: data,
        onNavigate: _onSelectTab,
        onEditProfile: _openEditProfile,
      ),
      MonthTab(
        data: data,
        planning: widget.planning,
        repository: widget.repository,
        familyId: familyId,
        onNavigate: _onSelectTab,
      ),
      BillsTab(
        data: data,
        planning: widget.planning,
        familyId: familyId,
        uid: uid,
      ),
      CardsTab(
        data: data,
        planning: widget.planning,
        familyId: familyId,
        uid: uid,
      ),
      BoxesTab(
        data: data,
        planning: widget.planning,
        familyId: familyId,
        uid: uid,
      ),
    ];

    final isDark = Theme.of(context).brightness == Brightness.dark;

    return MiudoAmbientBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
          toolbarHeight: 62,
          titleSpacing: 20,
          title: const MiudoLogo(size: 30),
          actions: [
            IconButton(
              key: const ValueKey('notifications_button'),
              tooltip: 'Notificações',
              onPressed: () {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Sem novas notificações no momento.'),
                  ),
                );
              },
              icon: const Icon(Icons.notifications_none_rounded, size: 23),
            ),
            Padding(
              padding: const EdgeInsets.only(right: 18, left: 6),
              child: InkWell(
                key: const ValueKey('profile_menu_button'),
                customBorder: const CircleBorder(),
                onTap: () => _openSettings(data),
                child: Container(
                  padding: const EdgeInsets.all(2),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: borderOf(context)),
                  ),
                  child: MiudoAvatar(
                    initials: widget.profile.initials,
                    photoBase64: widget.profile.photoBase64,
                    radius: 16,
                  ),
                ),
              ),
            ),
          ],
        ),
        body: Stack(
          children: [
            IndexedStack(index: _index, children: pages),
            if (_tourStepIndex != null)
              Align(
                alignment: Alignment.bottomCenter,
                child: InteractiveTourBanner(
                  stepIndex: _tourStepIndex!,
                  onDismissForLater: () => setState(() => _tourStepIndex = null),
                  onComplete: _completeTutorial,
                ),
              ),
          ],
        ),
        bottomNavigationBar: SafeArea(
          top: false,
          child: Container(
            margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF130E22) : MiudoColors.cardLight,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: borderOf(context)),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: NavigationBar(
                height: 66,
                backgroundColor: Colors.transparent,
                selectedIndex: _index,
                onDestinationSelected: _onSelectTab,
                destinations: const [
                  NavigationDestination(
                    icon: Icon(Icons.home_outlined),
                    selectedIcon: Icon(Icons.home_rounded),
                    label: 'Início',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.calendar_today_outlined),
                    selectedIcon: Icon(Icons.calendar_today_rounded),
                    label: 'Plano',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.receipt_long_outlined),
                    selectedIcon: Icon(Icons.receipt_long_rounded),
                    label: 'Contas',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.credit_card_outlined),
                    selectedIcon: Icon(Icons.credit_card_rounded),
                    label: 'Cartões',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.account_balance_wallet_outlined),
                    selectedIcon: Icon(Icons.account_balance_wallet_rounded),
                    label: 'Carteira',
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

typedef SignedInUser = User;
