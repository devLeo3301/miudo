import 'package:flutter/services.dart';

enum IncomeFrequency {
  monthly('monthly', 'Mensal', '/mês'),
  weekly('weekly', 'Semanal', '/semana'),
  variable('variable', 'Variável', '/entrada');

  const IncomeFrequency(this.key, this.label, this.shortSuffix);

  final String key;
  final String label;
  final String shortSuffix;

  static IncomeFrequency fromKey(String? raw) {
    if (raw == 'weekly') {
      return IncomeFrequency.weekly;
    }
    if (raw == 'variable') {
      return IncomeFrequency.variable;
    }
    return IncomeFrequency.monthly;
  }
}

class CurrencyUtils {
  const CurrencyUtils._();

  /// Formats integer cents into Brazilian Real format, e.g. 125050 -> "R$ 1.250,50".
  static String formatCents(int cents, {bool includeSymbol = true}) {
    final isNegative = cents < 0;
    final absCents = cents.abs();
    final reais = absCents ~/ 100;
    final centavos = (absCents % 100).toString().padLeft(2, '0');

    final reaisStr = reais.toString();
    final buffer = StringBuffer();
    for (var i = 0; i < reaisStr.length; i++) {
      final reverseIndex = reaisStr.length - i;
      buffer.write(reaisStr[i]);
      if (reverseIndex > 1 && reverseIndex % 3 == 1) {
        buffer.write('.');
      }
    }

    final prefix = includeSymbol ? 'R\$ ' : '';
    final sign = isNegative ? '-' : '';
    return '$sign$prefix${buffer.toString()},$centavos';
  }

  /// Parses any formatted BRL currency string (e.g. "R$ 4.500,00") into integer cents.
  static int parseToCents(String raw) {
    final digitsOnly = raw.replaceAll(RegExp(r'[^0-9]'), '');
    if (digitsOnly.isEmpty) {
      return 0;
    }
    return int.tryParse(digitsOnly) ?? 0;
  }

  /// Converts an income amount to standardized monthly cents (52 weeks / 12 months).
  static int toMonthlyCents(int cents, IncomeFrequency frequency) {
    if (frequency == IncomeFrequency.monthly) {
      return cents;
    }
    return ((cents * 52) / 12).round();
  }

  /// Converts an income amount to standardized weekly cents (12 months / 52 weeks).
  static int toWeeklyCents(int cents, IncomeFrequency frequency) {
    if (frequency == IncomeFrequency.weekly) {
      return cents;
    }
    return ((cents * 12) / 52).round();
  }

  /// Formats integer cents into a compact BRL string for charts/chips
  /// (e.g. `125000` -> `"R$ 1,3k"`, `45000` -> `"R$ 450"`).
  static String formatCompactCents(int cents, {bool includeSymbol = true}) {
    final isNegative = cents < 0;
    final reais = cents.abs() / 100.0;
    final prefix = includeSymbol ? 'R\$ ' : '';
    final sign = isNegative ? '-' : '';
    if (reais >= 1000000) {
      final m = (reais / 1000000).toStringAsFixed(1).replaceAll('.', ',');
      return '$sign$prefix${m}M';
    }
    if (reais >= 1000) {
      final k = (reais / 1000).toStringAsFixed(1).replaceAll('.', ',');
      final cleaned = k.endsWith(',0') ? k.substring(0, k.length - 2) : k;
      return '$sign$prefix${cleaned}k';
    }
    return '$sign$prefix${reais.round()}';
  }

  /// Safe ratio `partCents / totalCents` (returns `0.0` when `totalCents <= 0`).
  static double ratioOf(int partCents, int totalCents) {
    if (totalCents <= 0) return 0.0;
    return partCents / totalCents;
  }
}

class BrlCurrencyInputFormatter extends TextInputFormatter {
  BrlCurrencyInputFormatter({this.maxDigits = 10});

  final int maxDigits;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    var digits = newValue.text.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) {
      return const TextEditingValue(
        text: '',
        selection: TextSelection.collapsed(offset: 0),
      );
    }

    // Strip leading zeros
    digits = digits.replaceFirst(RegExp(r'^0+'), '');
    if (digits.isEmpty) {
      return const TextEditingValue(
        text: 'R\$ 0,00',
        selection: TextSelection.collapsed(offset: 7),
      );
    }

    if (digits.length > maxDigits) {
      digits = digits.substring(0, maxDigits);
    }

    final cents = int.tryParse(digits) ?? 0;
    final formatted = CurrencyUtils.formatCents(cents);

    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: formatted.length),
    );
  }
}
