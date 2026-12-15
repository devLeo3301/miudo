import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

import '../models/bill.dart';
import '../models/credit_card.dart';
import '../models/income_entry.dart';

/// Schedules local reminders on the user's phone:
/// 1. Every Saturday (09:00) and Sunday (10:00) to separate the week's money.
/// 2. Monthly on [Bill.amountInputDay] (09:00) for every variable bill.
/// 3. Monthly on [Bill.invoiceOpenDay] (09:00) and 1 day before [Bill.dueDay] (09:00).
/// 4. Monthly on [CreditCard.closingDay] and 1 day before [CreditCard.dueDay] (09:00).
/// 5. On [IncomeEntry.expectedDate] (09:00) for pending variable-income entries.
class NotificationService {
  NotificationService._();

  static final NotificationService instance = NotificationService._();

  static const int _saturdayId = 1001;
  static const int _sundayId = 1002;
  static const int _variableBillBaseId = 2000;
  static const int _invoiceOpenBaseId = 3000;
  static const int _dueDayBaseId = 4000;
  static const int _cardClosingBaseId = 5000;
  static const int _cardDueBaseId = 5100;
  static const int _incomeBaseId = 6000;

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _initialized = false;

  Future<void> init() async {
    if (_initialized || kIsWeb) {
      return;
    }
    try {
      tz.initializeTimeZones();
      const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
      const darwinInit = DarwinInitializationSettings();
      const settings = InitializationSettings(
        android: androidInit,
        iOS: darwinInit,
        macOS: darwinInit,
      );
      await _plugin.initialize(settings: settings);

      final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      await androidPlugin?.requestNotificationsPermission();

      _initialized = true;
      await scheduleWeekendPlanningReminders();
    } catch (_) {
      // Ignore initialization errors on unsupported platforms or tests.
    }
  }

  Future<void> scheduleWeekendPlanningReminders() async {
    if (!_initialized || kIsWeb) {
      return;
    }
    try {
      const details = NotificationDetails(
        android: AndroidNotificationDetails(
          'miudo_weekend_planning',
          'Separação semanal do Miúdo',
          channelDescription:
              'Lembretes de sábado e domingo para separar o dinheiro do planejamento.',
          importance: Importance.high,
          priority: Priority.high,
        ),
        iOS: DarwinNotificationDetails(),
      );

      await _plugin.zonedSchedule(
        id: _saturdayId,
        title: 'Hora de separar o dinheiro da semana',
        body:
            'Abra o Planejamento no Miúdo para separar contas, mercado e imprevistos.',
        scheduledDate: _nextWeekdayTime(DateTime.saturday, 9, 0),
        notificationDetails: details,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
      );

      await _plugin.zonedSchedule(
        id: _sundayId,
        title: 'Conferiu seu Planejamento do Miúdo?',
        body:
            'Deixe tudo separado hoje para começar a segunda-feira no controle.',
        scheduledDate: _nextWeekdayTime(DateTime.sunday, 10, 0),
        notificationDetails: details,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
      );
    } catch (_) {
      // Ignore scheduling failures on unsupported hosts.
    }
  }

  Future<void> syncVariableBillReminders(List<Bill> bills) async {
    if (!_initialized || kIsWeb) {
      return;
    }
    try {
      // Cancel previous variable bill reminders (up to 60 slots).
      for (var i = 0; i < 60; i++) {
        await _plugin.cancel(id: _variableBillBaseId + i);
      }

      const details = NotificationDetails(
        android: AndroidNotificationDetails(
          'miudo_variable_bills',
          'Contas variáveis do Miúdo',
          channelDescription:
              'Lembretes mensais para informar o valor de contas variáveis.',
          importance: Importance.high,
          priority: Priority.high,
        ),
        iOS: DarwinNotificationDetails(),
      );

      final variableBills = bills
          .where((b) => b.isVariable && b.amountInputDay >= 1)
          .take(60)
          .toList();

      for (var i = 0; i < variableBills.length; i++) {
        final bill = variableBills[i];
        await _plugin.zonedSchedule(
          id: _variableBillBaseId + i,
          title: 'Informe o valor de ${bill.name}',
          body:
              'Hoje é dia de atualizar o valor de ${bill.name} no Miúdo para o próximo planejamento.',
          scheduledDate: _nextDayOfMonthTime(bill.amountInputDay, 9, 0),
          notificationDetails: details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          matchDateTimeComponents: DateTimeComponents.dayOfMonthAndTime,
        );
      }

      // Invoice open day & 1-day-before due date reminders for active bills.
      for (var i = 0; i < 40; i++) {
        await _plugin.cancel(id: _invoiceOpenBaseId + i);
        await _plugin.cancel(id: _dueDayBaseId + i);
      }

      const billDueDetails = NotificationDetails(
        android: AndroidNotificationDetails(
          'miudo_bills_due',
          'Vencimentos e faturas do Miúdo',
          channelDescription:
              'Avisos de abertura de fatura e vencimento de contas e parcelas.',
          importance: Importance.high,
          priority: Priority.high,
        ),
        iOS: DarwinNotificationDetails(),
      );

      final activeBills = bills
          .where((b) => !b.isGoal && !b.isInstallmentPaidOff)
          .take(40)
          .toList();

      for (var i = 0; i < activeBills.length; i++) {
        final bill = activeBills[i];
        if (bill.invoiceOpenDay >= 1) {
          await _plugin.zonedSchedule(
            id: _invoiceOpenBaseId + i,
            title: 'Fatura de ${bill.name} já está aberta',
            body:
                'Se o valor já estiver na caixinha, você já pode pagar ${bill.name} e marcar como paga no Miúdo.',
            scheduledDate: _nextDayOfMonthTime(bill.invoiceOpenDay, 9, 0),
            notificationDetails: billDueDetails,
            androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
            matchDateTimeComponents: DateTimeComponents.dayOfMonthAndTime,
          );
        }
        final reminderDay = bill.dueDay > 1 ? bill.dueDay - 1 : 28;
        await _plugin.zonedSchedule(
          id: _dueDayBaseId + i,
          title: '${bill.name} vence amanhã (dia ${bill.dueDay})',
          body:
              'Confira sua caixinha no Miúdo para pagar em dia e evitar juros.',
          scheduledDate: _nextDayOfMonthTime(reminderDay, 9, 0),
          notificationDetails: billDueDetails,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          matchDateTimeComponents: DateTimeComponents.dayOfMonthAndTime,
        );
      }
    } catch (_) {
      // Ignore scheduling failures on unsupported hosts.
    }
  }

