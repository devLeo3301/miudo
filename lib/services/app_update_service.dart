import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

/// Current installed app version & build number.
/// Bump these together with `version:` in `pubspec.yaml` when publishing a new APK.
const String kAppVersion = '1.3.1';
const int kAppBuildNumber = 28;

/// GitHub repository hosting official APK releases.
const String kGitHubReleasesRepo = 'devLeo3301/miudo';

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

  bool get hasUpdate {
    if (apkUrl.trim().isEmpty) return false;
    if (latestBuild > 0 && latestBuild > kAppBuildNumber) return true;
    return _isVersionNewer(latestVersion, kAppVersion);
  }

  static bool _isVersionNewer(String candidate, String current) {
    List<int> parse(String raw) {
      final clean =
          raw.trim().replaceFirst(RegExp(r'^[vV]'), '').split('+').first;
      return clean
          .split('.')
          .map((part) => int.tryParse(part) ?? 0)
          .toList(growable: false);
    }

    final a = parse(candidate);
    final b = parse(current);
    final len = a.length > b.length ? a.length : b.length;
    for (var i = 0; i < len; i++) {
      final av = i < a.length ? a[i] : 0;
      final bv = i < b.length ? b[i] : 0;
      if (av > bv) return true;
      if (av < bv) return false;
    }
    return false;
  }

  factory AppReleaseInfo.fromMap(Map<String, dynamic> data) {
    return AppReleaseInfo(
      latestVersion: data['latestVersion'] as String? ?? kAppVersion,
      latestBuild: (data['latestBuild'] as num?)?.toInt() ?? 0,
      apkUrl: data['apkUrl'] as String? ?? '',
      releaseNotes: data['releaseNotes'] as String? ?? '',
      forceUpdate: data['forceUpdate'] as bool? ?? false,
    );
  }
}

class AppUpdateService {
  AppUpdateService._();

  static final AppUpdateService instance = AppUpdateService._();
  static const MethodChannel _channel = MethodChannel('miudo/app_updater');

  Future<AppReleaseInfo?> _fetchFromGitHub() async {
    if (kIsWeb) return null;
    try {
      final client = HttpClient()
        ..connectionTimeout = const Duration(seconds: 6);
      final req = await client.getUrl(
        Uri.parse(
          'https://api.github.com/repos/$kGitHubReleasesRepo/releases/latest',
        ),
      );
      req.headers.set('Accept', 'application/vnd.github+json');
      req.headers.set('User-Agent', 'MiudoApp/$kAppVersion');
      final res = await req.close();
      if (res.statusCode != 200) {
        client.close();
        return null;
      }
      final body = await res.transform(utf8.decoder).join();
      client.close();
      final json = jsonDecode(body) as Map<String, dynamic>;
      final tag = (json['tag_name'] as String? ?? '')
          .trim()
          .replaceFirst(RegExp(r'^[vV]'), '');
      final notes = (json['body'] as String? ?? '').trim();
      final assets = (json['assets'] as List<dynamic>? ?? const <dynamic>[]);
      String apkUrl = '';
      for (final a in assets) {
        if (a is Map<String, dynamic>) {
          final name = (a['name'] as String? ?? '').toLowerCase();
          final url = a['browser_download_url'] as String? ?? '';
          if (name.endsWith('.apk') && url.isNotEmpty) {
            apkUrl = url;
            break;
          }
        }
      }
      if (tag.isEmpty || apkUrl.isEmpty) return null;
      return AppReleaseInfo(
        latestVersion: tag,
        latestBuild: 0,
        apkUrl: apkUrl,
        releaseNotes: notes,
      );
    } catch (_) {
      return null;
    }
  }

