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
        _RulesCard(family: family, onEdit: isOwner ? onEditFamily : null),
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
                color: Color(0xFFA7F3D0),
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
              color: const Color(0xFF031D16).withValues(alpha: 0.65),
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
                        foregroundColor: const Color(0xFF032219),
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
  const _RulesCard({required this.family, this.onEdit});

  final Family family;
  final VoidCallback? onEdit;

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
          ],
        ),
      ),
    );
  }
}
