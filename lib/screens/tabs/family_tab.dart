import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/family.dart';
import '../../services/auth_family_service.dart';
import '../../theme/miudo_theme.dart';
import '../../utils/currency_utils.dart';
import '../../widgets/common.dart';
import '../../widgets/miudo_avatar.dart';
import 'shell_data.dart';

class FamilyTab extends StatelessWidget {
  const FamilyTab({
    super.key,
    required this.data,
    required this.repository,
    required this.onEditFamily,
  });

  final ShellData data;
  final AuthFamilyRepository repository;
  final VoidCallback onEditFamily;

  Future<void> _copyCode(BuildContext context) async {
    final code = data.family.inviteCode;
    await Clipboard.setData(ClipboardData(text: code));
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Código $code copiado! Compartilhe com a família.'),
        ),
      );
    }
  }

  Future<void> _rename(BuildContext context) async {
    final family = data.family;
    final controller = TextEditingController(text: family.name);
    String? error;
    var saving = false;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
          title: const Text(
            'Renomear família',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
          content: TextField(
            controller: controller,
            autofocus: true,
            textCapitalization: TextCapitalization.words,
            decoration: InputDecoration(
              labelText: 'Nome da família',
              prefixIcon: const Icon(Icons.home_outlined),
              errorText: error,
            ),
          ),
          actions: [
            TextButton(
              onPressed: saving
                  ? null
                  : () => Navigator.of(dialogContext).pop(),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(110, 44)),
              onPressed: saving
                  ? null
                  : () async {
                      setDialogState(() {
                        saving = true;
                        error = null;
                      });
                      try {
                        await repository.updateFamilyName(
                          familyId: family.id,
                          inviteCode: family.inviteCode,
                          newName: controller.text,
                        );
                        if (dialogContext.mounted) {
                          Navigator.of(dialogContext).pop();
                        }
                      } on AuthFamilyException catch (e) {
                        setDialogState(() {
                          saving = false;
                          error = e.message;
                        });
                      }
                    },
              child: const Text('Salvar'),
            ),
          ],
        ),
      ),
    );
    controller.dispose();
  }

  Future<void> _openSplitEditor(BuildContext context) async {
    final family = data.family;
    final members = data.members;
    if (members.length < 2) return;

    var mode = family.isCustomSplit ? 'custom' : 'proportional';
    final percents = <String, int>{};
    if (family.isCustomSplit) {
      for (final m in members) {
        percents[m.uid] = family.memberSplitPercents[m.uid] ?? 0;
      }
    } else {
      final base = 100 ~/ members.length;
      var rem = 100 - (base * members.length);
      for (final m in members) {
        percents[m.uid] = base + (rem > 0 ? 1 : 0);
        if (rem > 0) rem--;
      }
    }
    var saving = false;

    String firstName(FamilyMember m) =>
        m.name.trim().split(RegExp(r'\s+')).first;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => StatefulBuilder(
        builder: (context, setSheetState) {
          final isDark = Theme.of(context).brightness == Brightness.dark;
          final bg = isDark ? MiudoColors.cardDark : Colors.white;
          final accent = accentOf(context);
          final totalPct =
              percents.values.fold<int>(0, (sum, v) => sum + v);
          final m0 = members[0];
          final m1 = members[1];

          void applyTwoMemberPreset(int p0, int p1) {
            setSheetState(() {
              mode = 'custom';
              percents[m0.uid] = p0;
              percents[m1.uid] = p1;
            });
          }

          return Container(
            padding: EdgeInsets.fromLTRB(
              22,
              14,
              22,
              MediaQuery.of(context).viewInsets.bottom + 24,
            ),
            decoration: BoxDecoration(
              color: bg,
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(24)),
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 38,
                      height: 4,
                      decoration: BoxDecoration(
                        color: borderOf(context),
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  const Text(
                    'Divisão das contas da família',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.3,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Escolha como as contas e caixinhas compartilhadas são divididas.',
                    style: TextStyle(fontSize: 13, color: mutedOf(context)),
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      ChoiceChip(
                        label: const Text('Padrão (proporcional)'),
                        selected: mode == 'proportional',
                        onSelected: (_) =>
                            setSheetState(() => mode = 'proportional'),
                      ),
                      if (members.length == 2) ...[
                        ChoiceChip(
                          label: const Text('50% / 50%'),
                          selected: mode == 'custom' &&
                              percents[m0.uid] == 50 &&
                              percents[m1.uid] == 50,
                          onSelected: (_) => applyTwoMemberPreset(50, 50),
                        ),
                        ChoiceChip(
                          label: Text(
                            '60% ${firstName(m0)} / 40% ${firstName(m1)}',
                          ),
                          selected: mode == 'custom' &&
                              percents[m0.uid] == 60 &&
                              percents[m1.uid] == 40,
                          onSelected: (_) => applyTwoMemberPreset(60, 40),
                        ),
                        ChoiceChip(
                          label: Text(
                            '40% ${firstName(m0)} / 60% ${firstName(m1)}',
                          ),
                          selected: mode == 'custom' &&
                              percents[m0.uid] == 40 &&
                              percents[m1.uid] == 60,
                          onSelected: (_) => applyTwoMemberPreset(40, 60),
                        ),
                        ChoiceChip(
                          label: Text(
                            '70% ${firstName(m0)} / 30% ${firstName(m1)}',
                          ),
                          selected: mode == 'custom' &&
                              percents[m0.uid] == 70 &&
                              percents[m1.uid] == 30,
                          onSelected: (_) => applyTwoMemberPreset(70, 30),
                        ),
                        ChoiceChip(
                          label: Text(
                            '30% ${firstName(m0)} / 70% ${firstName(m1)}',
                          ),
                          selected: mode == 'custom' &&
                              percents[m0.uid] == 30 &&
                              percents[m1.uid] == 70,
                          onSelected: (_) => applyTwoMemberPreset(30, 70),
                        ),
                      ],
                    ],
                  ),
                  if (mode == 'proportional') ...[
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.auto_awesome_rounded,
                              size: 18, color: accent),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'O Miúdo calcula automaticamente pela renda líquida de cada pessoa (já descontando contas individuais como aluguel), mantendo todos no positivo.',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: mutedOf(context),
                                height: 1.35,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ] else ...[
                    const SizedBox(height: 18),
                    if (members.length == 2) ...[
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            '${firstName(m0)}: ${percents[m0.uid] ?? 50}%',
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 14,
                            ),
                          ),
                          Text(
                            '${firstName(m1)}: ${percents[m1.uid] ?? 50}%',
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 14,
                            ),
                          ),
                        ],
                      ),
                      Slider(
                        value: (percents[m0.uid] ?? 50).toDouble(),
                        min: 0,
                        max: 100,
                        divisions: 20,
                        activeColor: accent,
                        label: '${percents[m0.uid] ?? 50}%',
                        onChanged: (v) {
                          final p0 = v.round();
                          setSheetState(() {
                            percents[m0.uid] = p0;
                            percents[m1.uid] = 100 - p0;
                          });
                        },
                      ),
                    ] else ...[
                      for (final m in members) ...[
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                firstName(m),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 14,
                                ),
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.remove_circle_outline),
                              onPressed: (percents[m.uid] ?? 0) >= 5
                                  ? () => setSheetState(() {
                                        percents[m.uid] =
                                            (percents[m.uid] ?? 0) - 5;
                                      })
                                  : null,
                            ),
                            SizedBox(
                              width: 44,
                              child: Text(
                                '${percents[m.uid] ?? 0}%',
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 14,
                                ),
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.add_circle_outline),
                              onPressed: (percents[m.uid] ?? 0) <= 95
                                  ? () => setSheetState(() {
                                        percents[m.uid] =
                                            (percents[m.uid] ?? 0) + 5;
                                      })
                                  : null,
                            ),
                          ],
                        ),
                      ],
                      if (totalPct != 100)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            'Total atual: $totalPct% (precisa somar 100%)',
                            style: const TextStyle(
                              color: kWarnColor,
                              fontWeight: FontWeight.w700,
                              fontSize: 12.5,
                            ),
                          ),
                        ),
                    ],
                  ],
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: saving ||
                              (mode == 'custom' && totalPct != 100)
                          ? null
                          : () async {
                              setSheetState(() => saving = true);
                              try {
                                await repository.updateFamilySplit(
                                  familyId: family.id,
                                  splitMode: mode,
                                  memberSplitPercents: mode == 'custom'
                                      ? percents
                                      : const <String, int>{},
                                );
                                if (sheetCtx.mounted) {
                                  Navigator.of(sheetCtx).pop();
                                }
                              } on AuthFamilyException catch (e) {
                                setSheetState(() => saving = false);
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(content: Text(e.message)),
                                  );
                                }
                              }
                            },
                      child: saving
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Text('Salvar divisão'),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final family = data.family;
    final isOwner = data.profile.isOwner;

    return TabPage(
      children: [
        const PageHeader(
          title: 'Família',
          subtitle:
              'Quem divide o mês com você e o código para convidar mais gente.',
        ),
        _InviteHero(
          family: family,
          memberCount: data.members.length,
          isOwner: isOwner,
          onCopy: () => _copyCode(context),
          onRename: () => _rename(context),
        ),
        const SizedBox(height: 16),
        _MembersCard(data: data),
        const SizedBox(height: 16),
        if (data.members.length > 1) ...[
          _SplitRatioCard(
            data: data,
            canEdit: isOwner,
            onEdit: () => _openSplitEditor(context),
          ),
          const SizedBox(height: 16),
        ],
        _RulesCard(
          family: family,
          onEdit: isOwner ? onEditFamily : null,
          onChangeNextMonthPercent: isOwner
              ? (pct) => repository.updateNextMonthReservePercent(
                    familyId: family.id,
                    percent: pct,
                  )
              : null,
        ),
      ],
    );
  }
}

