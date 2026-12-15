import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../theme/miudo_theme.dart';

class MiudoAvatar extends StatefulWidget {
  const MiudoAvatar({
    super.key,
    required this.initials,
    this.photoBase64 = '',
    this.radius = 22,
  });

  final String initials;
  final String photoBase64;
  final double radius;

  @override
  State<MiudoAvatar> createState() => _MiudoAvatarState();
}

class _MiudoAvatarState extends State<MiudoAvatar> {
  String _cachedBase64 = '';
  Uint8List? _decodedBytes;

  @override
  void initState() {
    super.initState();
    _syncBytes();
  }

  @override
  void didUpdateWidget(covariant MiudoAvatar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.photoBase64 != widget.photoBase64) {
      _syncBytes();
    }
  }

  void _syncBytes() {
    final raw = widget.photoBase64.trim();
    if (raw == _cachedBase64) {
      return;
    }
    _cachedBase64 = raw;
    if (raw.isEmpty) {
      _decodedBytes = null;
      return;
    }
    try {
      final payload = raw.contains(',') ? raw.split(',').last : raw;
      _decodedBytes = base64Decode(payload);
    } catch (_) {
      _decodedBytes = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = isDark ? MiudoColors.emeraldBright : MiudoColors.emerald;
    final bytes = _decodedBytes;

    if (bytes != null && bytes.isNotEmpty) {
      return CircleAvatar(
        radius: widget.radius,
        backgroundColor: accent.withValues(alpha: 0.14),
        backgroundImage: MemoryImage(bytes),
      );
    }

    return CircleAvatar(
      radius: widget.radius,
      backgroundColor: accent.withValues(alpha: 0.14),
      child: Text(
        widget.initials,
        style: TextStyle(
          color: accent,
          fontWeight: FontWeight.w800,
          fontSize: widget.radius * 0.66,
        ),
      ),
    );
  }
}
