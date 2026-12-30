import 'package:flutter_test/flutter_test.dart';
import 'package:miudo/models/box_expense.dart';

void main() {
  group('ExpenseCategory description encoding/parsing', () {
    test('round-trips category and note cleanly', () {
      final encoded = ExpenseCategory.encodeDescription(
        ExpenseCategory.saude,
        'Dipirona na farmácia',
      );
      expect(encoded, '[Saúde] Dipirona na farmácia');

      final parsed = ExpenseCategory.parseDescription(encoded);
      expect(parsed.category, ExpenseCategory.saude);
      expect(parsed.note, 'Dipirona na farmácia');
    });

    test('round-trips category with empty note and caps at 300 chars', () {
      final encodedEmpty =
          ExpenseCategory.encodeDescription(ExpenseCategory.imprevisto, '  ');
      expect(encodedEmpty, '[Imprevisto]');
      final parsedEmpty = ExpenseCategory.parseDescription(encodedEmpty);
      expect(parsedEmpty.category, ExpenseCategory.imprevisto);
      expect(parsedEmpty.note, '');

      final longText = 'a' * 400;
      final encodedLong =
          ExpenseCategory.encodeDescription(ExpenseCategory.mercado, longText);
      expect(encodedLong.length, 300);
    });

    test('infers category from legacy plain descriptions', () {
      expect(
        ExpenseCategory.parseDescription('Remédio para febre').category,
        ExpenseCategory.saude,
      );
      expect(
        ExpenseCategory.parseDescription('Compra no mercado').category,
        ExpenseCategory.mercado,
      );
      expect(
        ExpenseCategory.parseDescription('Uber pro trabalho').category,
        ExpenseCategory.transporte,
      );
      expect(
        ExpenseCategory.parseDescription('Imprevisto de última hora').category,
        ExpenseCategory.imprevisto,
      );
      expect(
        ExpenseCategory.parseDescription('Coisa qualquer').category,
        ExpenseCategory.outros,
      );
    });
  });

  group('BoxExpense helpers', () {
    test('formats monthKey and displayTitle', () {
      final e1 = BoxExpense(
        id: '1',
        boxId: 'b1',
        boxName: 'Imprevistos',
        amountCents: 4500,
        rawDescription: '[Saúde] Remédio',
        category: ExpenseCategory.saude,
        note: 'Remédio',
        uid: 'u1',
        createdAt: DateTime(2026, 12, 28, 15, 0),
      );
      expect(e1.monthKey, '2026-12');
      expect(e1.displayTitle, 'Remédio');

      final e2 = BoxExpense(
        id: '2',
        boxId: 'b1',
        boxName: 'Imprevistos',
        amountCents: 2000,
        rawDescription: '[Saúde]',
        category: ExpenseCategory.saude,
        note: '',
        uid: 'u1',
        createdAt: DateTime(2027, 1, 5),
      );
      expect(e2.monthKey, '2027-01');
      expect(e2.displayTitle, 'Saúde / Remédios');
    });
  });
}
