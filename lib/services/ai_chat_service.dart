import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models/ai_message.dart';
import '../models/ai_ticket.dart';
import '../utils/currency_utils.dart';
import '../utils/month_planner.dart';

/// Generates a readable unique protocol number (e.g. `MD-20261225-A7F3`).
String generateTicketProtocol([DateTime? now]) {
  final date = now ?? DateTime.now();
  final y = date.year.toString().padLeft(4, '0');
  final m = date.month.toString().padLeft(2, '0');
  final d = date.day.toString().padLeft(2, '0');
  const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  final rng = Random.secure();
  final suffix = List.generate(
    4,
    (_) => chars[rng.nextInt(chars.length)],
  ).join();
  return 'MD-$y$m$d-$suffix';
}

String _titleFromMessage(String text) {
  final trimmed = text.trim().replaceAll(RegExp(r'\s+'), ' ');
  if (trimmed.isEmpty) return 'Novo atendimento';
  if (trimmed.length <= 42) return trimmed;
  return '${trimmed.substring(0, 39)}...';
}

/// Builds a concise, memory-aware assistant reply using the current financial
/// plan and the recent messages inside the same ticket.
///
/// NOTE: Never embed LLM API keys in the Flutter APK. When the backend Cloud
/// Function `sendBotMessage` is deployed, swap this local fallback for the
/// callable endpoint while keeping the exact same [AiChatRepository] contract.
String buildContextualReply({
  required String userText,
  required List<AiMessage> history,
  MonthPlan? plan,
}) {
  final lower = userText.toLowerCase();
  final freeCents = plan == null
      ? null
      : (plan.isWeekly && plan.weeks.isNotEmpty
            ? plan.weeks[plan.currentWeekIndex].freeCents
            : plan.freeMonthlyCents);
  final dailyCents = plan == null
      ? null
      : (plan.isWeekly && plan.weeks.isNotEmpty
            ? plan.weeks[plan.currentWeekIndex].dailyFreeCents
            : plan.dailyFreeCents);
  final prevUserTurns = history.where((m) => m.isUser).length;

  if (lower.contains('quanto posso gastar') ||
      lower.contains('livre') ||
      lower.contains('sobra')) {
    if (plan != null && freeCents != null && dailyCents != null) {
      final scope = plan.isWeekly ? 'nesta semana' : 'neste mês';
      return 'Você tem ${CurrencyUtils.formatCents(freeCents)} livres $scope '
          '(cerca de ${CurrencyUtils.formatCents(dailyCents)} por dia). '
          'Se quiser, me diga o valor de um gasto para eu simular o impacto.';
    }
    return 'Assim que seu plano do mês estiver carregado, eu calculo exatamente quanto está livre por dia e por semana.';
  }

  if (lower.contains('parcel') ||
      lower.contains('comprar') ||
      lower.contains('tênis') ||
      lower.contains('tenis')) {
    if (plan != null && freeCents != null) {
      return 'Considerando seu saldo livre atual de ${CurrencyUtils.formatCents(freeCents)}, '
          'me diga o valor total e em quantas vezes você pretende parcelar. '
          'Eu verifico se cabe no orçamento sem apertar suas contas fixas.';
    }
    return 'Me diga o valor total e o número de parcelas que eu te ajudo a avaliar se cabe no seu planejamento.';
  }

  if (lower.contains('resum') ||
      lower.contains('mês') ||
      lower.contains('mes') ||
      lower.contains('saúde') ||
      lower.contains('saude')) {
    if (plan != null) {
      final healthText = switch (plan.healthStatus) {
        PlanHealthStatus.healthy => 'saudável',
        PlanHealthStatus.attention => 'de atenção',
        PlanHealthStatus.critical => 'crítica',
      };
      return 'Resumo do seu plano: saúde $healthText, comprometimento de '
          '${(plan.commitmentRatio * 100).round()}%, poupança em '
          '${(plan.savingsRate * 100).round()}% e saldo livre de '
          '${CurrencyUtils.formatCents(freeCents ?? plan.freeMonthlyCents)}.';
    }
    return 'Ainda não encontrei um plano ativo para resumir. Complete a renda e as contas principais para eu montar o resumo.';
  }

  if (prevUserTurns > 1) {
    return 'Entendi! Seguindo o que já conversamos neste atendimento ($prevUserTurns mensagens até aqui), '
        'registrei sua observação: "${_titleFromMessage(userText)}". '
        'Quando estiver satisfeito, clique em "Concluir" no topo para gerar seu protocolo.';
  }

  return 'Recebi sua dúvida: "${_titleFromMessage(userText)}". '
      'Posso te ajudar a ver quanto está livre hoje, resumir seu mês ou avaliar uma compra parcelada. '
      'Tudo o que falarmos aqui fica salvo neste atendimento.';
}

