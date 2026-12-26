import 'package:flutter/material.dart';

import '../models/family.dart';
import '../models/user_profile.dart';
import '../services/auth_family_service.dart';
import '../theme/miudo_theme.dart';
import '../utils/avatar_helper.dart';
import '../utils/currency_utils.dart';
import '../widgets/miudo_avatar.dart';

enum OnboardingStepType {
  userProfile,
  familyFinancials,
}

class OnboardingScreen extends StatelessWidget {
  const OnboardingScreen({
    super.key,
    required this.repository,
    required this.profile,
    required this.family,
    required this.step,
    this.isEditing = false,
  });

  final AuthFamilyRepository repository;
  final UserProfile profile;
  final Family family;
  final OnboardingStepType step;
  final bool isEditing;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final showTwoStepProgress = !isEditing && profile.isOwner;
    final currentStepIndex = step == OnboardingStepType.userProfile ? 1 : 2;

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 66,
        title: Text(
          isEditing
              ? (step == OnboardingStepType.userProfile
                  ? 'Editar Meu Perfil'
                  : 'Configuração da Família')
              : 'Configuração Inicial',
          style: const TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 18,
          ),
        ),
        actions: [
          if (!isEditing)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: TextButton.icon(
                onPressed: () => repository.signOut(),
                icon: const Icon(Icons.logout_rounded, size: 18),
                label: const Text('Sair'),
              ),
            ),
        ],
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 36),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 580),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (showTwoStepProgress) ...[
                  _WizardProgressHeader(
                    currentStep: currentStepIndex,
                    totalSteps: 2,
                    isDark: isDark,
                  ),
                  const SizedBox(height: 18),
                ],
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 240),
                  child: step == OnboardingStepType.userProfile
                      ? _ProfileSetupCard(
                          key: const ValueKey('profile_setup_card'),
                          repository: repository,
                          profile: profile,
                          needsFamilyStepNext:
                              !isEditing && profile.isOwner && !family.setupCompleted,
                          isEditing: isEditing,
                          onSavedInEditMode: isEditing
                              ? () => Navigator.of(context).maybePop()
                              : null,
                        )
                      : _FamilyFinancialSetupCard(
                          key: const ValueKey('family_financial_setup_card'),
                          repository: repository,
                          profile: profile,
                          family: family,
                          isEditing: isEditing,
                          onSavedInEditMode: isEditing
                              ? () => Navigator.of(context).maybePop()
                              : null,
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _WizardProgressHeader extends StatelessWidget {
  const _WizardProgressHeader({
    required this.currentStep,
    required this.totalSteps,
    required this.isDark,
  });

  final int currentStep;
  final int totalSteps;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final accent = isDark ? MiudoColors.emeraldBright : MiudoColors.emerald;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      decoration: BoxDecoration(
        color: isDark ? MiudoColors.cardDark : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark ? MiudoColors.borderDark : MiudoColors.borderLight,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  currentStep == 1
                      ? 'Etapa 1 de $totalSteps • Seu Perfil & Renda'
                      : 'Etapa 2 de $totalSteps • Regras da Família',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13.5,
                    color: accent,
                  ),
                ),
              ),
              Text(
                '$currentStep/$totalSteps',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 13,
                  color: isDark
                      ? MiudoColors.textSecondaryDark
                      : MiudoColors.textSecondaryLight,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              for (var i = 1; i <= totalSteps; i++) ...[
                if (i > 1) const SizedBox(width: 8),
                Expanded(
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    height: 6,
                    decoration: BoxDecoration(
                      color: i <= currentStep
                          ? accent
                          : (isDark
                              ? const Color(0xFF1E293B)
                              : const Color(0xFFE2E8F0)),
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _ProfileSetupCard extends StatefulWidget {
  const _ProfileSetupCard({
    super.key,
    required this.repository,
    required this.profile,
    required this.needsFamilyStepNext,
    required this.isEditing,
    this.onSavedInEditMode,
  });

  final AuthFamilyRepository repository;
  final UserProfile profile;
  final bool needsFamilyStepNext;
  final bool isEditing;
  final VoidCallback? onSavedInEditMode;

  @override
  State<_ProfileSetupCard> createState() => _ProfileSetupCardState();
}

class _ProfileSetupCardState extends State<_ProfileSetupCard> {
  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _nameController;
  late final TextEditingController _deviceNameController;
  late final TextEditingController _whatsappController;
  late final TextEditingController _incomeController;
  late final TextEditingController _workDaysController;
  late final TextEditingController _paydayMonthController;

  late String _photoBase64;
  late IncomeFrequency _frequency;
  late int _paydayOfWeek;
  bool _isPickingPhoto = false;
  bool _isSaving = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    final firstName = widget.profile.name.trim().split(RegExp(r'\s+')).first;
    final defaultDevice = widget.profile.deviceName.trim().isNotEmpty
        ? widget.profile.deviceName
        : '${AuthFamilyService.suggestedDeviceLabel()} de $firstName';

    _nameController = TextEditingController(text: widget.profile.name);
    _deviceNameController = TextEditingController(text: defaultDevice);
    _whatsappController =
        TextEditingController(text: widget.profile.whatsappPhone);
    _incomeController = TextEditingController(
      text: widget.profile.incomeCents > 0
          ? CurrencyUtils.formatCents(widget.profile.incomeCents)
          : '',
    );
    _workDaysController = TextEditingController(
      text: widget.profile.workDaysPerPeriod > 0
          ? '${widget.profile.workDaysPerPeriod}'
          : '',
    );
    _paydayMonthController = TextEditingController(
      text: widget.profile.paydayOfMonth > 0
          ? '${widget.profile.paydayOfMonth}'
          : '',
    );
    _photoBase64 = widget.profile.photoBase64;
    _frequency = widget.profile.incomeFrequency;
    _paydayOfWeek = widget.profile.paydayOfWeek;

    void refresh() {
      if (mounted) {
        setState(() {});
      }
    }

    _incomeController.addListener(refresh);
    _workDaysController.addListener(refresh);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _deviceNameController.dispose();
    _whatsappController.dispose();
    _incomeController.dispose();
    _workDaysController.dispose();
    _paydayMonthController.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto() async {
    if (_isPickingPhoto || _isSaving) {
      return;
    }
    setState(() {
      _isPickingPhoto = true;
      _errorMessage = null;
    });
    try {
      final base64Img = await AvatarHelper.pickAndCompressAvatar();
      if (base64Img != null && mounted) {
        setState(() => _photoBase64 = base64Img);
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _errorMessage =
              'Não foi possível carregar essa imagem. Tente outro arquivo.',
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isPickingPhoto = false);
      }
    }
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    setState(() => _errorMessage = null);

    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    final incomeCents = CurrencyUtils.parseToCents(_incomeController.text);
    if (_frequency != IncomeFrequency.variable && incomeCents <= 0) {
      setState(
        () => _errorMessage = 'Informe um valor de renda maior que zero.',
      );
      return;
    }

    setState(() => _isSaving = true);
    try {
      await widget.repository.saveUserProfileSetup(
        currentProfile: widget.profile,
        deviceName: _deviceNameController.text,
        photoBase64: _photoBase64,
        incomeFrequency: _frequency,
        incomeCents: incomeCents,
        updatedName: _nameController.text,
        whatsappPhone: _whatsappController.text,
        workDaysPerPeriod: int.tryParse(_workDaysController.text.trim()) ?? 0,
        paydayOfWeek: _frequency == IncomeFrequency.weekly ? _paydayOfWeek : 0,
        paydayOfMonth: _frequency == IncomeFrequency.monthly
            ? (int.tryParse(_paydayMonthController.text.trim()) ?? 0)
                .clamp(0, 31)
            : 0,
      );
      widget.onSavedInEditMode?.call();
    } on AuthFamilyException catch (e) {
      if (mounted) {
        setState(() => _errorMessage = e.message);
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _errorMessage =
              'Ocorreu um erro ao salvar seu perfil. Tente novamente.',
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = isDark ? MiudoColors.emeraldBright : MiudoColors.emerald;
    final typedCents = CurrencyUtils.parseToCents(_incomeController.text);
    final equivalentCents = _frequency == IncomeFrequency.monthly
        ? CurrencyUtils.toWeeklyCents(typedCents, IncomeFrequency.monthly)
        : CurrencyUtils.toMonthlyCents(typedCents, IncomeFrequency.weekly);
    final uidPreview = widget.profile.uid.length > 10
        ? '${widget.profile.uid.substring(0, 10)}…'
        : widget.profile.uid;

    return Container(
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        color: isDark ? MiudoColors.cardDark : MiudoColors.cardLight,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(
          color: isDark ? MiudoColors.borderDark : MiudoColors.borderLight,
        ),
        boxShadow: [
          if (!isDark)
            BoxShadow(
              color: const Color(0xFF0F172A).withValues(alpha: 0.05),
              blurRadius: 28,
              offset: const Offset(0, 10),
            ),
        ],
      ),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.isEditing
                  ? 'Atualize suas informações'
                  : 'Configure seu perfil no Miúdo',
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.4,
                  ),
            ),
            const SizedBox(height: 6),
            Text(
              'Adicione sua foto, identifique este dispositivo e defina como você recebe sua renda para padronizar seu mês.',
              style: TextStyle(
                fontSize: 14,
                height: 1.45,
                color: isDark
                    ? MiudoColors.textSecondaryDark
                    : MiudoColors.textSecondaryLight,
              ),
            ),
            const SizedBox(height: 24),
            if (_errorMessage != null) ...[
              _OnboardingErrorBox(message: _errorMessage!),
              const SizedBox(height: 18),
            ],

            // 1. Foto de Perfil
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: isDark
                    ? const Color(0xFF0F1926)
                    : const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color:
                      isDark ? MiudoColors.borderDark : MiudoColors.borderLight,
                ),
              ),
              child: Wrap(
                spacing: 16,
                runSpacing: 14,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  GestureDetector(
                    onTap: _pickPhoto,
                    child: Stack(
                      children: [
                        MiudoAvatar(
                          initials: widget.profile.initials,
                          photoBase64: _photoBase64,
                          radius: 36,
                        ),
                        Positioned(
                          right: 0,
                          bottom: 0,
                          child: Container(
                            padding: const EdgeInsets.all(6),
                            decoration: BoxDecoration(
                              color: accent,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: isDark
                                    ? MiudoColors.cardDark
                                    : Colors.white,
                                width: 2,
                              ),
                            ),
                            child: Icon(
                              Icons.camera_alt_rounded,
                              size: 14,
                              color: isDark
                                  ? MiudoColors.onEmeraldDark
                                  : Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 360),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Foto de perfil (opcional)',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 14.5,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          'Visível para os membros da sua família.',
                          style: TextStyle(
                            fontSize: 12.6,
                            color: isDark
                                ? MiudoColors.textSecondaryDark
                                : MiudoColors.textSecondaryLight,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 10,
                          runSpacing: 8,
                          children: [
                            OutlinedButton.icon(
                              key: const ValueKey('pick_profile_photo_button'),
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size(0, 38),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 8,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              onPressed:
                                  (_isPickingPhoto || _isSaving) ? null : _pickPhoto,
                              icon: _isPickingPhoto
                                  ? const SizedBox(
                                      width: 15,
                                      height: 15,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Icon(
                                      Icons.photo_library_outlined,
                                      size: 17,
                                    ),
                              label: Text(
                                _photoBase64.isEmpty
                                    ? 'Escolher foto'
                                    : 'Trocar foto',
                                style: const TextStyle(fontSize: 13),
                              ),
                            ),
                            if (_photoBase64.isNotEmpty)
                              TextButton(
                                onPressed: _isSaving
                                    ? null
                                    : () => setState(() => _photoBase64 = ''),
                                child: const Text(
                                  'Remover',
                                  style: TextStyle(fontSize: 13),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            if (widget.isEditing) ...[
              const SizedBox(height: 18),
              TextFormField(
                controller: _nameController,
                textCapitalization: TextCapitalization.words,
                enabled: !_isSaving,
                decoration: const InputDecoration(
                  labelText: 'Seu nome',
                  prefixIcon: Icon(Icons.person_outline_rounded),
                ),
                validator: (v) =>
                    (v?.trim().isEmpty ?? true) ? 'Informe seu nome.' : null,
              ),
            ],
            const SizedBox(height: 16),
            TextFormField(
              key: const ValueKey('whatsapp_phone_field'),
              controller: _whatsappController,
              keyboardType: TextInputType.phone,
              enabled: !_isSaving,
              decoration: const InputDecoration(
                labelText: 'WhatsApp para assistente IA (opcional)',
                hintText: 'Ex.: 5511999998888 (com DDI 55 + DDD)',
                prefixIcon: Icon(Icons.chat_outlined),
              ),
            ),

            const SizedBox(height: 20),

            // 2. Nome do Dispositivo vinculado ao Firebase UID
            Row(
              children: [
                Icon(Icons.devices_rounded, size: 19, color: accent),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Identificação deste Dispositivo',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14.5,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            TextFormField(
              key: const ValueKey('profile_device_name_field'),
              controller: _deviceNameController,
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.next,
              enabled: !_isSaving,
              decoration: const InputDecoration(
                labelText: 'Nome do dispositivo',
                hintText: 'Ex.: iPhone do Leo, PC Casa, Samsung Mariana',
                prefixIcon: Icon(Icons.smartphone_rounded),
              ),
              validator: (value) {
                final trimmed = value?.trim() ?? '';
                if (trimmed.isEmpty) {
                  return 'Dê um nome para identificar este dispositivo.';
                }
                if (trimmed.length < 2) {
                  return 'Digite pelo menos 2 caracteres.';
                }
                return null;
              },
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final suggestion in const [
                  'Meu Celular',
                  'PC Casa',
                  'Notebook Trabalho',
                ])
                  ActionChip(
                    label: Text(
                      suggestion,
                      style: const TextStyle(fontSize: 12),
                    ),
                    visualDensity: VisualDensity.compact,
                    onPressed: _isSaving
                        ? null
                        : () => setState(() {
                              _deviceNameController.text = suggestion;
                            }),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Icon(
                  Icons.notifications_active_outlined,
                  size: 15,
                  color: isDark
                      ? MiudoColors.textSecondaryDark
                      : MiudoColors.textSecondaryLight,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Vinculado ao seu ID Firebase ($uidPreview) para envio de notificações push no futuro.',
                    style: TextStyle(
                      fontSize: 12,
                      color: isDark
                          ? MiudoColors.textSecondaryDark
                          : MiudoColors.textSecondaryLight,
                    ),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 24),

            // 3. Renda Mensal ou Semanal
            Row(
              children: [
                Icon(Icons.payments_outlined, size: 19, color: accent),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Padrão da sua Renda',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14.5,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: _FrequencyChoiceTile(
                    key: const ValueKey('freq_monthly_option'),
                    selected: _frequency == IncomeFrequency.monthly,
                    title: 'Renda Mensal',
                    subtitle: 'Recebo por mês',
                    icon: Icons.calendar_month_rounded,
                    onTap: _isSaving
                        ? null
                        : () => setState(
                              () => _frequency = IncomeFrequency.monthly,
                            ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _FrequencyChoiceTile(
                    key: const ValueKey('freq_weekly_option'),
                    selected: _frequency == IncomeFrequency.weekly,
                    title: 'Renda Semanal',
                    subtitle: 'Recebo por semana',
                    icon: Icons.date_range_rounded,
                    onTap: _isSaving
                        ? null
                        : () => setState(
                              () => _frequency = IncomeFrequency.weekly,
                            ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            _FrequencyChoiceTile(
              key: const ValueKey('freq_variable_option'),
              selected: _frequency == IncomeFrequency.variable,
              title: 'Renda Variável (Autônomo / Serviços)',
              subtitle:
                  'Não tenho valor fixo — informo cada recebimento e o app planeja na hora',
              icon: Icons.bolt_rounded,
              onTap: _isSaving
                  ? null
                  : () => setState(
                        () => _frequency = IncomeFrequency.variable,
                      ),
            ),
            const SizedBox(height: 14),
            TextFormField(
              key: const ValueKey('profile_income_field'),
              controller: _incomeController,
              keyboardType: TextInputType.number,
              textInputAction: TextInputAction.done,
              enabled: !_isSaving,
              inputFormatters: [BrlCurrencyInputFormatter()],
              onFieldSubmitted: (_) => _submit(),
              style: const TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 17,
              ),
              decoration: InputDecoration(
                labelText: _frequency == IncomeFrequency.variable
                    ? 'Média mensal estimada (opcional)'
                    : (_frequency == IncomeFrequency.monthly
                        ? 'Valor da renda mensal'
                        : 'Valor da renda semanal'),
                hintText: _frequency == IncomeFrequency.variable
                    ? 'R\$ 0,00 (opcional)'
                    : (_frequency == IncomeFrequency.monthly
                        ? 'R\$ 4.500,00'
                        : 'R\$ 1.100,00'),
                prefixIcon: const Icon(Icons.attach_money_rounded),
              ),
              validator: (value) {
                if (_frequency == IncomeFrequency.variable) {
                  return null;
                }
                final cents = CurrencyUtils.parseToCents(value ?? '');
                if (cents <= 0) {
                  return 'Informe o valor da sua renda.';
                }
                return null;
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              key: const ValueKey('profile_work_days_field'),
              controller: _workDaysController,
              keyboardType: TextInputType.number,
              enabled: !_isSaving,
              decoration: InputDecoration(
                labelText: _frequency == IncomeFrequency.monthly
                    ? 'Dias trabalhados no mês (opcional)'
                    : 'Dias trabalhados na semana (opcional)',
                hintText: _frequency == IncomeFrequency.monthly
                    ? 'Ex.: 22'
                    : 'Ex.: 5 ou 6',
                prefixIcon: const Icon(Icons.work_history_outlined),
              ),
              validator: (v) {
                final raw = (v ?? '').trim();
                if (raw.isEmpty) return null;
                final maxDays = _frequency == IncomeFrequency.monthly ? 31 : 7;
                final d = int.tryParse(raw);
                if (d == null || d < 1 || d > maxDays) {
                  return 'Informe entre 1 e $maxDays dias.';
                }
                return null;
              },
            ),
            if (typedCents > 0 &&
                (int.tryParse(_workDaysController.text.trim()) ?? 0) > 0) ...[
              const SizedBox(height: 8),
              Builder(
                builder: (context) {
                  final days = int.parse(_workDaysController.text.trim());
                  final daily = (typedCents / days).round();
                  return Text(
                    'Valor por dia trabalhado: ${CurrencyUtils.formatCents(daily)}/dia (usado para descontar dias de falta no planejamento)',
                    style: TextStyle(
                      fontSize: 12.2,
                      fontWeight: FontWeight.w600,
                      color: accent,
                    ),
                  );
                },
              ),
            ],
            if (_frequency == IncomeFrequency.weekly) ...[
              const SizedBox(height: 16),
              Text(
                'Dia da semana que você recebe (opcional)',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: isDark
                      ? MiudoColors.textSecondaryDark
                      : MiudoColors.textSecondaryLight,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Evita agendar contas para uma semana em que seu salário só cai depois do vencimento.',
                style: TextStyle(
                  fontSize: 12,
                  color: isDark
                      ? MiudoColors.textSecondaryDark
                      : MiudoColors.textSecondaryLight,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final entry in const <(int, String)>[
                    (1, 'Seg'),
                    (2, 'Ter'),
                    (3, 'Qua'),
                    (4, 'Qui'),
                    (5, 'Sex'),
                    (6, 'Sáb'),
                    (7, 'Dom'),
                  ])
                    ChoiceChip(
                      label: Text(entry.$2),
                      selected: _paydayOfWeek == entry.$1,
                      onSelected: _isSaving
                          ? null
                          : (sel) => setState(
                                () => _paydayOfWeek = sel ? entry.$1 : 0,
                              ),
                    ),
                ],
              ),
            ] else if (_frequency == IncomeFrequency.monthly) ...[
              const SizedBox(height: 14),
              TextFormField(
                key: const ValueKey('profile_payday_month_field'),
                controller: _paydayMonthController,
                keyboardType: TextInputType.number,
                enabled: !_isSaving,
                decoration: const InputDecoration(
                  labelText: 'Dia do mês que você recebe (opcional)',
                  hintText: 'Ex.: 5',
                  prefixIcon: Icon(Icons.event_available_outlined),
                ),
              ),
            ],
            if (typedCents > 0) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 11,
                ),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: isDark ? 0.12 : 0.08),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: accent.withValues(alpha: 0.25)),
                ),
                child: Row(
                  children: [
                    Icon(Icons.sync_alt_rounded, size: 18, color: accent),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _frequency == IncomeFrequency.monthly
                            ? 'Equivalência padronizada: ≈ ${CurrencyUtils.formatCents(equivalentCents)} por semana'
                            : 'Equivalência padronizada: ≈ ${CurrencyUtils.formatCents(equivalentCents)} por mês',
                        style: TextStyle(
                          fontSize: 12.8,
                          fontWeight: FontWeight.w600,
                          color: isDark
                              ? MiudoColors.emeraldBright
                              : MiudoColors.emeraldDeep,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],

            const SizedBox(height: 26),
            FilledButton(
              key: const ValueKey('save_profile_setup_button'),
              onPressed: _isSaving ? null : _submit,
              child: _isSaving
                  ? const SizedBox(
                      width: 22,
                      height: 22,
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
                            widget.isEditing
                                ? 'Salvar alterações'
                                : (widget.needsFamilyStepNext
                                    ? 'Continuar para conta da família'
                                    : 'Concluir meu perfil'),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Icon(
                          widget.isEditing
                              ? Icons.check_rounded
                              : Icons.arrow_forward_rounded,
                          size: 19,
                        ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FamilyFinancialSetupCard extends StatefulWidget {
  const _FamilyFinancialSetupCard({
    super.key,
    required this.repository,
    required this.profile,
    required this.family,
    required this.isEditing,
    this.onSavedInEditMode,
  });

  final AuthFamilyRepository repository;
  final UserProfile profile;
  final Family family;
  final bool isEditing;
  final VoidCallback? onSavedInEditMode;

  @override
  State<_FamilyFinancialSetupCard> createState() =>
      _FamilyFinancialSetupCardState();
}

class _FamilyFinancialSetupCardState extends State<_FamilyFinancialSetupCard> {
  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _emergencyController;
  late final TextEditingController _groceryController;
  late final TextEditingController _minWeeklyFreeController;

  bool _isSaving = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _emergencyController = TextEditingController(
      text: widget.family.emergencyReserveMonthlyCents > 0
          ? CurrencyUtils.formatCents(
              widget.family.emergencyReserveMonthlyCents,
            )
          : '',
    );
    _groceryController = TextEditingController(
      text: widget.family.groceryBudgetMonthlyCents > 0
          ? CurrencyUtils.formatCents(widget.family.groceryBudgetMonthlyCents)
          : '',
    );
    _minWeeklyFreeController = TextEditingController(
      text: widget.family.minWeeklyFreeCents > 0
          ? CurrencyUtils.formatCents(widget.family.minWeeklyFreeCents)
          : '',
    );

    void rebuild() {
      if (mounted) {
        setState(() {});
      }
    }

    _emergencyController.addListener(rebuild);
    _groceryController.addListener(rebuild);
    _minWeeklyFreeController.addListener(rebuild);
  }

  @override
  void dispose() {
    _emergencyController.dispose();
    _groceryController.dispose();
    _minWeeklyFreeController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    setState(() => _errorMessage = null);

    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    final emergencyCents =
        CurrencyUtils.parseToCents(_emergencyController.text);
    final groceryCents = CurrencyUtils.parseToCents(_groceryController.text);
    final minWeeklyCents =
        CurrencyUtils.parseToCents(_minWeeklyFreeController.text);

    setState(() => _isSaving = true);
    try {
      await widget.repository.saveFamilyFinancialSetup(
        familyId: widget.family.id,
        emergencyReserveMonthlyCents: emergencyCents,
        groceryBudgetMonthlyCents: groceryCents,
        minWeeklyFreeCents: minWeeklyCents,
      );
      widget.onSavedInEditMode?.call();
    } on AuthFamilyException catch (e) {
      if (mounted) {
        setState(() => _errorMessage = e.message);
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _errorMessage =
              'Não foi possível salvar os parâmetros da família.',
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final emergencyCents =
        CurrencyUtils.parseToCents(_emergencyController.text);
    final groceryCents = CurrencyUtils.parseToCents(_groceryController.text);
    final minWeeklyCents =
        CurrencyUtils.parseToCents(_minWeeklyFreeController.text);
    final minMonthlyFreeEquivalent = CurrencyUtils.toMonthlyCents(
      minWeeklyCents,
      IncomeFrequency.weekly,
    );
    final totalPlannedMonthly =
        emergencyCents + groceryCents + minMonthlyFreeEquivalent;

    return Container(
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        color: isDark ? MiudoColors.cardDark : MiudoColors.cardLight,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(
          color: isDark ? MiudoColors.borderDark : MiudoColors.borderLight,
        ),
        boxShadow: [
          if (!isDark)
            BoxShadow(
              color: const Color(0xFF0F172A).withValues(alpha: 0.05),
              blurRadius: 28,
              offset: const Offset(0, 10),
            ),
        ],
      ),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              alignment: Alignment.centerLeft,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.workspace_premium_rounded,
                    size: 18,
                    color: MiudoColors.goldAccent,
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      'Criador da ${widget.family.name}',
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                        color: Color(0xFFD97706),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Configure a base financeira da família',
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.4,
                  ),
            ),
            const SizedBox(height: 6),
            Text(
              'Defina os três pilares que protegem o orçamento mensal e garantem fôlego semanal para toda a família.',
              style: TextStyle(
                fontSize: 14,
                height: 1.45,
                color: isDark
                    ? MiudoColors.textSecondaryDark
                    : MiudoColors.textSecondaryLight,
              ),
            ),
            const SizedBox(height: 22),
            if (_errorMessage != null) ...[
              _OnboardingErrorBox(message: _errorMessage!),
              const SizedBox(height: 18),
            ],

            // 1. Separação mensal de imprevisto
            _FinancialRuleFieldBlock(
              icon: Icons.health_and_safety_outlined,
              title: 'Separação mensal de imprevistos',
              description:
                  'Quanto a família separa todo mês para emergências e despesas inesperadas.',
              field: TextFormField(
                key: const ValueKey('family_emergency_field'),
                controller: _emergencyController,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.next,
                enabled: !_isSaving,
                inputFormatters: [BrlCurrencyInputFormatter()],
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 16.5,
                ),
                decoration: const InputDecoration(
                  labelText: 'Valor mensal para imprevistos',
                  hintText: 'R\$ 500,00',
                  prefixIcon: Icon(Icons.shield_outlined),
                ),
                validator: (value) {
                  if ((value ?? '').trim().isEmpty) {
                    return 'Informe o valor mensal para imprevistos (pode ser R\$ 0,00 se preferir).';
                  }
                  return null;
                },
              ),
            ),
            const SizedBox(height: 18),

            // 2. Valor de gasto no mercado
            _FinancialRuleFieldBlock(
              icon: Icons.shopping_cart_outlined,
              title: 'Valor de gasto no mercado',
              description:
                  'Meta mensal planejada para compras de mercado, feira e alimentação da casa.',
              field: TextFormField(
                key: const ValueKey('family_grocery_field'),
                controller: _groceryController,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.next,
                enabled: !_isSaving,
                inputFormatters: [BrlCurrencyInputFormatter()],
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 16.5,
                ),
                decoration: const InputDecoration(
                  labelText: 'Orçamento mensal de mercado',
                  hintText: 'R\$ 1.200,00',
                  prefixIcon: Icon(Icons.local_grocery_store_outlined),
                ),
                validator: (value) {
                  if (CurrencyUtils.parseToCents(value ?? '') <= 0) {
                    return 'Informe o valor planejado para mercado.';
                  }
                  return null;
                },
              ),
            ),
            const SizedBox(height: 18),

            // 3. Mínimo de valor que pode ficar livre por semana
            _FinancialRuleFieldBlock(
              icon: Icons.event_available_rounded,
              title: 'Mínimo livre por semana',
              description:
                  'Piso mínimo que precisa continuar livre a cada semana para o giro da família.',
              field: TextFormField(
                key: const ValueKey('family_min_weekly_field'),
                controller: _minWeeklyFreeController,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.done,
                enabled: !_isSaving,
                inputFormatters: [BrlCurrencyInputFormatter()],
                onFieldSubmitted: (_) => _submit(),
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 16.5,
                ),
                decoration: const InputDecoration(
                  labelText: 'Valor mínimo livre por semana',
                  hintText: 'R\$ 250,00',
                  prefixIcon: Icon(Icons.savings_outlined),
                ),
                validator: (value) {
                  if (CurrencyUtils.parseToCents(value ?? '') <= 0) {
                    return 'Informe o valor mínimo livre por semana.';
                  }
                  return null;
                },
              ),
            ),

            if (totalPlannedMonthly > 0) ...[
              const SizedBox(height: 20),
              _PlannedMonthlySummaryBanner(
                emergencyMonthlyCents: emergencyCents,
                groceryMonthlyCents: groceryCents,
                minMonthlyFreeEquivalentCents: minMonthlyFreeEquivalent,
                creatorMonthlyIncomeCents: widget.profile.monthlyIncomeCents,
                isDark: isDark,
              ),
            ],

            const SizedBox(height: 26),
            FilledButton(
              key: const ValueKey('save_family_setup_button'),
              onPressed: _isSaving ? null : _submit,
              child: _isSaving
                  ? const SizedBox(
                      width: 22,
                      height: 22,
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
                            widget.isEditing
                                ? 'Salvar configuração da família'
                                : 'Concluir configuração da família',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 8),
                        const Icon(Icons.check_circle_outline_rounded, size: 19),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FrequencyChoiceTile extends StatelessWidget {
  const _FrequencyChoiceTile({
    super.key,
    required this.selected,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.onTap,
  });

  final bool selected;
  final String title;
  final String subtitle;
  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = isDark ? MiudoColors.emeraldBright : MiudoColors.emerald;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: selected
              ? accent.withValues(alpha: isDark ? 0.16 : 0.08)
              : (isDark ? const Color(0xFF0F1926) : const Color(0xFFF8FAFC)),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected
                ? accent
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
                Icon(
                  icon,
                  size: 20,
                  color: selected
                      ? accent
                      : (isDark
                          ? MiudoColors.textSecondaryDark
                          : MiudoColors.textSecondaryLight),
                ),
                Icon(
                  selected
                      ? Icons.check_circle_rounded
                      : Icons.radio_button_unchecked_rounded,
                  size: 18,
                  color: selected
                      ? accent
                      : (isDark
                          ? const Color(0xFF475569)
                          : const Color(0xFFCBD5E1)),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              title,
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 13.8,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              style: TextStyle(
                fontSize: 12,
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

class _FinancialRuleFieldBlock extends StatelessWidget {
  const _FinancialRuleFieldBlock({
    required this.icon,
    required this.title,
    required this.description,
    required this.field,
  });

  final IconData icon;
  final String title;
  final String description;
  final Widget field;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = isDark ? MiudoColors.emeraldBright : MiudoColors.emerald;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 18, color: accent),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 14.5,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          description,
          style: TextStyle(
            fontSize: 12.6,
            color: isDark
                ? MiudoColors.textSecondaryDark
                : MiudoColors.textSecondaryLight,
          ),
        ),
        const SizedBox(height: 10),
        field,
      ],
    );
  }
}

class _PlannedMonthlySummaryBanner extends StatelessWidget {
  const _PlannedMonthlySummaryBanner({
    required this.emergencyMonthlyCents,
    required this.groceryMonthlyCents,
    required this.minMonthlyFreeEquivalentCents,
    required this.creatorMonthlyIncomeCents,
    required this.isDark,
  });

  final int emergencyMonthlyCents;
  final int groceryMonthlyCents;
  final int minMonthlyFreeEquivalentCents;
  final int creatorMonthlyIncomeCents;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final totalBaseCents = emergencyMonthlyCents +
        groceryMonthlyCents +
        minMonthlyFreeEquivalentCents;
    final accent = isDark ? MiudoColors.emeraldBright : MiudoColors.emerald;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: isDark ? 0.11 : 0.07),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: accent.withValues(alpha: 0.28)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.analytics_outlined, size: 18, color: accent),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Resumo mensal padronizado da família',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13.5,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            'Imprevistos + Mercado + Piso livre mensal (≈ 4,33 sem.): '
            '${CurrencyUtils.formatCents(totalBaseCents)}/mês',
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 13.5,
            ),
          ),
          if (creatorMonthlyIncomeCents > 0) ...[
            const SizedBox(height: 4),
            Text(
              totalBaseCents <= creatorMonthlyIncomeCents
                  ? 'Dentro da sua renda padronizada (${CurrencyUtils.formatCents(creatorMonthlyIncomeCents)}/mês) — além das rendas de outros membros que entrarem.'
                  : 'Acima da sua renda individual (${CurrencyUtils.formatCents(creatorMonthlyIncomeCents)}/mês) — será somado à renda dos demais membros da família.',
              style: TextStyle(
                fontSize: 12.3,
                height: 1.35,
                color: isDark
                    ? MiudoColors.textSecondaryDark
                    : MiudoColors.textSecondaryLight,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _OnboardingErrorBox extends StatelessWidget {
  const _OnboardingErrorBox({required this.message});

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
