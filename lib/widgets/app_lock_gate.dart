import 'package:flutter/material.dart';

import '../services/app_lock_service.dart';
import '../theme/miudo_theme.dart';
import '../widgets/miudo_logo.dart';

/// Locks the entire app behind device biometrics or PIN/password on launch
/// and whenever the app resumes from background.
class AppLockGate extends StatefulWidget {
  const AppLockGate({
    super.key,
    required this.lockService,
    required this.child,
  });

  final AppLockRepository lockService;
  final Widget child;

  @override
  State<AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends State<AppLockGate> with WidgetsBindingObserver {
  bool _checking = true;
  bool _unlocked = false;
  bool _lockSupported = false;
  bool _wasBackgrounded = false;
  String? _statusMessage;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initLock();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!_lockSupported) {
      return;
    }
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _wasBackgrounded = true;
    } else if (state == AppLifecycleState.resumed && _wasBackgrounded) {
      _wasBackgrounded = false;
      if (_unlocked) {
        setState(() {
          _unlocked = false;
          _statusMessage = null;
        });
        _promptUnlock();
      }
    }
  }

  Future<void> _initLock() async {
    final available = await widget.lockService.isLockAvailable();
    if (!mounted) {
      return;
    }
    if (!available) {
      setState(() {
        _lockSupported = false;
        _unlocked = true;
        _checking = false;
      });
      return;
    }

    setState(() {
      _lockSupported = true;
      _checking = false;
    });
    await _promptUnlock();
  }

  Future<void> _promptUnlock() async {
    setState(() => _statusMessage = null);
    final ok = await widget.lockService.authenticate(
      reason: 'Use sua digital ou a senha do celular para abrir o Miúdo',
    );
    if (!mounted) {
      return;
    }
    if (ok) {
      setState(() => _unlocked = true);
    } else {
      setState(() {
        _unlocked = false;
        _statusMessage =
            'Autenticação cancelada. Toque abaixo para desbloquear.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_unlocked) {
      return widget.child;
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const MiudoLogo(size: 54),
                  const SizedBox(height: 28),
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: (isDark
                              ? MiudoColors.emeraldBright
                              : MiudoColors.emerald)
                          .withValues(alpha: 0.12),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.fingerprint_rounded,
                      size: 42,
                      color: isDark
                          ? MiudoColors.emeraldBright
                          : MiudoColors.emerald,
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'Miúdo protegido',
                    style: Theme.of(context).textTheme.headlineSmall,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _statusMessage ??
                        'Use sua digital ou a senha do celular para acessar o planejamento da família.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 14,
                      height: 1.45,
                      color: isDark
                          ? MiudoColors.textSecondaryDark
                          : MiudoColors.textSecondaryLight,
                    ),
                  ),
                  const SizedBox(height: 28),
                  if (_checking)
                    const CircularProgressIndicator()
                  else
                    FilledButton.icon(
                      key: const ValueKey('unlock_app_button'),
                      onPressed: _promptUnlock,
                      icon: const Icon(Icons.lock_open_rounded, size: 20),
                      label: const Text('Desbloquear'),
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
