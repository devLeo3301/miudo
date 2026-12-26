import 'package:flutter_test/flutter_test.dart';
import 'package:miudo/models/ai_message.dart';
import 'package:miudo/models/ai_ticket.dart';
import 'package:miudo/services/ai_chat_service.dart';

void main() {
  group('AiTicket & AiMessage', () {
    test('serializa e desserializa AiTicket com protocolo e status', () {
      final now = DateTime(2026, 12, 25, 18, 30);
      final ticket = AiTicket(
        id: 't1',
        ownerUid: 'u1',
        title: 'Dúvida sobre fatura',
        status: AiTicketStatus.closed,
        protocol: 'MD-20261225-A7F3',
        createdAt: now,
        updatedAt: now,
        closedAt: now,
        messageCount: 4,
        lastMessagePreview: 'Resumo pronto',
      );

      final restored = AiTicket.fromMap(ticket.id, ticket.toMap());
      expect(restored.isClosed, isTrue);
      expect(restored.isOpen, isFalse);
      expect(restored.protocol, 'MD-20261225-A7F3');
      expect(restored.messageCount, 4);
      expect(restored.lastMessagePreview, 'Resumo pronto');
    });

    test('serializa e desserializa AiMessage com role e status', () {
      final now = DateTime(2026, 12, 25, 18, 31);
      final msg = AiMessage(
        id: 'm1',
        role: AiMessageRole.assistant,
        content: 'Olá! Como posso ajudar?',
        createdAt: now,
      );

      final restored = AiMessage.fromMap(msg.id, msg.toMap());
      expect(restored.isAssistant, isTrue);
      expect(restored.isUser, isFalse);
      expect(restored.hasError, isFalse);
      expect(restored.content, 'Olá! Como posso ajudar?');
    });
  });

  group('generateTicketProtocol', () {
    test('gera protocolo no formato MD-YYYYMMDD-XXXX', () {
      final protocol = generateTicketProtocol(DateTime(2026, 12, 25));
      expect(
        RegExp(r'^MD-20261225-[A-Z0-9]{4}$').hasMatch(protocol),
        isTrue,
      );
    });
  });

  group('buildContextualReply', () {
    test('mantém memória do número de turnos na mesma conversa', () {
      final now = DateTime(2026, 12, 25);
      final history = <AiMessage>[
        AiMessage(
          id: '1',
          role: AiMessageRole.user,
          content: 'Oi',
          createdAt: now,
        ),
        AiMessage(
          id: '2',
          role: AiMessageRole.assistant,
          content: 'Olá',
          createdAt: now,
        ),
        AiMessage(
          id: '3',
          role: AiMessageRole.user,
          content: 'E sobre meu orçamento?',
          createdAt: now,
        ),
      ];

      final reply = buildContextualReply(
        userText: 'E sobre meu orçamento?',
        history: history,
      );
      expect(reply, contains('2 mensagens'));
    });
  });
}
