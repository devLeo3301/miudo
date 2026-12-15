import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

/// Current installed app version & build number.
/// Bump these together with `version:` in `pubspec.yaml` when publishing a new APK.
const String kAppVersion = '1.1.0';
const int kAppBuildNumber = 2;

class AppReleaseInfo {
  const AppReleaseInfo({
    required this.latestVersion,
    required this.latestBuild,
    required this.apkUrl,
    this.releaseNotes = '',
    this.forceUpdate = false,
  });

  final String latestVersion;
  final int latestBuild;
  final String apkUrl;
  final String releaseNotes;
  final bool forceUpdate;

  bool get hasUpdate =>
      latestBuild > kAppBuildNumber && apkUrl.trim().isNotEmpty;

  factory AppReleaseInfo.fromMap(Map<String, dynamic> data) {
    return AppReleaseInfo(
      latestVersion: data['latestVersion'] as String? ?? kAppVersion,
      latestBuild: (data['latestBuild'] as num?)?.toInt() ?? kAppBuildNumber,
      apkUrl: data['apkUrl'] as String? ?? '',
      releaseNotes: data['releaseNotes'] as String? ?? '',
      forceUpdate: data['forceUpdate'] as bool? ?? false,
    );
  }
}

class AppUpdateService {
  AppUpdateService._();

  static final AppUpdateService instance = AppUpdateService._();

  Future<AppReleaseInfo?> fetchLatestRelease() async {
    try {
      final snap = await FirebaseFirestore.instance
          .collection('app_config')
          .doc('android_release')
          .get();
      if (!snap.exists || snap.data() == null) {
        return null;
      }
      return AppReleaseInfo.fromMap(snap.data()!);
    } catch (_) {
      return null;
    }
  }

  Future<void> checkAndPrompt(
    BuildContext context, {
    bool showUpToDateFeedback = false,
  }) async {
    if (WidgetsBinding.instance.runtimeType.toString().contains('Test')) {
      return;
    }
    final info = await fetchLatestRelease();
    if (!context.mounted) return;

    if (info == null || !info.hasUpdate) {
      if (showUpToDateFeedback) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Seu Miúdo já está atualizado (v$kAppVersion+$kAppBuildNumber).',
            ),
          ),
        );
      }
      return;
    }

    await showDialog<void>(
      context: context,
      barrierDismissible: !info.forceUpdate,
      builder: (dialogCtx) => PopScope(
        canPop: !info.forceUpdate,
        child: AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
          title: Text(
            'Nova versão v${info.latestVersion}',
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                info.releaseNotes.trim().isNotEmpty
                    ? info.releaseNotes.trim()
                    : 'Uma nova versão do Miúdo está disponível com melhorias e correções.',
                style: const TextStyle(fontSize: 13.8, height: 1.4),
              ),
              const SizedBox(height: 12),
              Text(
                'Versão atual: v$kAppVersion (build $kAppBuildNumber)',
                style: TextStyle(
                  fontSize: 12,
                  color: Theme.of(dialogCtx).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          actions: [
            if (!info.forceUpdate)
              TextButton(
                onPressed: () => Navigator.of(dialogCtx).pop(),
                child: const Text('Depois'),
              ),
            FilledButton.icon(
              onPressed: () async {
                final uri = Uri.tryParse(info.apkUrl.trim());
                if (uri != null) {
                  await launchUrl(uri, mode: LaunchMode.externalApplication);
                }
                if (dialogCtx.mounted && !info.forceUpdate) {
                  Navigator.of(dialogCtx).pop();
                }
              },
              icon: const Icon(Icons.system_update_rounded, size: 18),
              label: const Text('Atualizar agora'),
            ),
          ],
        ),
      ),
    );
  }
}