  Future<AppReleaseInfo?> _fetchFromFirestore() async {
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

  Future<AppReleaseInfo?> fetchLatestRelease() async {
    final gh = await _fetchFromGitHub();
    if (gh != null && gh.hasUpdate) {
      return gh;
    }
    final fs = await _fetchFromFirestore();
    if (fs != null && fs.hasUpdate) {
      return fs;
    }
    return gh ?? fs;
  }

  Future<void> _downloadAndInstallApk(
    String url, {
    required void Function(double? progress) onProgress,
  }) async {
    if (kIsWeb || !Platform.isAndroid) {
      final uri = Uri.tryParse(url.trim());
      if (uri != null) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      }
      return;
    }

    final cacheDir = await _channel.invokeMethod<String>('getCacheDir');
    if (cacheDir == null || cacheDir.isEmpty) {
      throw Exception('Não foi possível acessar o cache local.');
    }

    final updatesDir = Directory('$cacheDir/updates');
    if (!updatesDir.existsSync()) {
      updatesDir.createSync(recursive: true);
    }
    final apkFile = File('${updatesDir.path}/miudo-update.apk');
    if (apkFile.existsSync()) {
      apkFile.deleteSync();
    }

    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15);
    try {
      final req = await client.getUrl(Uri.parse(url.trim()));
      req.headers.set('User-Agent', 'MiudoApp/$kAppVersion');
      final res = await req.close();
      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw Exception('Falha no download (HTTP ${res.statusCode}).');
      }
      final total = res.contentLength;
      var received = 0;
      final sink = apkFile.openWrite();
      await for (final chunk in res) {
        sink.add(chunk);
        received += chunk.length;
        if (total > 0) {
          onProgress((received / total).clamp(0.0, 1.0));
        } else {
          onProgress(null);
        }
      }
      await sink.flush();
      await sink.close();
    } finally {
      client.close();
    }

    await _channel.invokeMethod<bool>('installApk', <String, dynamic>{
      'path': apkFile.path,
    });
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
              'Seu Miúdo já está atualizado (v$kAppVersion).',
            ),
          ),
        );
      }
      return;
    }

    await showDialog<void>(
      context: context,
      barrierDismissible: !info.forceUpdate,
      builder: (dialogCtx) {
        var downloading = false;
        double? progress;
        String? error;

        return StatefulBuilder(
          builder: (ctx, setDialogState) => PopScope(
            canPop: !info.forceUpdate && !downloading,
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
                  if (downloading) ...[
                    ClipRRect(
                      borderRadius: BorderRadius.circular(99),
                      child: LinearProgressIndicator(
                        value: progress,
                        minHeight: 7,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      progress != null
                          ? 'Baixando atualização... ${(progress! * 100).round()}%'
                          : 'Baixando atualização...',
                      style: const TextStyle(
                        fontSize: 12.2,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ] else ...[
                    Text(
                      'Versão atual: v$kAppVersion',
                      style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                  if (error != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      error!,
                      style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(ctx).colorScheme.error,
                      ),
                    ),
                  ],
                ],
              ),
              actions: [
                if (!info.forceUpdate && !downloading)
                  TextButton(
                    onPressed: () => Navigator.of(dialogCtx).pop(),
                    child: const Text('Depois'),
                  ),
                FilledButton.icon(
                  onPressed: downloading
                      ? null
                      : () async {
                          setDialogState(() {
                            downloading = true;
                            progress = 0;
                            error = null;
                          });
                          try {
                            await _downloadAndInstallApk(
                              info.apkUrl,
                              onProgress: (p) {
                                if (dialogCtx.mounted) {
                                  setDialogState(() => progress = p);
                                }
                              },
                            );
                          } catch (_) {
                            // Fallback to browser download if native install fails.
                            final uri = Uri.tryParse(info.apkUrl.trim());
                            if (uri != null) {
                              await launchUrl(
                                uri,
                                mode: LaunchMode.externalApplication,
                              );
                            }
                            if (dialogCtx.mounted) {
                              setDialogState(() {
                                downloading = false;
                                error =
                                    'Abrimos o download pelo navegador como alternativa.';
                              });
                            }
                          }
                        },
                  icon: const Icon(Icons.system_update_rounded, size: 18),
                  label: Text(downloading ? 'Baixando...' : 'Atualizar agora'),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
