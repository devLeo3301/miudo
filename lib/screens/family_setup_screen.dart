import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/auth_family_service.dart';
import '../theme/miudo_theme.dart';
import 'auth_screen.dart';

class FamilySetupScreen extends StatefulWidget {
  const FamilySetupScreen({
    super.key,
    required this.repository,
    required this.user,
  });

  final AuthFamilyRepository repository;
  final User user;

  @override
  State<FamilySetupScreen> createState() => _FamilySetupScreenState();
}

class _FamilySetupScreenState extends State<FamilySetupScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  final _familyNameController = TextEditingController();
  final _inviteCodeController = TextEditingController();

  FamilyRegistrationOption _option = FamilyRegistrationOption.createNew;
  bool _isLoading = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(
      text: widget.user.displayName ?? '',
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    _familyNameController.dispose();
    _inviteCodeController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    setState(() => _errorMessage = null);

    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    setState(() => _isLoading = true);
    try {
      final email = widget.user.email ?? '';
      if (_option == FamilyRegistrationOption.createNew) {
        await widget.repository.createFamilyForCurrentUser(
          name: _nameController.text,
          email: email,
          familyName: _familyNameController.text,
        );
      } else {
        await widget.repository.joinFamilyForCurrentUser(
          name: _nameController.text,
          email: email,
          inviteCode: _inviteCodeController.text,
        );
      }
    } on AuthFamilyException catch (e) {
      if (mounted) {
        setState(() => _errorMessage = e.message);
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _errorMessage =
              'Não foi possível concluir a configuração da família.',
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isCreate = _option == FamilyRegistrationOption.createNew;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Configurar Família',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        actions: [
          TextButton.icon(
            onPressed: _isLoading ? null : () => widget.repository.signOut(),
            icon: const Icon(Icons.logout_rounded, size: 18),
            label: const Text('Sair'),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Container(
              padding: const EdgeInsets.all(28),
              decoration: BoxDecoration(
                color: isDark ? MiudoColors.cardDark : MiudoColors.cardLight,
                borderRadius: BorderRadius.circular(28),
                border: Border.all(
                  color:
                      isDark ? MiudoColors.borderDark : MiudoColors.borderLight,
                ),
              ),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Falta só vincular sua família',
                      style:
                          Theme.of(context).textTheme.headlineSmall?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Escolha se deseja iniciar uma nova família (com código próprio) ou entrar usando o código de acesso de outra pessoa.',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: isDark
                                ? MiudoColors.textSecondaryDark
                                : MiudoColors.textSecondaryLight,
                          ),
                    ),
                    const SizedBox(height: 20),
                    if (_errorMessage != null) ...[
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Theme.of(context)
                              .colorScheme
                              .error
                              .withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Text(
                          _errorMessage!,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],
                    TextFormField(
                      controller: _nameController,
                      textCapitalization: TextCapitalization.words,
                      enabled: !_isLoading,
                      decoration: const InputDecoration(
                        labelText: 'Seu nome',
                        prefixIcon: Icon(Icons.person_outline_rounded),
                      ),
                      validator: (v) =>
                          (v?.trim().isEmpty ?? true) ? 'Informe seu nome.' : null,
                    ),
                    const SizedBox(height: 16),
                    SegmentedButton<FamilyRegistrationOption>(
                      segments: const [
                        ButtonSegment(
                          value: FamilyRegistrationOption.createNew,
                          icon: Icon(Icons.add_home_work_rounded),
                          label: Text('Criar família'),
                        ),
                        ButtonSegment(
                          value: FamilyRegistrationOption.joinWithCode,
                          icon: Icon(Icons.vpn_key_rounded),
                          label: Text('Usar código'),
                        ),
                      ],
                      selected: {_option},
                      onSelectionChanged: _isLoading
                          ? null
                          : (selection) {
                              setState(() {
                                _option = selection.first;
                                _errorMessage = null;
                              });
                            },
                    ),
                    const SizedBox(height: 16),
                    if (isCreate)
                      TextFormField(
                        controller: _familyNameController,
                        textCapitalization: TextCapitalization.words,
                        enabled: !_isLoading,
                        decoration: const InputDecoration(
                          labelText: 'Nome da família (opcional)',
                          hintText: 'Ex.: Família Silva',
                          prefixIcon: Icon(Icons.home_outlined),
                        ),
                      )
                    else
                      TextFormField(
                        controller: _inviteCodeController,
                        textCapitalization: TextCapitalization.characters,
                        enabled: !_isLoading,
                        maxLength: 12,
                        inputFormatters: [UpperCaseAlphanumericFormatter()],
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          letterSpacing: 3,
                        ),
                        decoration: InputDecoration(
                          labelText: 'Código da família',
                          hintText: 'EX: M8K4P2',
                          counterText: '',
                          prefixIcon: const Icon(Icons.key_rounded),
                          suffixIcon: IconButton(
                            tooltip: 'Colar código',
                            icon: const Icon(Icons.content_paste_rounded),
                            onPressed: _isLoading
                                ? null
                                : () async {
                                    final clip = await Clipboard.getData(
                                      Clipboard.kTextPlain,
                                    );
                                    final cleaned =
                                        AuthFamilyService.normalizeInviteCode(
                                      clip?.text ?? '',
                                    );
                                    if (cleaned.isNotEmpty) {
                                      setState(() {
                                        _inviteCodeController.text = cleaned;
                                      });
                                    }
                                  },
                          ),
                        ),
                        validator: (v) {
                          final cleaned =
                              AuthFamilyService.normalizeInviteCode(v ?? '');
                          if (cleaned.length < 6) {
                            return 'Digite um código válido (6 caracteres).';
                          }
                          return null;
                        },
                      ),
                    const SizedBox(height: 22),
                    FilledButton(
                      onPressed: _isLoading ? null : _submit,
                      child: _isLoading
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.4,
                                color: Colors.white,
                              ),
                            )
                          : Text(
                              isCreate
                                  ? 'Criar família e continuar'
                                  : 'Entrar na família',
                            ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
