import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/bill.dart';
import '../models/credit_card.dart';
import '../models/family.dart';
import '../models/income_entry.dart';
import '../models/saving_box.dart';
import '../models/user_profile.dart';
import '../services/app_update_service.dart';
import '../services/auth_family_service.dart';
import '../services/notification_service.dart';
import '../services/planning_service.dart';
import '../theme/theme_controller.dart';
import '../widgets/common.dart';
import '../widgets/guided_tutorial_dialog.dart';
import '../widgets/miudo_avatar.dart';
import '../widgets/miudo_logo.dart';
import 'onboarding_screen.dart';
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
  });

  final AuthFamilyRepository repository;
  final PlanningRepository planning;
  final ThemeController themeController;
  final UserProfile profile;
  final Family family;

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
  final List<StreamSubscription<dynamic>> _subs =
      <StreamSubscription<dynamic>>[];

  @override
  void initState() {
    super.initState();
    final familyId = widget.family.id;
    _subs.add(
      widget.repository.watchFamilyMembers(familyId).listen((value) {
        if (mounted) {
          setState(() => _members = value);
        }
      }, onError: (Object _) {}),
    );
    _subs.add(
      widget.planning.watchBills(familyId).listen((value) {
        if (mounted) {
          setState(() => _bills = value);
        }
        NotificationService.instance.syncVariableBillReminders(value);
      }, onError: (Object _) {}),
    );
    _subs.add(
      widget.planning.watchBoxes(familyId).listen((value) {
        if (mounted) {
          setState(() => _boxes = value);
        }
      }, onError: (Object _) {}),
    );
    _subs.add(
      widget.planning.watchCards(familyId).listen((value) {
        if (mounted) {
          setState(() => _cards = value);
        }
        NotificationService.instance.syncCardReminders(value);
      }, onError: (Object _) {}),
    );
    _subs.add(
      widget.planning.watchIncomes(familyId).listen((value) {
        if (mounted) {
          setState(() => _incomes = value);
        }
        NotificationService.instance.syncIncomeReminders(value);
      }, onError: (Object _) {}),
    );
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
      ),
      ..._members,
    ];
  }

  Future<void> _openWhatsAppBot() async {
    final uri = Uri.parse(
      'https://wa.me/5583996644627?text=${Uri.encodeComponent('Oi Miúdo! Quero tirar uma dúvida sobre meu planejamento.')}',
    );
    final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!launched && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Não foi possível abrir o WhatsApp neste aparelho.'),
        ),
      );
    }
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

  @override
  Widget build(BuildContext context) {
    final data = ShellData(
      profile: widget.profile,
      family: widget.family,
      members: _membersWithMe,
      bills: _bills,
      boxes: _boxes,
      cards: _cards,
      incomes: _incomes,
    );
    final uid = widget.profile.uid;
    final familyId = widget.family.id;

    final pages = <Widget>[
      HomeTab(
        data: data,
        onNavigate: (i) => setState(() => _index = i),
        onEditProfile: _openEditProfile,
        onOpenWhatsAppBot: _openWhatsAppBot,
      ),
      MonthTab(
        data: data,
        planning: widget.planning,
        repository: widget.repository,
        familyId: familyId,
        onNavigate: (i) => setState(() => _index = i),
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

    final isDark = widget.themeController.isDark;

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 62,
        titleSpacing: 20,
        title: const MiudoLogo(size: 30),
        actions: [
          IconButton(
            key: const ValueKey('open_whatsapp_bot_button'),
            tooltip: 'Falar com Miúdo IA no WhatsApp',
            onPressed: _openWhatsAppBot,
            icon: const Icon(Icons.smart_toy_outlined, size: 22),
          ),
          IconButton(
            key: const ValueKey('open_family_button'),
            tooltip: 'Família',
            onPressed: () => _openFamilyScreen(data),
            icon: const Icon(Icons.groups_outlined, size: 22),
          ),
          IconButton(
            key: const ValueKey('theme_toggle_button'),
            tooltip: isDark ? 'Ativar tema claro' : 'Ativar tema escuro',
            onPressed: widget.themeController.toggle,
            icon: Icon(
              isDark ? Icons.light_mode_rounded : Icons.dark_mode_outlined,
              size: 20,
            ),
          ),
          PopupMenuButton<String>(
            key: const ValueKey('profile_menu_button'),
            tooltip: 'Minha conta',
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
            onSelected: (value) {
              switch (value) {
                case 'profile':
                  _openEditProfile();
                case 'family_screen':
                  _openFamilyScreen(data);
                case 'family':
                  _openEditFamily();
                case 'theme':
                  widget.themeController.toggle();
                case 'tutorial':
                  _openTutorial();
                case 'update':
                  AppUpdateService.instance.checkAndPrompt(
                    context,
                    showUpToDateFeedback: true,
                  );
                case 'logout':
                  widget.repository.signOut();
              }
            },
            itemBuilder: (context) => [
              PopupMenuItem<String>(
                enabled: false,
                child: Text(
                  widget.profile.name,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
              const PopupMenuItem<String>(
                value: 'profile',
                child: Text('Editar meu perfil'),
              ),
              const PopupMenuItem<String>(
                value: 'family_screen',
                child: Text('Família e código'),
              ),
              if (widget.profile.isOwner)
                const PopupMenuItem<String>(
                  value: 'family',
                  child: Text('Parâmetros da família'),
                ),
              PopupMenuItem<String>(
                value: 'theme',
                child: Text(isDark ? 'Usar tema claro' : 'Usar tema escuro'),
              ),
              const PopupMenuItem<String>(
                value: 'tutorial',
                child: Text('Ver tutorial do app'),
              ),
              const PopupMenuItem<String>(
                value: 'update',
                child: Text('Verificar atualizações'),
              ),
              const PopupMenuItem<String>(value: 'logout', child: Text('Sair')),
            ],
            child: Padding(
              padding: const EdgeInsets.only(right: 18, left: 6),
              child: MiudoAvatar(
                initials: widget.profile.initials,
                photoBase64: widget.profile.photoBase64,
                radius: 17,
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
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: borderOf(context))),
        ),
        child: NavigationBar(
          height: 70,
          selectedIndex: _index,
          onDestinationSelected: _onSelectTab,
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.home_outlined),
              selectedIcon: Icon(Icons.home_rounded),
              label: 'Home',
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
              icon: Icon(Icons.savings_outlined),
              selectedIcon: Icon(Icons.savings_rounded),
              label: 'Caixinhas',
            ),
          ],
        ),
      ),
    );
  }
}

typedef SignedInUser = User;