abstract class AiChatRepository {
  Stream<List<AiTicket>> watchTickets({
    required String familyId,
    required String ownerUid,
  });

  Stream<List<AiMessage>> watchMessages({
    required String familyId,
    required String ticketId,
  });

  Future<AiTicket> createTicket({
    required String familyId,
    required String ownerUid,
    required String firstMessage,
    MonthPlan? plan,
  });

  Future<void> sendMessage({
    required String familyId,
    required String ticketId,
    required String content,
    MonthPlan? plan,
  });

  Future<AiTicket> closeTicket({
    required String familyId,
    required String ticketId,
  });
}

class FirestoreAiChatRepository implements AiChatRepository {
  FirestoreAiChatRepository({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> _ticketsRef(String familyId) =>
      _firestore.collection('families').doc(familyId).collection('ai_tickets');

  CollectionReference<Map<String, dynamic>> _messagesRef(
    String familyId,
    String ticketId,
  ) => _ticketsRef(familyId).doc(ticketId).collection('messages');

  @override
  Stream<List<AiTicket>> watchTickets({
    required String familyId,
    required String ownerUid,
  }) {
    return _ticketsRef(familyId)
        .where('ownerUid', isEqualTo: ownerUid)
        .orderBy('updatedAt', descending: true)
        .snapshots()
        .map(
          (snap) => snap.docs
              .map((doc) => AiTicket.fromMap(doc.id, doc.data()))
              .toList(),
        );
  }

  @override
  Stream<List<AiMessage>> watchMessages({
    required String familyId,
    required String ticketId,
  }) {
    return _messagesRef(familyId, ticketId)
        .orderBy('createdAt')
        .snapshots()
        .map(
          (snap) => snap.docs
              .map((doc) => AiMessage.fromMap(doc.id, doc.data()))
              .toList(),
        );
  }

  @override
  Future<AiTicket> createTicket({
    required String familyId,
    required String ownerUid,
    required String firstMessage,
    MonthPlan? plan,
  }) async {
    final now = DateTime.now();
    final ticketRef = _ticketsRef(familyId).doc();
    final title = _titleFromMessage(firstMessage);
    final userMsg = AiMessage(
      id: _messagesRef(familyId, ticketRef.id).doc().id,
      role: AiMessageRole.user,
      content: firstMessage.trim(),
      createdAt: now,
    );
    final replyText = buildContextualReply(
      userText: firstMessage,
      history: <AiMessage>[userMsg],
      plan: plan,
    );
    final botMsg = AiMessage(
      id: _messagesRef(familyId, ticketRef.id).doc().id,
      role: AiMessageRole.assistant,
      content: replyText,
      createdAt: now.add(const Duration(milliseconds: 250)),
    );

    final ticket = AiTicket(
      id: ticketRef.id,
      ownerUid: ownerUid,
      title: title,
      status: AiTicketStatus.open,
      createdAt: now,
      updatedAt: botMsg.createdAt,
      messageCount: 2,
      lastMessagePreview: _titleFromMessage(replyText),
    );

    final batch = _firestore.batch();
    batch.set(ticketRef, ticket.toMap());
    batch.set(
      _messagesRef(familyId, ticketRef.id).doc(userMsg.id),
      userMsg.toMap(),
    );
    batch.set(
      _messagesRef(familyId, ticketRef.id).doc(botMsg.id),
      botMsg.toMap(),
    );
    await batch.commit();
    return ticket;
  }

  static const String _vercelBaseUrl =
      'https://whatsapp-bot-omega-ten.vercel.app';

  static String _buildPlanSummary(MonthPlan? plan) {
    if (plan == null) return '';
    final curWeek = (plan.isWeekly && plan.weeks.isNotEmpty)
        ? plan.weeks[plan.currentWeekIndex]
        : null;
    final buf = StringBuffer()
      ..writeln(
        'Renda: ${CurrencyUtils.formatCents(plan.incomeCents)} '
        '(${plan.isWeekly ? "semanal" : "mensal"}), '
        'Contas/mês: ${CurrencyUtils.formatCents(plan.billsCents)}, '
        'Caixinhas/mês: ${CurrencyUtils.formatCents(plan.boxesCents)}, '
        'Mínimo livre semanal: ${CurrencyUtils.formatCents(plan.minWeeklyFreeCents)}.',
      );
    if (curWeek != null) {
      buf.writeln(
        'Semana atual (S${curWeek.week}): renda ${CurrencyUtils.formatCents(curWeek.incomeCents)}, '
        'livre na semana ${CurrencyUtils.formatCents(curWeek.freeCents)}.',
      );
    }
    if (plan.bills.isNotEmpty) {
      final billsList = plan.bills
          .map(
            (b) =>
                '${b.bill.name} (${CurrencyUtils.formatCents(b.bill.effectiveMonthlyAmountCents)}/mês, dia ${b.bill.dueDay}'
                '${b.bill.isInstallment || b.bill.isGoal ? ", restante ${CurrencyUtils.formatCents(b.bill.remainingDebtCents)}" : ""})',
          )
          .join('; ');
      buf.writeln('Contas/Parcelas/Objetivos: $billsList.');
    }
    return buf.toString().trim();
  }

  Future<bool> _sendViaVercelAi({
    required String familyId,
    required String ticketId,
    required String content,
    MonthPlan? plan,
  }) async {
    final token = await FirebaseAuth.instance.currentUser?.getIdToken();
    if (token == null || token.isEmpty) return false;

    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 12);
    try {
      final req = await client.postUrl(
        Uri.parse('$_vercelBaseUrl/api/bot_message'),
      );
      req.headers.contentType = ContentType.json;
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      req.add(
        utf8.encode(
          jsonEncode(<String, dynamic>{
            'familyId': familyId,
            'ticketId': ticketId,
            'content': content,
            'planSummary': _buildPlanSummary(plan),
          }),
        ),
      );
      final res = await req.close().timeout(const Duration(seconds: 15));
      await res.drain<void>();
      return res.statusCode == 200;
    } catch (_) {
      return false;
    } finally {
      client.close(force: true);
    }
  }

  @override
  Future<void> sendMessage({
    required String familyId,
    required String ticketId,
    required String content,
    MonthPlan? plan,
  }) async {
    final trimmed = content.trim();
    if (trimmed.isEmpty) return;

    // 1. Primary: real Gemini AI via Vercel `/api/bot_message`
    final sentViaAi = await _sendViaVercelAi(
      familyId: familyId,
      ticketId: ticketId,
      content: trimmed,
      plan: plan,
    );
    if (sentViaAi) return;

    // 2. Offline fallback if Vercel/internet is unavailable
    final now = DateTime.now();
    final historySnap = await _messagesRef(
      familyId,
      ticketId,
    ).orderBy('createdAt', descending: true).limit(20).get();
    final history = historySnap.docs
        .map((d) => AiMessage.fromMap(d.id, d.data()))
        .toList()
        .reversed
        .toList();

    final userMsg = AiMessage(
      id: _messagesRef(familyId, ticketId).doc().id,
      role: AiMessageRole.user,
      content: trimmed,
      createdAt: now,
    );
    final updatedHistory = <AiMessage>[...history, userMsg];
    final replyText = buildContextualReply(
      userText: trimmed,
      history: updatedHistory,
      plan: plan,
    );
    final botMsg = AiMessage(
      id: _messagesRef(familyId, ticketId).doc().id,
      role: AiMessageRole.assistant,
      content: replyText,
      createdAt: now.add(const Duration(milliseconds: 250)),
    );

    final batch = _firestore.batch();
    batch.set(
      _messagesRef(familyId, ticketId).doc(userMsg.id),
      userMsg.toMap(),
    );
    batch.set(
      _messagesRef(familyId, ticketId).doc(botMsg.id),
      botMsg.toMap(),
    );
    batch.update(_ticketsRef(familyId).doc(ticketId), <String, dynamic>{
      'updatedAt': Timestamp.fromDate(botMsg.createdAt),
      'messageCount': FieldValue.increment(2),
      'lastMessagePreview': _titleFromMessage(replyText),
    });
    await batch.commit();
  }

  @override
  Future<AiTicket> closeTicket({
    required String familyId,
    required String ticketId,
  }) async {
    final docRef = _ticketsRef(familyId).doc(ticketId);
    return _firestore.runTransaction((tx) async {
      final snap = await tx.get(docRef);
      if (!snap.exists || snap.data() == null) {
        throw StateError('Atendimento não encontrado.');
      }
      final current = AiTicket.fromMap(snap.id, snap.data()!);
      if (current.isClosed) return current;

      final now = DateTime.now();
      final protocol = generateTicketProtocol(now);
      final updated = current.copyWith(
        status: AiTicketStatus.closed,
        protocol: protocol,
        closedAt: now,
        updatedAt: now,
      );
      tx.update(docRef, <String, dynamic>{
        'status': 'closed',
        'protocol': protocol,
        'closedAt': Timestamp.fromDate(now),
        'updatedAt': Timestamp.fromDate(now),
      });
      return updated;
    });
  }
}

/// Shared default repository instance for the app.
final AiChatRepository defaultAiChatRepository = FirestoreAiChatRepository();
