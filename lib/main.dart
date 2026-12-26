import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import 'firebase_options.dart';
import 'models/family.dart';
import 'models/user_profile.dart';
import 'screens/auth_screen.dart';
import 'screens/family_setup_screen.dart';
import 'screens/main_shell.dart';
import 'screens/onboarding_screen.dart';
import 'services/app_lock_service.dart';
import 'services/auth_family_service.dart';
import 'services/notification_service.dart';
import 'services/plan_snapshot_service.dart';
import 'services/planning_service.dart';
import 'theme/miudo_theme.dart';
import 'theme/theme_controller.dart';
import 'widgets/app_lock_gate.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
  final themeController = ThemeController();
  await themeController.load();
  await NotificationService.instance.init();
  runApp(
    MiudoApp(
      repository: AuthFamilyService(),
      planning: PlanningService(),
      themeController: themeController,
      lockService: AppLockService(),
    ),
  );
}

class MiudoApp extends StatefulWidget {
  const MiudoApp({
    super.key,
    required this.repository,
    required this.planning,
    this.themeController,
    this.lockService,
    this.planLoader,
  });

  final AuthFamilyRepository repository;
  final PlanningRepository planning;
  final ThemeController? themeController;
  final AppLockRepository? lockService;
  final PlanSnapshotLoader? planLoader;

  @override
  State<MiudoApp> createState() => _MiudoAppState();
}

class _MiudoAppState extends State<MiudoApp> {
  late final ThemeController _themeController;
  late final bool _ownsController;

  @override
  void initState() {
    super.initState();
    _ownsController = widget.themeController == null;
    _themeController = widget.themeController ?? ThemeController();
  }

  @override
  void dispose() {
    if (_ownsController) {
      _themeController.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _themeController,
      builder: (context, _) {
        return MaterialApp(
          title: 'Miúdo',
          debugShowCheckedModeBanner: false,
          theme: MiudoTheme.light,
          darkTheme: MiudoTheme.dark,
          themeMode: _themeController.mode,
          home: AppLockGate(
            lockService:
                widget.lockService ?? const DisabledAppLockRepository(),
            child: AuthGate(
              repository: widget.repository,
              planning: widget.planning,
              themeController: _themeController,
              planLoader: widget.planLoader,
            ),
          ),
        );
      },
    );
  }
}

class AuthGate extends StatefulWidget {
  const AuthGate({
    super.key,
    required this.repository,
    required this.planning,
    required this.themeController,
    this.planLoader,
  });

  final AuthFamilyRepository repository;
  final PlanningRepository planning;
  final ThemeController themeController;
  final PlanSnapshotLoader? planLoader;

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  late Stream<User?> _authStream;
  String? _cachedProfileUid;
  Stream<UserProfile?>? _profileStream;

  String? _cachedFamilyId;
  Stream<Family?>? _familyStream;

  @override
  void initState() {
    super.initState();
    _authStream = widget.repository.authStateChanges;
  }

  @override
  void didUpdateWidget(covariant AuthGate oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.repository != widget.repository) {
      _authStream = widget.repository.authStateChanges;
      _cachedProfileUid = null;
      _profileStream = null;
      _cachedFamilyId = null;
      _familyStream = null;
    }
  }

  Stream<UserProfile?> _profileStreamFor(String uid) {
    if (_cachedProfileUid != uid || _profileStream == null) {
      _cachedProfileUid = uid;
      _profileStream = widget.repository.watchUserProfile(uid);
    }
    return _profileStream!;
  }

  Stream<Family?> _familyStreamFor(String familyId) {
    if (_cachedFamilyId != familyId || _familyStream == null) {
      _cachedFamilyId = familyId;
      _familyStream = widget.repository.watchFamily(familyId);
    }
    return _familyStream!;
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: _authStream,
      builder: (context, authSnapshot) {
        return ValueListenableBuilder<bool>(
          valueListenable: widget.repository.isRegistering,
          builder: (context, isRegistering, _) {
            if (isRegistering || authSnapshot.data == null) {
              if (!isRegistering && authSnapshot.data == null) {
                _cachedProfileUid = null;
                _profileStream = null;
                _cachedFamilyId = null;
                _familyStream = null;
              }
              if (authSnapshot.connectionState == ConnectionState.waiting &&
                  !isRegistering) {
                return const Scaffold(
                  body: Center(child: CircularProgressIndicator()),
                );
              }
              return AuthScreen(
                key: const ValueKey('miudo_auth_screen'),
                repository: widget.repository,
                themeController: widget.themeController,
              );
            }

            final currentUser = authSnapshot.data!;
            return StreamBuilder<UserProfile?>(
              stream: _profileStreamFor(currentUser.uid),
              builder: (context, profileSnapshot) {
                if (profileSnapshot.connectionState ==
                    ConnectionState.waiting) {
                  return const Scaffold(
                    body: Center(child: CircularProgressIndicator()),
                  );
                }

                final profile = profileSnapshot.data;
                if (profile == null || profile.familyId.isEmpty) {
                  return FamilySetupScreen(
                    repository: widget.repository,
                    user: currentUser,
                  );
                }

                return StreamBuilder<Family?>(
                  stream: _familyStreamFor(profile.familyId),
                  builder: (context, familySnapshot) {
                    if (familySnapshot.connectionState ==
                        ConnectionState.waiting) {
                      return const Scaffold(
                        body: Center(child: CircularProgressIndicator()),
                      );
                    }

                    final family = familySnapshot.data;
                    if (family == null) {
                      return const Scaffold(
                        body: Center(
                          child: Padding(
                            padding: EdgeInsets.all(24),
                            child: Text(
                              'Não foi possível carregar os dados da família.',
                              textAlign: TextAlign.center,
                            ),
                          ),
                        ),
                      );
                    }

                    if (!profile.profileCompleted) {
                      return OnboardingScreen(
                        key: const ValueKey('onboarding_profile_step'),
                        repository: widget.repository,
                        profile: profile,
                        family: family,
                        step: OnboardingStepType.userProfile,
                      );
                    }

                    if (profile.isOwner && !family.setupCompleted) {
                      return OnboardingScreen(
                        key: const ValueKey('onboarding_family_step'),
                        repository: widget.repository,
                        profile: profile,
                        family: family,
                        step: OnboardingStepType.familyFinancials,
                      );
                    }

                    return MainShell(
                      key: ValueKey('shell_${profile.uid}'),
                      repository: widget.repository,
                      planning: widget.planning,
                      themeController: widget.themeController,
                      profile: profile,
                      family: family,
                      planLoader: widget.planLoader,
                    );
                  },
                );
              },
            );
          },
        );
      },
    );
  }
}