  Future<void> syncCardReminders(List<CreditCard> cards) async {
    if (!_initialized || kIsWeb) {
      return;
    }
    try {
      for (var i = 0; i < 20; i++) {
        await _plugin.cancel(id: _cardClosingBaseId + i);
        await _plugin.cancel(id: _cardDueBaseId + i);
      }

      const details = NotificationDetails(
        android: AndroidNotificationDetails(
          'miudo_cards',
          'Cartões do Miúdo',
          channelDescription:
              'Avisos de fechamento e vencimento das faturas de cartão.',
          importance: Importance.high,
          priority: Priority.high,
        ),
        iOS: DarwinNotificationDetails(),
      );

      final list = cards.take(20).toList();
      for (var i = 0; i < list.length; i++) {
        final card = list[i];
        if (card.closingDay >= 1) {
          await _plugin.zonedSchedule(
            id: _cardClosingBaseId + i,
            title: 'Fatura do cartão ${card.name} fecha hoje',
            body:
                'Confira suas compras e assinaturas no Miúdo para acompanhar o valor fechado.',
            scheduledDate: _nextDayOfMonthTime(card.closingDay, 9, 0),
            notificationDetails: details,
            androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
            matchDateTimeComponents: DateTimeComponents.dayOfMonthAndTime,
          );
        }
        final dueReminderDay = card.dueDay > 1 ? card.dueDay - 1 : 28;
        await _plugin.zonedSchedule(
          id: _cardDueBaseId + i,
          title: 'Fatura do cartão ${card.name} vence amanhã',
          body:
              'Verifique sua caixinha do cartão e marque a fatura como paga no Miúdo.',
          scheduledDate: _nextDayOfMonthTime(dueReminderDay, 9, 0),
          notificationDetails: details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          matchDateTimeComponents: DateTimeComponents.dayOfMonthAndTime,
        );
      }
    } catch (_) {}
  }

  Future<void> syncIncomeReminders(List<IncomeEntry> incomes) async {
    if (!_initialized || kIsWeb) {
      return;
    }
    try {
      for (var i = 0; i < 20; i++) {
        await _plugin.cancel(id: _incomeBaseId + i);
      }

      const details = NotificationDetails(
        android: AndroidNotificationDetails(
          'miudo_incomes',
          'Recebimentos previstos do Miúdo',
          channelDescription:
              'Lembretes no dia previsto de recebimento para renda variável.',
          importance: Importance.high,
          priority: Priority.high,
        ),
        iOS: DarwinNotificationDetails(),
      );

      final now = tz.TZDateTime.now(tz.local);
      final pending = incomes.where((e) => !e.received).take(20).toList();
      for (var i = 0; i < pending.length; i++) {
        final entry = pending[i];
        final d = entry.parsedDate;
        if (d == null) continue;
        final scheduled = tz.TZDateTime(tz.local, d.year, d.month, d.day, 9, 0);
        if (!scheduled.isAfter(now)) continue;
        await _plugin.zonedSchedule(
          id: _incomeBaseId + i,
          title: 'Recebimento previsto hoje: ${entry.title}',
          body:
              'Confirme no Miúdo quando cair na conta para montar sua separação automática.',
          scheduledDate: scheduled,
          notificationDetails: details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        );
      }
    } catch (_) {}
  }

  static tz.TZDateTime _nextWeekdayTime(int weekday, int hour, int minute) {
    final now = tz.TZDateTime.now(tz.local);
    var scheduled =
        tz.TZDateTime(tz.local, now.year, now.month, now.day, hour, minute);
    while (scheduled.weekday != weekday || !scheduled.isAfter(now)) {
      scheduled = scheduled.add(const Duration(days: 1));
    }
    return scheduled;
  }

  static tz.TZDateTime _nextDayOfMonthTime(int day, int hour, int minute) {
    final now = tz.TZDateTime.now(tz.local);
    tz.TZDateTime forMonth(int year, int month) {
      final lastDay = DateTime(year, month + 1, 0).day;
      final clamped = day > lastDay ? lastDay : day;
      return tz.TZDateTime(tz.local, year, month, clamped, hour, minute);
    }

    final thisMonth = forMonth(now.year, now.month);
    if (thisMonth.isAfter(now)) {
      return thisMonth;
    }
    return forMonth(now.year, now.month + 1);
  }
}