class _InviteHero extends StatelessWidget {
  const _InviteHero({
    required this.family,
    required this.memberCount,
    required this.isOwner,
    required this.onCopy,
    required this.onRename,
  });

  final Family family;
  final int memberCount;
  final bool isOwner;
  final VoidCallback onCopy;
  final VoidCallback onRename;

  @override
  Widget build(BuildContext context) {
    final connected = family.memberIds.length > memberCount
        ? family.memberIds.length
        : memberCount;
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: MiudoColors.forestDark,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              '$connected ${connected == 1 ? 'membro conectado' : 'membros conectados'}',
              style: const TextStyle(
                color: MiudoColors.emeraldBright,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Flexible(
                child: Text(
                  family.name,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 26,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.5,
                  ),
                ),
              ),
              if (isOwner)
                IconButton(
                  tooltip: 'Editar nome da família',
                  onPressed: onRename,
                  icon: Icon(
                    Icons.edit_outlined,
                    size: 19,
                    color: Colors.white.withValues(alpha: 0.8),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: MiudoColors.onEmeraldDark.withValues(alpha: 0.65),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'CÓDIGO DA FAMÍLIA',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.66),
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.1,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 16,
                  runSpacing: 10,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    SelectableText(
                      family.inviteCode,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 30,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 6,
                      ),
                    ),
                    FilledButton.icon(
                      key: const ValueKey('copy_invite_code_button'),
                      style: FilledButton.styleFrom(
                        backgroundColor: MiudoColors.emeraldBright,
                        foregroundColor: MiudoColors.onEmeraldDark,
                        minimumSize: const Size(0, 44),
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                      ),
                      onPressed: onCopy,
                      icon: const Icon(Icons.copy_rounded, size: 17),
                      label: const Text('Copiar'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'Quem criar conta no Miúdo com este código entra na família.',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.72),
                    fontSize: 12.5,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MembersCard extends StatelessWidget {
  const _MembersCard({required this.data});

  final ShellData data;

  @override
  Widget build(BuildContext context) {
    final members = data.members;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SectionTitle(
              icon: Icons.people_alt_rounded,
              title: 'Membros da família',
            ),
            const SizedBox(height: 14),
            for (var i = 0; i < members.length; i++) ...[
              if (i > 0) Divider(height: 22, color: borderOf(context)),
              _MemberRow(
                member: members[i],
                isMe: members[i].uid == data.profile.uid,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _MemberRow extends StatelessWidget {
  const _MemberRow({required this.member, required this.isMe});

  final FamilyMember member;
  final bool isMe;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        MiudoAvatar(
          initials: member.initials,
          photoBase64: member.photoBase64,
          radius: 23,
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Flexible(
                    child: Text(
                      member.name,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 14.8,
                      ),
                    ),
                  ),
                  if (isMe) ...[
                    const SizedBox(width: 6),
                    Text(
                      '(você)',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: accentOf(context),
                      ),
                    ),
                  ],
                ],
              ),
              Text(
                member.email,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12.5, color: mutedOf(context)),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  if (member.deviceName.isNotEmpty)
                    MiniBadge(
                      text: member.deviceName,
                      icon: Icons.smartphone_rounded,
                    ),
                  if (member.incomeCents > 0)
                    MiniBadge(
                      text:
                          '${CurrencyUtils.formatCents(member.incomeCents)}${member.incomeFrequency.shortSuffix}',
                      icon: Icons.payments_outlined,
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        MiniBadge(
          text: member.isOwner ? 'Criador' : 'Membro',
          color: member.isOwner ? kWarnColor : accentOf(context),
        ),
      ],
    );
  }
}

class _RulesCard extends StatelessWidget {
  const _RulesCard({
    required this.family,
    this.onEdit,
    this.onChangeNextMonthPercent,
  });

  final Family family;
  final VoidCallback? onEdit;
  final ValueChanged<int>? onChangeNextMonthPercent;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(
                  child: SectionTitle(
                    icon: Icons.shield_outlined,
                    title: 'Parâmetros da família',
                  ),
                ),
                if (onEdit != null)
                  TextButton.icon(
                    onPressed: onEdit,
                    icon: const Icon(Icons.edit_outlined, size: 17),
                    label: const Text('Editar'),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            AmountRow(
              label: 'Separação mensal de imprevisto',
              cents: family.emergencyReserveMonthlyCents,
            ),
            AmountRow(
              label: 'Gasto no mercado',
              cents: family.groceryBudgetMonthlyCents,
            ),
            AmountRow(
              label: 'Mínimo livre por semana',
              cents: family.minWeeklyFreeCents,
            ),
            Divider(height: 24, color: borderOf(context)),
            Text(
              'Adiantamento do próximo mês',
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 13.8,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              family.nextMonthReservePercent == 0
                  ? 'Desativado — pagar uma conta não adianta valores do mês seguinte.'
                  : 'Adiantando ${family.nextMonthReservePercent}% após o vencimento/pagamento.',
              style: TextStyle(fontSize: 12.2, color: mutedOf(context)),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final pct in const <int>[0, 25, 50, 100])
                  ChoiceChip(
                    label: Text(pct == 0 ? 'Não adiantar (0%)' : '$pct%'),
                    selected: family.nextMonthReservePercent == pct,
                    onSelected: onChangeNextMonthPercent == null
                        ? null
                        : (_) => onChangeNextMonthPercent!(pct),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SplitRatioCard extends StatelessWidget {
  const _SplitRatioCard({
    required this.data,
    required this.canEdit,
    required this.onEdit,
  });

  final ShellData data;
  final bool canEdit;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final family = data.family;
    final accent = accentOf(context);

    String summary;
    if (!family.isCustomSplit) {
      summary = 'Padrão (proporcional à renda líquida)';
    } else {
      summary = data.members.map((m) {
        final first = m.name.trim().split(RegExp(r'\s+')).first;
        final pct = family.memberSplitPercents[m.uid] ?? 0;
        return '$first $pct%';
      }).join(' • ');
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(
                  child: SectionTitle(
                    icon: Icons.pie_chart_outline_rounded,
                    title: 'Divisão das contas',
                  ),
                ),
                if (canEdit)
                  TextButton.icon(
                    onPressed: onEdit,
                    icon: const Icon(Icons.tune_rounded, size: 17),
                    label: const Text('Alterar'),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                summary,
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 13.5,
                  color: accent,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
