import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/auth_family_service.dart';
import '../theme/miudo_theme.dart';
import '../theme/theme_controller.dart';
import '../widgets/miudo_logo.dart';

enum AuthMode { login, register }

enum FamilyRegistrationOption { createNew, joinWithCode }

class UpperCaseAlphanumericFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final cleaned = newValue.text.toUpperCase().replaceAll(
      RegExp(r'[^A-Z0-9]'),
      '',
    );
    return TextEditingValue(
      text: cleaned,
      selection: TextSelection.collapsed(offset: cleaned.length),
    );
  }
}

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key, required this.repository, this.themeController});

  final AuthFamilyRepository repository;
  final ThemeController? themeController;

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _formKey = GlobalKey<FormState>();

  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _familyNameController = TextEditingController();
  final _inviteCodeController = TextEditingController();

  AuthMode _mode = AuthMode.login;
  FamilyRegistrationOption _familyOption = FamilyRegistrationOption.createNew;
  bool _obscurePassword = true;
  bool _isLoading = false;
  String? _errorMessage;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _familyNameController.dispose();
    _inviteCodeController.dispose();
    super.dispose();
  }

  void _switchMode(AuthMode newMode) {
    if (_mode == newMode || _isLoading) {
      return;
    }
    setState(() {
      _mode = newMode;
      _errorMessage = null;
    });
  }

  Future<void> _pasteInviteCode() async {
    final clip = await Clipboard.getData(Clipboard.kTextPlain);
    final raw = clip?.text ?? '';
    if (raw.isEmpty) {
      return;
    }
    final cleaned = AuthFamilyService.normalizeInviteCode(raw);
    if (cleaned.isEmpty) {
      return;
    }
    setState(() {
      _inviteCodeController.text = cleaned.length > 12
          ? cleaned.substring(0, 12)
          : cleaned;
    });
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    setState(() => _errorMessage = null);

    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    setState(() => _isLoading = true);

    try {
      if (_mode == AuthMode.login) {
        await widget.repository.signIn(
          email: _emailController.text,
          password: _passwordController.text,
        );
      } else {
        if (_familyOption == FamilyRegistrationOption.createNew) {
          await widget.repository.registerAndCreateFamily(
            name: _nameController.text,
            email: _emailController.text,
            password: _passwordController.text,
            familyName: _familyNameController.text,
          );
        } else {
          await widget.repository.registerAndJoinFamily(
            name: _nameController.text,
            email: _emailController.text,
            password: _passwordController.text,
            inviteCode: _inviteCodeController.text,
          );
        }
      }
    } on AuthFamilyException catch (e) {
      if (mounted) {
        setState(() => _errorMessage = e.message);
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _errorMessage =
              'Ocorreu um erro inesperado. Tente novamente em instantes.',
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _showResetPasswordDialog() async {
    final resetEmailController = TextEditingController(
      text: _emailController.text.trim(),
    );
    String? dialogError;
    var sending = false;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            final isDarkDialog =
                Theme.of(dialogContext).brightness == Brightness.dark;
            return AlertDialog(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(MiudoRadii.lg),
              ),
              title: const Text(
                'Recuperar senha',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Informe seu e-mail cadastrado para receber um link de redefinição de senha.',
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: resetEmailController,
                    keyboardType: TextInputType.emailAddress,
                    autofocus: true,
                    decoration: InputDecoration(
                      labelText: 'E-mail',
                      hintText: 'voce@exemplo.com',
                      prefixIcon: const Icon(Icons.alternate_email_rounded),
                      errorText: dialogError,
                    ),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: sending
                      ? null
                      : () => Navigator.of(dialogContext).pop(),
                  child: const Text('Cancelar'),
                ),
                FilledButton(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(130, 46),
                  ),
                  onPressed: sending
                      ? null
                      : () async {
                          setDialogState(() {
                            sending = true;
                            dialogError = null;
                          });
                          try {
                            await widget.repository.sendPasswordResetEmail(
                              resetEmailController.text,
                            );
                            if (dialogContext.mounted) {
                              Navigator.of(dialogContext).pop();
                            }
                            if (mounted) {
                              ScaffoldMessenger.of(this.context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'Link de recuperação enviado! Verifique sua caixa de entrada.',
                                  ),
                                ),
                              );
                            }
                          } on AuthFamilyException catch (e) {
                            if (dialogContext.mounted) {
                              setDialogState(() {
                                sending = false;
                                dialogError = e.message;
                              });
                            }
                          } catch (_) {
                            if (dialogContext.mounted) {
                              setDialogState(() {
                                sending = false;
                                dialogError =
                                    'Não foi possível enviar o link agora. Verifique sua conexão e tente novamente.';
                              });
                            }
                          }
                        },
                  child: sending
                      ? SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            color: isDarkDialog
                                ? MiudoColors.onEmeraldDark
                                : Colors.white,
                          ),
                        )
                      : const Text('Enviar link'),
                ),
              ],
            );
          },
        );
      },
    );
    resetEmailController.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final isWide = size.width >= 940;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      body: Stack(
        children: [
          isWide
              ? Row(
                  children: [
                    Expanded(flex: 11, child: _BrandHeroPanel()),
                    Expanded(
                      flex: 10,
                      child: Center(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 40,
                            vertical: 32,
                          ),
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 480),
                            child: _buildFormCard(context, isDark: isDark),
                          ),
                        ),
                      ),
                    ),
                  ],
                )
              : CustomScrollView(
                  slivers: [
                    SliverToBoxAdapter(child: _MobileBrandHeader()),
                    SliverToBoxAdapter(
                      child: Transform.translate(
                        offset: const Offset(0, -24),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 20),
                          child: Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 500),
                              child: _buildFormCard(context, isDark: isDark),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
          if (widget.themeController != null)
            Positioned(
              top: MediaQuery.paddingOf(context).top + 12,
              right: 16,
              child: Material(
                color:
                    (isWide
                            ? (isDark
                                  ? MiudoColors.cardDark
                                  : MiudoColors.cardLight)
                            : Colors.white.withValues(alpha: 0.14))
                        .withValues(alpha: isWide ? 0.95 : 0.16),
                shape: const CircleBorder(),
                child: IconButton(
                  tooltip: isDark ? 'Ativar tema claro' : 'Ativar tema escuro',
                  onPressed: widget.themeController!.toggle,
                  icon: Icon(
                    isDark
                        ? Icons.light_mode_rounded
                        : Icons.dark_mode_outlined,
                    size: 20,
                    color: isWide
                        ? (isDark
                              ? MiudoColors.textPrimaryDark
                              : MiudoColors.textPrimaryLight)
                        : Colors.white,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildFormCard(BuildContext context, {required bool isDark}) {
    final theme = Theme.of(context);
    final isRegister = _mode == AuthMode.register;

    return Container(
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        color: isDark ? MiudoColors.cardDark : MiudoColors.cardLight,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isDark ? MiudoColors.borderDark : MiudoColors.borderLight,
        ),
        boxShadow: [
          if (!isDark)
            BoxShadow(
              color: const Color(0xFF0F172A).withValues(alpha: 0.06),
              blurRadius: 20,
              offset: const Offset(0, 6),
            ),
        ],
      ),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            _ModeSegmentedControl(mode: _mode, onChanged: _switchMode),
            const SizedBox(height: 24),
            Text(
              isRegister
                  ? 'Comece a organizar seu mês'
                  : 'Bem-vindo de volta ao Miúdo',
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w800,
                letterSpacing: -0.4,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              isRegister
                  ? 'Crie sua conta para gerar uma nova família ou entre usando o código de convite.'
                  : 'Acesse o painel financeiro da sua família e acompanhe tudo do seu mês.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: isDark
                    ? MiudoColors.textSecondaryDark
                    : MiudoColors.textSecondaryLight,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 24),
            if (_errorMessage != null) ...[
              _ErrorBanner(message: _errorMessage!),
              const SizedBox(height: 18),
            ],
            AnimatedSize(
              duration: const Duration(milliseconds: 240),
              curve: Curves.easeOutCubic,
              child: isRegister
                  ? Column(
                      children: [
                        TextFormField(
                          key: const ValueKey('register_name_field'),
                          controller: _nameController,
                          textInputAction: TextInputAction.next,
                          textCapitalization: TextCapitalization.words,
                          enabled: !_isLoading,
                          decoration: const InputDecoration(
                            labelText: 'Seu nome',
                            hintText: 'Ex.: Leonardo Silva',
                            prefixIcon: Icon(Icons.person_outline_rounded),
                          ),
                          validator: (value) {
                            if (!isRegister) {
                              return null;
                            }
                            final trimmed = value?.trim() ?? '';
                            if (trimmed.isEmpty) {
                              return 'Informe seu nome.';
                            }
                            if (trimmed.length < 2) {
                              return 'Digite pelo menos 2 caracteres.';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 16),
                      ],
                    )
                  : const SizedBox.shrink(),
            ),
            TextFormField(
              key: const ValueKey('auth_email_field'),
              controller: _emailController,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              autocorrect: false,
              enabled: !_isLoading,
              decoration: const InputDecoration(
                labelText: 'E-mail',
                hintText: 'voce@exemplo.com',
                prefixIcon: Icon(Icons.alternate_email_rounded),
              ),
              validator: (value) {
                final trimmed = value?.trim() ?? '';
                if (trimmed.isEmpty) {
                  return 'Informe seu e-mail.';
                }
                final emailRegex = RegExp(
                  r'^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$',
                );
                if (!emailRegex.hasMatch(trimmed)) {
                  return 'Digite um e-mail válido.';
                }
                return null;
              },
            ),
            const SizedBox(height: 16),
            TextFormField(
              key: const ValueKey('auth_password_field'),
              controller: _passwordController,
              obscureText: _obscurePassword,
              textInputAction: isRegister
                  ? TextInputAction.next
                  : TextInputAction.done,
              enabled: !_isLoading,
              onFieldSubmitted: (_) {
                if (!isRegister) {
                  _submit();
                }
              },
              decoration: InputDecoration(
                labelText: 'Senha',
                hintText: isRegister ? 'Mínimo de 6 caracteres' : '••••••••',
                prefixIcon: const Icon(Icons.lock_outline_rounded),
                suffixIcon: IconButton(
                  tooltip: _obscurePassword ? 'Mostrar senha' : 'Ocultar senha',
                  onPressed: () =>
                      setState(() => _obscurePassword = !_obscurePassword),
                  icon: Icon(
                    _obscurePassword
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                  ),
                ),
              ),
              validator: (value) {
                final raw = value ?? '';
                if (raw.isEmpty) {
                  return 'Informe sua senha.';
                }
                if (isRegister && raw.length < 6) {
                  return 'A senha deve ter pelo menos 6 caracteres.';
                }
                return null;
              },
            ),
            if (!isRegister) ...[
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: _isLoading ? null : _showResetPasswordDialog,
                  child: const Text(
                    'Esqueci minha senha',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ),
            ],
            AnimatedSize(
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeOutCubic,
              child: isRegister
                  ? _buildFamilyRegistrationSection(context, isDark: isDark)
                  : const SizedBox.shrink(),
            ),
            const SizedBox(height: 22),
            FilledButton(
              key: const ValueKey('auth_submit_button'),
              onPressed: _isLoading ? null : _submit,
              child: _isLoading
                  ? const SizedBox(
                      height: 22,
                      width: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.4,
                        color: Colors.white,
                      ),
                    )
                  : Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Flexible(
                          child: Text(
                            isRegister
                                ? (_familyOption ==
                                          FamilyRegistrationOption.createNew
                                      ? 'Criar conta e gerar família'
                                      : 'Criar conta e entrar na família')
                                : 'Entrar no Miúdo',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 8),
                        const Icon(Icons.arrow_forward_rounded, size: 19),
                      ],
                    ),
            ),
            const SizedBox(height: 16),
            Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  isRegister ? 'Já possui conta?' : 'Ainda não tem conta?',
                  style: TextStyle(
                    color: isDark
                        ? MiudoColors.textSecondaryDark
                        : MiudoColors.textSecondaryLight,
                  ),
                ),
                TextButton(
                  onPressed: _isLoading
                      ? null
                      : () => _switchMode(
                          isRegister ? AuthMode.login : AuthMode.register,
                        ),
                  child: Text(
                    isRegister ? 'Fazer login' : 'Criar conta agora',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFamilyRegistrationSection(
    BuildContext context, {
    required bool isDark,
  }) {
    final isCreatingNew = _familyOption == FamilyRegistrationOption.createNew;

    return Padding(
      padding: const EdgeInsets.only(top: 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                Icons.groups_2_rounded,
                size: 20,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(width: 8),
              Text(
                'Configuração da Família',
                style: Theme.of(context).textTheme.titleSmall
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _FamilyOptionTile(
                  key: const ValueKey('option_create_family'),
                  selected: isCreatingNew,
                  icon: Icons.add_home_work_rounded,
                  title: 'Criar família',
                  subtitle: 'Gera um código novo',
                  onTap: _isLoading
                      ? null
                      : () => setState(() {
                          _familyOption = FamilyRegistrationOption.createNew;
                          _errorMessage = null;
                        }),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _FamilyOptionTile(
                  key: const ValueKey('option_join_family'),
                  selected: !isCreatingNew,
                  icon: Icons.vpn_key_rounded,
                  title: 'Tenho código',
                  subtitle: 'Entrar em família',
                  onTap: _isLoading
                      ? null
                      : () => setState(() {
                          _familyOption = FamilyRegistrationOption.joinWithCode;
                          _errorMessage = null;
                        }),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (isCreatingNew) ...[
            TextFormField(
              key: const ValueKey('family_name_field'),
              controller: _familyNameController,
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.done,
              enabled: !_isLoading,
              onFieldSubmitted: (_) => _submit(),
              decoration: const InputDecoration(
                labelText: 'Nome da família (opcional)',
                hintText: 'Ex.: Família Silva ou Casa Principal',
                prefixIcon: Icon(Icons.home_outlined),
              ),
            ),
            const SizedBox(height: 10),
            _InfoHintBox(
              icon: Icons.auto_awesome_rounded,
              text: 'Ao concluir o cadastro, o Miúdo gerará um código exclusivo de 6 caracteres para você convidar quem divide o mês com você.',
              isDark: isDark,
            ),
          ] else ...[
            TextFormField(
              key: const ValueKey('invite_code_field'),
              controller: _inviteCodeController,
              textCapitalization: TextCapitalization.characters,
              textInputAction: TextInputAction.done,
              enabled: !_isLoading,
              maxLength: 12,
              inputFormatters: [UpperCaseAlphanumericFormatter()],
              onFieldSubmitted: (_) => _submit(),
              style: const TextStyle(
                fontWeight: FontWeight.w800,
                letterSpacing: 3.2,
                fontSize: 16,
              ),
              decoration: InputDecoration(
                labelText: 'Código da família',
                hintText: 'EX: M8K4P2',
                counterText: '',
                prefixIcon: const Icon(Icons.key_rounded),
                suffixIcon: TextButton.icon(
                  onPressed: _isLoading ? null : _pasteInviteCode,
                  icon: const Icon(Icons.content_paste_rounded, size: 17),
                  label: const Text('Colar'),
                ),
              ),
              validator: (value) {
                if (_mode != AuthMode.register ||
                    _familyOption != FamilyRegistrationOption.joinWithCode) {
                  return null;
                }
                final cleaned = AuthFamilyService.normalizeInviteCode(
                  value ?? '',
                );
                if (cleaned.isEmpty) {
                  return 'Digite o código de acesso da família.';
                }
                if (cleaned.length < 6) {
                  return 'O código possui pelo menos 6 caracteres.';
                }
                return null;
              },
            ),
            const SizedBox(height: 10),
            _InfoHintBox(
              icon: Icons.shield_outlined,
              text: 'Peça o código de 6 caracteres para a pessoa que criou a família. Você entrará automaticamente no espaço compartilhado.',
              isDark: isDark,
            ),
          ],
        ],
      ),
    );
  }
}

class _ModeSegmentedControl extends StatelessWidget {
  const _ModeSegmentedControl({required this.mode, required this.onChanged});

  final AuthMode mode;
  final ValueChanged<AuthMode> onChanged;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0B1420) : const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Expanded(
            child: _SegmentTab(
              key: const ValueKey('tab_login'),
              label: 'Entrar',
              selected: mode == AuthMode.login,
              onTap: () => onChanged(AuthMode.login),
            ),
          ),
          Expanded(
            child: _SegmentTab(
              key: const ValueKey('tab_register'),
              label: 'Criar conta',
              selected: mode == AuthMode.register,
              onTap: () => onChanged(AuthMode.register),
            ),
          ),
        ],
      ),
    );
  }
}

class _SegmentTab extends StatelessWidget {
  const _SegmentTab({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.symmetric(vertical: 11),
        decoration: BoxDecoration(
          color: selected
              ? (isDark ? MiudoColors.cardDark : Colors.white)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          boxShadow: selected && !isDark
              ? [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.06),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: TextStyle(
            fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
            fontSize: 14.5,
            color: selected
                ? (isDark
                      ? MiudoColors.textPrimaryDark
                      : MiudoColors.textPrimaryLight)
                : (isDark
                      ? MiudoColors.textSecondaryDark
                      : MiudoColors.textSecondaryLight),
          ),
        ),
      ),
    );
  }
}

class _FamilyOptionTile extends StatelessWidget {
  const _FamilyOptionTile({
    super.key,
    required this.selected,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final bool selected;
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final activeColor = isDark
        ? MiudoColors.emeraldBright
        : MiudoColors.emerald;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: selected
              ? activeColor.withValues(alpha: isDark ? 0.16 : 0.08)
              : (isDark ? const Color(0xFF0F1926) : const Color(0xFFF8FAFC)),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: selected
                ? activeColor
                : (isDark ? MiudoColors.borderDark : MiudoColors.borderLight),
            width: selected ? 1.8 : 1.0,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: selected
                        ? activeColor
                        : (isDark
                              ? const Color(0xFF1E293B)
                              : const Color(0xFFE2E8F0)),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    icon,
                    size: 18,
                    color: selected
                        ? (isDark ? MiudoColors.onEmeraldDark : Colors.white)
                        : (isDark
                              ? MiudoColors.textSecondaryDark
                              : MiudoColors.textSecondaryLight),
                  ),
                ),
                Icon(
                  selected
                      ? Icons.check_circle_rounded
                      : Icons.radio_button_unchecked_rounded,
                  size: 20,
                  color: selected
                      ? activeColor
                      : (isDark
                            ? const Color(0xFF475569)
                            : const Color(0xFFCBD5E1)),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              title,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 14,
                color: isDark
                    ? MiudoColors.textPrimaryDark
                    : MiudoColors.textPrimaryLight,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              style: TextStyle(
                fontSize: 12.2,
                color: isDark
                    ? MiudoColors.textSecondaryDark
                    : MiudoColors.textSecondaryLight,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InfoHintBox extends StatelessWidget {
  const _InfoHintBox({
    required this.icon,
    required this.text,
    required this.isDark,
  });

  final IconData icon;
  final String text;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final accent = isDark ? MiudoColors.emeraldBright : MiudoColors.emerald;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: isDark ? 0.1 : 0.07),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: accent.withValues(alpha: 0.25)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: accent),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 12.6,
                height: 1.4,
                color: isDark
                    ? const Color(0xFFCBD5E1)
                    : const Color(0xFF334155),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final errorColor = Theme.of(context).colorScheme.error;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: errorColor.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: errorColor.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          Icon(Icons.error_outline_rounded, color: errorColor, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                color: errorColor,
                fontWeight: FontWeight.w600,
                fontSize: 13.2,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BrandHeroPanel extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(color: MiudoColors.forestDark),
      child: Stack(
        children: [
          Positioned(
            top: -90,
            right: -70,
            child: Container(
              width: 300,
              height: 300,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.035),
              ),
            ),
          ),
          Positioned(
            bottom: -110,
            left: -70,
            child: Container(
              width: 340,
              height: 340,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.025),
              ),
            ),
          ),
          LayoutBuilder(
            builder: (context, constraints) {
              return SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                  horizontal: 56,
                  vertical: 48,
                ),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: (constraints.maxHeight - 96).clamp(
                      0.0,
                      double.infinity,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const _MiudoLogoBadge(),
                      const SizedBox(height: 32),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 460),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.16),
                                ),
                              ),
                              child: const Text(
                                'GESTÃO DE RENDA MENSAL & FAMILIAR',
                                style: TextStyle(
                                  color: MiudoColors.emeraldBright,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 1.1,
                                ),
                              ),
                            ),
                            const SizedBox(height: 20),
                            const Text(
                              'Configure cada detalhe da sua renda para o mês inteiro.',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 36,
                                height: 1.15,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.8,
                              ),
                            ),
                            const SizedBox(height: 16),
                            Text(
                              'Crie o espaço da sua família em segundos, compartilhe o código de acesso e planejem juntos entradas, compromissos e metas mensais.',
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.78),
                                fontSize: 15.5,
                                height: 1.55,
                              ),
                            ),
                            const SizedBox(height: 32),
                            const _HeroFeatureRow(
                              icon: Icons.family_restroom_rounded,
                              title: 'Família conectada por código',
                              subtitle: 'Gere um código único ao criar sua conta ou entre na família já existente.',
                            ),
                            const SizedBox(height: 18),
                            const _HeroFeatureRow(
                              icon: Icons.calendar_month_rounded,
                              title: 'Mês sob medida',
                              subtitle: 'Estruture rendas, despesas fixas e objetivos mensais com clareza.',
                            ),
                            const SizedBox(height: 18),
                            const _HeroFeatureRow(
                              icon: Icons.bolt_rounded,
                              title: 'Sincronização em tempo real',
                              subtitle: 'Todos os membros acompanham atualizações instantaneamente.',
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 32),
                      Text(
                        'Miúdo • Finanças em família, sem complicação.',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.55),
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _MobileBrandHeader extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(
        24,
        MediaQuery.paddingOf(context).top + 24,
        24,
        48,
      ),
      decoration: const BoxDecoration(color: MiudoColors.forestDark),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _MiudoLogoBadge(),
          const SizedBox(height: 18),
          const Text(
            'Sua renda do mês, organizada em família.',
            style: TextStyle(
              color: Colors.white,
              fontSize: 24,
              height: 1.2,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.4,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Crie uma família nova ou conecte-se com um código de convite.',
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.78),
              fontSize: 14,
            ),
          ),
        ],
      ),
    );
  }
}

class _MiudoLogoBadge extends StatelessWidget {
  const _MiudoLogoBadge();

  @override
  Widget build(BuildContext context) {
    return const MiudoLogo(size: 40, wordmarkColor: Colors.white);
  }
}

class _HeroFeatureRow extends StatelessWidget {
  const _HeroFeatureRow({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, color: MiudoColors.emeraldBright, size: 20),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                  fontSize: 15,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.7),
                  fontSize: 13.5,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
