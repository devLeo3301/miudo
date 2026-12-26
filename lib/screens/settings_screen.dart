import 'package:flutter/material.dart';

import '../models/family.dart';
import '../models/user_profile.dart';
import '../services/app_update_service.dart';
import '../theme/miudo_theme.dart';
import '../theme/theme_controller.dart';
import '../widgets/common.dart';
import '../widgets/miudo_avatar.dart';
import '../widgets/miudo_backdrop.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({
    super.key,
    required this.profile,
    required this.family,
    required this.themeController,
    required this.onEditProfile,
    required this.onOpenFamily,
    required this.onEditFamily,
    required this.onOpenTutorial,
    required this.onSignOut,
  });

  final UserProfile profile;
  final Family family;
  final ThemeController themeController;
  final VoidCallback onEditProfile;
  final VoidCallback onOpenFamily;
  final VoidCallback onEditFamily;
  final VoidCallback onOpenTutorial;
  final Future<void> Function() onSignOut;

  Future<void> _confirmSignOut(BuildContext context) async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final dangerColor = isDark ? MiudoColors.dangerDark : MiudoColors.dangerLight;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Sair da conta?'),
        content: const Text(
          'Você precisará entrar novamente para acessar o plano da família.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: dangerColor,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Sair'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await onSignOut();
      if (context.mounted) {
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardColor = isDark ? MiudoColors.cardDark : MiudoColors.cardLight;
    final borderColor = borderOf(context);
    final muted =
        isDark ? MiudoColors.textSecondaryDark : MiudoColors.textSecondaryLight;
    final dangerColor = isDark ? MiudoColors.dangerDark : MiudoColors.dangerLight;

    return MiudoAmbientBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          title: const Text('Configurações'),
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          children: [
            // Profile header
            Center(
              child: Column(
                children: [
                  Container(
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: MiudoColors.emerald,
                        width: 2,
                      ),
                    ),
                    child: MiudoAvatar(
                      initials: profile.initials,
                      photoBase64: profile.photoBase64,
                      radius: 38,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    profile.name,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: isDark
                          ? MiudoColors.inputDark
                          : MiudoColors.emeraldBright.withValues(alpha: 0.25),
                      borderRadius: BorderRadius.circular(MiudoRadii.pill),
                      border: Border.all(color: borderColor),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.groups_rounded,
                          size: 16,
                          color: MiudoColors.violetGlow,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          family.name,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 28),

            // Section: Conta & Família
            _SectionHeader(title: 'Conta & Família', muted: muted),
            const SizedBox(height: 8),
            _SettingsCard(
              color: cardColor,
              borderColor: borderColor,
              children: [
                _SettingsTile(
                  icon: Icons.person_outline_rounded,
                  title: 'Editar meu perfil',
                  onTap: () {
                    Navigator.of(context).pop();
                    onEditProfile();
                  },
                ),
                Divider(height: 1, color: borderColor),
                _SettingsTile(
                  key: const ValueKey('open_family_button'),
                  icon: Icons.groups_outlined,
                  title: 'Família e código',
                  onTap: () {
                    Navigator.of(context).pop();
                    onOpenFamily();
                  },
                ),
                if (profile.isOwner) ...[
                  Divider(height: 1, color: borderColor),
                  _SettingsTile(
                    icon: Icons.tune_rounded,
                    title: 'Parâmetros da família',
                    onTap: () {
                      Navigator.of(context).pop();
                      onEditFamily();
                    },
                  ),
                ],
              ],
            ),
            const SizedBox(height: 20),

            // Section: Preferências
            _SectionHeader(title: 'Preferências', muted: muted),
            const SizedBox(height: 8),
            _SettingsCard(
              color: cardColor,
              borderColor: borderColor,
              children: [
                AnimatedBuilder(
                  animation: themeController,
                  builder: (context, _) => _SettingsTile(
                    key: const ValueKey('theme_toggle_button'),
                    icon: themeController.isDark
                        ? Icons.dark_mode_rounded
                        : Icons.light_mode_rounded,
                    title: 'Tema escuro',
                    trailing: Switch(
                      value: themeController.isDark,
                      onChanged: (_) => themeController.toggle(),
                    ),
                    onTap: themeController.toggle,
                  ),
                ),
                Divider(height: 1, color: borderColor),
                _SettingsTile(
                  icon: Icons.menu_book_outlined,
                  title: 'Ver tutorial do app',
                  onTap: () {
                    Navigator.of(context).pop();
                    onOpenTutorial();
                  },
                ),
              ],
            ),
            const SizedBox(height: 20),

            // Section: App & Sessão
            _SectionHeader(title: 'App & Sessão', muted: muted),
            const SizedBox(height: 8),
            _SettingsCard(
              color: cardColor,
              borderColor: borderColor,
              children: [
                _SettingsTile(
                  icon: Icons.system_update_rounded,
                  title: 'Verificar atualizações',
                  onTap: () => AppUpdateService.instance.checkAndPrompt(
                    context,
                    showUpToDateFeedback: true,
                  ),
                ),
                Divider(height: 1, color: borderColor),
                _SettingsTile(
                  icon: Icons.logout_rounded,
                  title: 'Sair da conta',
                  iconColor: dangerColor,
                  titleColor: dangerColor,
                  showChevron: false,
                  onTap: () => _confirmSignOut(context),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title, required this.muted});

  final String title;
  final Color muted;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Text(
        title.toUpperCase(),
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.9,
          color: muted,
        ),
      ),
    );
  }
}

class _SettingsCard extends StatelessWidget {
  const _SettingsCard({
    required this.color,
    required this.borderColor,
    required this.children,
  });

  final Color color;
  final Color borderColor;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(MiudoRadii.lg),
        border: Border.all(color: borderColor),
      ),
      child: Column(children: children),
    );
  }
}

class _SettingsTile extends StatelessWidget {
  const _SettingsTile({
    super.key,
    required this.icon,
    required this.title,
    required this.onTap,
    this.iconColor,
    this.titleColor,
    this.trailing,
    this.showChevron = true,
  });

  final IconData icon;
  final String title;
  final VoidCallback onTap;
  final Color? iconColor;
  final Color? titleColor;
  final Widget? trailing;
  final bool showChevron;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(MiudoRadii.lg),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Icon(
              icon,
              size: 21,
              color: iconColor ?? MiudoColors.violetGlow,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                title,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: titleColor,
                ),
              ),
            ),
            if (trailing != null)
              trailing!
            else if (showChevron)
              const Icon(Icons.chevron_right_rounded, size: 20),
          ],
        ),
      ),
    );
  }
}
