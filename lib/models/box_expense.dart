import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

enum ExpenseCategory {
  saude('saude', 'Saúde / Remédios', 'Saúde', Icons.medication_rounded),
  mercado('mercado', 'Mercado', 'Mercado', Icons.shopping_cart_rounded),
  alimentacao(
    'alimentacao',
    'Alimentação',
    'Alimentação',
    Icons.restaurant_rounded,
  ),
  transporte(
    'transporte',
    'Transporte',
    'Transporte',
    Icons.directions_car_rounded,
  ),
  casa('casa', 'Casa / Conserto', 'Casa', Icons.home_repair_service_rounded),
  imprevisto(
    'imprevisto',
    'Imprevisto',
    'Imprevisto',
    Icons.warning_amber_rounded,
  ),
  lazer('lazer', 'Lazer', 'Lazer', Icons.beach_access_rounded),
  outros('outros', 'Outros', 'Outros', Icons.category_rounded);

  const ExpenseCategory(this.key, this.label, this.shortLabel, this.icon);

  final String key;
  final String label;
  final String shortLabel;
  final IconData icon;

  static ExpenseCategory fromToken(String raw) {
    final normalized = raw.trim().toLowerCase();
    for (final c in ExpenseCategory.values) {
      if (c.key == normalized ||
          c.shortLabel.toLowerCase() == normalized ||
          c.label.toLowerCase() == normalized) {
        return c;
      }
    }
    return ExpenseCategory.outros;
  }

  /// Encodes category inside the existing `description` field so records work
  /// with the deployed `box_expenses` Firestore schema (`max 300 chars`).
  static String encodeDescription(ExpenseCategory category, String note) {
    final cleanNote = note.trim();
    final combined =
        cleanNote.isEmpty ? '[${category.shortLabel}]' : '[${category.shortLabel}] $cleanNote';
    return combined.length <= 300 ? combined : combined.substring(0, 300);
  }

  static ({ExpenseCategory category, String note}) parseDescription(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      return (category: ExpenseCategory.outros, note: '');
    }
    final match = RegExp(r'^\[([^\]]+)\]\s*(.*)$').firstMatch(trimmed);
    if (match != null) {
      final token = match.group(1) ?? '';
      final note = (match.group(2) ?? '').trim();
      return (category: fromToken(token), note: note);
    }
    final lower = trimmed.toLowerCase();
    if (_containsAny(lower, const [
      'reméd',
      'remed',
      'farmác',
      'farmac',
      'médic',
      'medic',
      'saúde',
      'saude',
      'exame',
      'consulta',
      'hospital',
      'dentista',
    ])) {
      return (category: ExpenseCategory.saude, note: trimmed);
    }
    if (_containsAny(lower, const ['mercado', 'supermercado', 'feira', 'atacad'])) {
      return (category: ExpenseCategory.mercado, note: trimmed);
    }
    if (_containsAny(lower, const [
      'almoç',
      'almoc',
      'jantar',
      'lanche',
      'restaurante',
      'ifood',
      'comida',
      'padaria',
      'café',
      'cafe',
      'pizza',
    ])) {
      return (category: ExpenseCategory.alimentacao, note: trimmed);
    }
    if (_containsAny(lower, const [
      'uber',
      '99',
      'gasolina',
      'etanol',
      'combust',
      'ônibus',
      'onibus',
      'transporte',
      'estaciona',
      'passagem',
    ])) {
      return (category: ExpenseCategory.transporte, note: trimmed);
    }
    if (_containsAny(lower, const [
      'conserto',
      'reparo',
      'casa',
      'encanador',
      'eletric',
      'gás',
      'gas',
      'lâmpada',
      'lampada',
      'manutenç',
      'manutenc',
    ])) {
      return (category: ExpenseCategory.casa, note: trimmed);
    }
    if (_containsAny(lower, const [
      'imprevisto',
      'emergênc',
      'emergenc',
      'urgên',
      'urgen',
    ])) {
      return (category: ExpenseCategory.imprevisto, note: trimmed);
    }
    if (_containsAny(lower, const [
      'lazer',
      'cinema',
      'viagem',
      'passeio',
      'show',
      'parque',
    ])) {
      return (category: ExpenseCategory.lazer, note: trimmed);
    }
    return (category: ExpenseCategory.outros, note: trimmed);
  }

  static bool _containsAny(String text, List<String> needles) {
    for (final n in needles) {
      if (text.contains(n)) return true;
    }
    return false;
  }
}

class BoxExpense {
  const BoxExpense({
    required this.id,
    required this.boxId,
    required this.boxName,
    required this.amountCents,
    required this.rawDescription,
    required this.category,
    required this.note,
    required this.uid,
    required this.createdAt,
  });

  final String id;
  final String boxId;
  final String boxName;
  final int amountCents;
  final String rawDescription;
  final ExpenseCategory category;
  final String note;
  final String uid;
  final DateTime createdAt;

  String get monthKey =>
      '${createdAt.year}-${createdAt.month.toString().padLeft(2, '0')}';

  String get displayTitle => note.isNotEmpty ? note : category.label;

  factory BoxExpense.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final data = doc.data() ?? <String, dynamic>{};
    final raw = data['description'] as String? ?? '';
    final parsed = ExpenseCategory.parseDescription(raw);
    final ts = data['createdAt'];
    final createdAt = ts is Timestamp ? ts.toDate() : DateTime.now();
    return BoxExpense(
      id: doc.id,
      boxId: data['boxId'] as String? ?? '',
      boxName: data['boxName'] as String? ?? 'Caixinha',
      amountCents: (data['amountCents'] as num?)?.toInt() ?? 0,
      rawDescription: raw,
      category: parsed.category,
      note: parsed.note,
      uid: data['uid'] as String? ?? '',
      createdAt: createdAt,
    );
  }
}
