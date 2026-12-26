import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/ai_message.dart';
import '../../models/ai_ticket.dart';
import '../../services/ai_chat_service.dart';
import '../../theme/miudo_theme.dart';
import '../../utils/month_planner.dart';
import '../../widgets/common.dart';
import '../../widgets/miudo_backdrop.dart';

class AiChatScreen extends StatefulWidget {
  const AiChatScreen({
    super.key,
    required this.familyId,
    required this.ticket,
    this.plan,
    this.repository,
  });

  final String familyId;
  final AiTicket ticket;
  final MonthPlan? plan;
  final AiChatRepository? repository;

  @override
  State<AiChatScreen> createState() => _AiChatScreenState();
}

class _AiChatScreenState extends State<AiChatScreen> {
  final TextEditingController _controller = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  late AiTicket _ticket;
  bool _sending = false;
  bool _closing = false;
  String? _pendingUserMessage;

  AiChatRepository get _repo => widget.repository ?? defaultAiChatRepository;

  @override
  void initState() {
    super.initState();
    _ticket = widget.ticket;
  }

  @override
  void dispose() {
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    if (!mounted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _send() async {
    final text = _controller.text.trim();
    if (text.isEmpty || _sending || _ticket.isClosed) return;
    _controller.clear();
    setState(() {
      _sending = true;
      _pendingUserMessage = text;
    });
    _scrollToBottom();
    try {
      await _repo.sendMessage(
        familyId: widget.familyId,
        ticketId: _ticket.id,
        content: text,
        plan: widget.plan,
      );
      _scrollToBottom();
    } catch (_) {
      if (!mounted) return;
      _controller.text = text;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Não foi possível enviar a mensagem. Tente novamente.',
          ),
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _sending = false;
          _pendingUserMessage = null;
        });
      }
    }
  }

  Future<void> _concludeTicket() async {
    if (_closing || _ticket.isClosed) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Concluir atendimento?'),
        content: const Text(
          'Você receberá um número de protocolo e toda a conversa ficará salva no histórico para consulta.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Continuar conversa'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: MiudoColors.emerald,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Concluir'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _closing = true);
    try {
      final closed = await _repo.closeTicket(
        familyId: widget.familyId,
        ticketId: _ticket.id,
      );
      if (mounted) setState(() => _ticket = closed);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Não foi possível concluir agora. Tente novamente.'),
        ),
      );
    } finally {
      if (mounted) setState(() => _closing = false);
    }
  }

  Future<void> _copyProtocol(String protocol) async {
    await Clipboard.setData(ClipboardData(text: protocol));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Protocolo $protocol copiado!')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = isDarkOf(context);
    final statusColor = _ticket.isClosed
        ? MiudoColors.positiveDark
        : (_sending ? MiudoColors.goldAccent : MiudoColors.violetGlow);

    return MiudoAmbientBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
          titleSpacing: 0,
          title: Row(
            children: [
              _MiuAvatar3D(size: 34, highlight: _sending),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _ticket.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Row(
                      children: [
                        Container(
                          width: 6,
                          height: 6,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: statusColor,
                          ),
                        ),
                        const SizedBox(width: 5),
                        Text(
                          _ticket.isClosed
                              ? 'Concluído • somente leitura'
                              : (_sending ? 'Pensando...' : 'Online • Miu'),
                          style: TextStyle(
                            fontSize: 11,
                            color: mutedOf(context),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          actions: [
            if (_ticket.isOpen)
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: Center(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(MiudoRadii.pill),
                    onTap: _closing ? null : _concludeTicket,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: isDark
                            ? MiudoColors.inputDark
                            : MiudoColors.primarySoftLight,
                        borderRadius: BorderRadius.circular(MiudoRadii.pill),
                        border: Border.all(color: borderOf(context)),
                      ),
                      child: _closing
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Text(
                              'Concluir',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: isDark
                                    ? MiudoColors.emeraldBright
                                    : MiudoColors.emerald,
                              ),
                            ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        body: Column(
          children: [
            Expanded(
              child: StreamBuilder<List<AiMessage>>(
                stream: _repo.watchMessages(
                  familyId: widget.familyId,
                  ticketId: _ticket.id,
                ),
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting &&
                      !snapshot.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  final streamMessages = snapshot.data ?? const <AiMessage>[];
                  final messages = List<AiMessage>.from(streamMessages);
                  final pending = _pendingUserMessage;
                  if (_sending && pending != null) {
                    final alreadyInStream = messages.isNotEmpty &&
                        messages.last.isUser &&
                        messages.last.content.trim() == pending;
                    if (!alreadyInStream) {
                      messages.add(
                        AiMessage(
                          id: '__pending_user__',
                          role: AiMessageRole.user,
                          content: pending,
                          createdAt: DateTime.now(),
                        ),
                      );
                    }
                  }
                  final showThinking = _sending && _ticket.isOpen;
                  final extraItems =
                      (showThinking ? 1 : 0) + (_ticket.isClosed ? 1 : 0);

                  return ListView.builder(
                    controller: _scrollController,
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                    itemCount: messages.length + extraItems,
                    itemBuilder: (context, index) {
                      if (showThinking && index == messages.length) {
                        return _ThinkingBubble(isDark: isDark);
                      }
                      if (_ticket.isClosed && index == messages.length) {
                        return _ProtocolCard(
                          protocol: _ticket.protocol ?? 'MD-CONCLUIDO',
                          onCopy: () => _copyProtocol(_ticket.protocol ?? ''),
                        );
                      }
                      final msg = messages[index];
                      return _MessageBubble(
                        message: msg,
                        isDark: isDark,
                      );
                    },
                  );
                },
              ),
            ),
            if (_ticket.isOpen)
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 14),
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(16, 6, 6, 6),
                    decoration: BoxDecoration(
                      color: isDark
                          ? MiudoColors.cardDark
                          : MiudoColors.cardLight,
                      borderRadius: BorderRadius.circular(26),
                      border: Border.all(color: borderOf(context)),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _controller,
                            minLines: 1,
                            maxLines: 4,
                            textInputAction: TextInputAction.send,
                            onSubmitted: (_) => _send(),
                            decoration: const InputDecoration(
                              hintText: 'Pergunte ao Miu...',
                              border: InputBorder.none,
                              isDense: true,
                              contentPadding:
                                  EdgeInsets.symmetric(vertical: 10),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: _sending
                                ? MiudoColors.inputDark
                                : MiudoColors.emerald,
                          ),
                          child: IconButton(
                            padding: EdgeInsets.zero,
                            onPressed: _sending ? null : _send,
                            icon: _sending
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Icon(
                                    Icons.send_rounded,
                                    size: 18,
                                    color: Colors.white,
                                  ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              )
            else
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                  child: Text(
                    'Atendimento concluído e salvo no histórico.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12.5, color: mutedOf(context)),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _MiuAvatar3D extends StatelessWidget {
  const _MiuAvatar3D({required this.size, this.highlight = false});

  final double size;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final isDark = isDarkOf(context);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: isDark ? MiudoColors.inputDark : MiudoColors.primarySoftLight,
        border: Border.all(
          color: highlight ? MiudoColors.violetGlow : borderOf(context),
          width: highlight ? 1.8 : 1.0,
        ),
      ),
      child: ClipOval(
        child: Image.asset(
          'assets/miudo_assistant.png',
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => Icon(
            Icons.auto_awesome_rounded,
            color: MiudoColors.violetGlow,
            size: size * 0.52,
          ),
        ),
      ),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({required this.message, required this.isDark});

  final AiMessage message;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final isUser = message.isUser;
    if (isUser) {
      return Align(
        alignment: Alignment.centerRight,
        child: Container(
          constraints: const BoxConstraints(maxWidth: 290),
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [MiudoColors.emerald, MiudoColors.emeraldDeep],
            ),
            borderRadius: BorderRadius.only(
              topLeft: Radius.circular(18),
              topRight: Radius.circular(18),
              bottomLeft: Radius.circular(18),
              bottomRight: Radius.circular(4),
            ),
          ),
          child: Text(
            message.content,
            style: const TextStyle(
              fontSize: 13.8,
              height: 1.4,
              color: Colors.white,
            ),
          ),
        ),
      );
    }

    return Align(
      alignment: Alignment.centerLeft,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          mainAxisSize: MainAxisSize.min,
          children: [
            const _MiuAvatar3D(size: 26),
            const SizedBox(width: 8),
            Flexible(
              child: Container(
                constraints: const BoxConstraints(maxWidth: 280),
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: isDark ? MiudoColors.cardDark : MiudoColors.cardLight,
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(18),
                    topRight: Radius.circular(18),
                    bottomLeft: Radius.circular(4),
                    bottomRight: Radius.circular(18),
                  ),
                  border: Border.all(color: borderOf(context)),
                ),
                child: _FormattedMessageText(
                  text: message.content,
                  style: TextStyle(
                    fontSize: 13.8,
                    height: 1.42,
                    color: isDark
                        ? MiudoColors.textPrimaryDark
                        : MiudoColors.textPrimaryLight,
                    fontFeatures: kTabularFigures,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Parses simple `**bold**` markers into rich spans so raw asterisks never leak.
class _FormattedMessageText extends StatelessWidget {
  const _FormattedMessageText({required this.text, required this.style});

  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final regex = RegExp(r'\*\*(.+?)\*\*');
    final spans = <TextSpan>[];
    var start = 0;

    for (final match in regex.allMatches(text)) {
      if (match.start > start) {
        spans.add(TextSpan(text: text.substring(start, match.start)));
      }
      spans.add(
        TextSpan(
          text: match.group(1),
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
      );
      start = match.end;
    }
    if (start < text.length) {
      spans.add(TextSpan(text: text.substring(start)));
    }

    return Text.rich(TextSpan(style: style, children: spans));
  }
}

class _ThinkingBubble extends StatelessWidget {
  const _ThinkingBubble({required this.isDark});

  final bool isDark;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            const _MiuAvatar3D(size: 32, highlight: true),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: isDark ? MiudoColors.cardDark : MiudoColors.cardLight,
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(18),
                  topRight: Radius.circular(18),
                  bottomLeft: Radius.circular(4),
                  bottomRight: Radius.circular(18),
                ),
                border: Border.all(
                  color: MiudoColors.violetGlow.withValues(alpha: 0.4),
                ),
              ),
              child: Text(
                'Pensando...',
                style: TextStyle(
                  fontSize: 13,
                  fontStyle: FontStyle.italic,
                  color: isDark
                      ? MiudoColors.emeraldBright
                      : MiudoColors.emerald,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProtocolCard extends StatelessWidget {
  const _ProtocolCard({required this.protocol, required this.onCopy});

  final String protocol;
  final VoidCallback onCopy;

  @override
  Widget build(BuildContext context) {
    final isDark = isDarkOf(context);
    final positive = isDark ? MiudoColors.positiveDark : positiveColorOf(context);
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? MiudoColors.cardDark : MiudoColors.cardLight,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: positive.withValues(alpha: 0.35)),
      ),
      child: Column(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isDark
                  ? MiudoColors.positiveBgDark
                  : positive.withValues(alpha: 0.12),
            ),
            child: Icon(Icons.verified_rounded, color: positive, size: 24),
          ),
          const SizedBox(height: 8),
          const Text(
            'Atendimento concluído',
            style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          Text(
            protocol,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: positive,
              fontFeatures: kTabularFigures,
            ),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(MiudoRadii.pill),
              ),
            ),
            onPressed: onCopy,
            icon: const Icon(Icons.copy_rounded, size: 16),
            label: const Text('Copiar protocolo'),
          ),
        ],
      ),
    );
  }
}
