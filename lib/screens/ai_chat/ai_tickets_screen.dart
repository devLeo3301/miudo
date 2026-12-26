import 'package:flutter/material.dart';

import '../../models/ai_ticket.dart';
import '../../services/ai_chat_service.dart';
import '../../theme/miudo_theme.dart';
import '../../utils/month_planner.dart';
import '../../widgets/common.dart';
import '../../widgets/miudo_backdrop.dart';
import 'ai_chat_screen.dart';

class AiTicketsScreen extends StatefulWidget {
  const AiTicketsScreen({
    super.key,
    required this.familyId,
    required this.ownerUid,
    this.plan,
    this.repository,
  });

  final String familyId;
  final String ownerUid;
  final MonthPlan? plan;
  final AiChatRepository? repository;

  @override
  State<AiTicketsScreen> createState() => _AiTicketsScreenState();
}

class _AiTicketsScreenState extends State<AiTicketsScreen> {
  bool _showClosed = false;

  AiChatRepository get _repo => widget.repository ?? defaultAiChatRepository;

  void _openTicket(AiTicket ticket) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AiChatScreen(
          familyId: widget.familyId,
          ticket: ticket,
          plan: widget.plan,
          repository: _repo,
        ),
      ),
    );
  }

  Future<void> _startNewTicket([String? initialPrompt]) async {
    String? message = initialPrompt?.trim();
    if (message == null || message.isEmpty) {
      message = await showModalBottomSheet<String>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (ctx) => const _NewTicketSheet(),
      );
    }
    if (message == null || message.isEmpty || !mounted) return;

    try {
      final ticket = await _repo.createTicket(
        familyId: widget.familyId,
        ownerUid: widget.ownerUid,
        firstMessage: message,
        plan: widget.plan,
      );
      if (mounted) _openTicket(ticket);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Não foi possível iniciar o atendimento agora. Tente novamente.',
          ),
        ),
      );
    }
  }

  String _formatDate(DateTime dt) {
    final now = DateTime.now();
    final diff = now.difference(dt);
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    if (diff.inMinutes < 1) return 'Agora';
    if (now.year == dt.year && now.month == dt.month && now.day == dt.day) {
      return 'Hoje, $hh:$mm';
    }
    final d = dt.day.toString().padLeft(2, '0');
    final m = dt.month.toString().padLeft(2, '0');
    return '$d/$m às $hh:$mm';
  }

  @override
  Widget build(BuildContext context) {
    final isDark = isDarkOf(context);
    final muted = mutedOf(context);

    return MiudoAmbientBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Conversas com o Miu',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
              ),
              Text(
                'Privado da sua família',
                style: TextStyle(fontSize: 11.5, color: muted),
              ),
            ],
          ),
        ),
        floatingActionButton: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(MiudoRadii.pill),
            boxShadow: [
              BoxShadow(
                color: MiudoColors.emerald.withValues(alpha: 0.35),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: FloatingActionButton.extended(
            elevation: 0,
            backgroundColor: MiudoColors.emerald,
            foregroundColor: Colors.white,
            onPressed: _startNewTicket,
            icon: const Icon(Icons.add_comment_outlined, size: 20),
            label: const Text(
              'Nova conversa',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ),
        body: StreamBuilder<List<AiTicket>>(
          stream: _repo.watchTickets(
            familyId: widget.familyId,
            ownerUid: widget.ownerUid,
          ),
          builder: (context, snapshot) {
            final all = snapshot.data ?? const <AiTicket>[];
            final openCount = all.where((t) => t.isOpen).length;
            final closedCount = all.where((t) => t.isClosed).length;
            final filtered = all
                .where((t) => _showClosed ? t.isClosed : t.isOpen)
                .toList();

            return Column(
              children: [
                // Pill filter tabs
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: isDark
                          ? MiudoColors.cardDark
                          : MiudoColors.cardLight,
                      borderRadius: BorderRadius.circular(MiudoRadii.pill),
                      border: Border.all(color: borderOf(context)),
                    ),
                    child: Row(
                      children: [
                        _FilterPill(
                          label: 'Em aberto ($openCount)',
                          selected: !_showClosed,
                          onTap: () => setState(() => _showClosed = false),
                        ),
                        _FilterPill(
                          label: 'Concluídos ($closedCount)',
                          selected: _showClosed,
                          onTap: () => setState(() => _showClosed = true),
                        ),
                      ],
                    ),
                  ),
                ),
                Expanded(
                  child: Builder(
                    builder: (context) {
                      if (snapshot.connectionState == ConnectionState.waiting &&
                          !snapshot.hasData) {
                        return const Center(child: CircularProgressIndicator());
                      }
                      if (snapshot.hasError) {
                        return const Padding(
                          padding: EdgeInsets.all(20),
                          child: EmptyStateCard(
                            icon: Icons.cloud_off_rounded,
                            title: 'Erro ao carregar conversas',
                            message:
                                'Verifique sua conexão e tente abrir esta tela novamente.',
                          ),
                        );
                      }
                      if (filtered.isEmpty) {
                        return _EmptyTicketsView(
                          showClosed: _showClosed,
                          onSelectSuggestion: (s) => _startNewTicket(s),
                        );
                      }

                      return ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
                        itemCount: filtered.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (context, index) {
                          final ticket = filtered[index];
                          return _TicketCard(
                            ticket: ticket,
                            dateLabel: _formatDate(ticket.updatedAt),
                            onTap: () => _openTicket(ticket),
                          );
                        },
                      );
                    },
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _FilterPill extends StatelessWidget {
  const _FilterPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(MiudoRadii.pill),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: selected ? MiudoColors.emerald : Colors.transparent,
            borderRadius: BorderRadius.circular(MiudoRadii.pill),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: selected ? Colors.white : mutedOf(context),
            ),
          ),
        ),
      ),
    );
  }
}

class _TicketCard extends StatelessWidget {
  const _TicketCard({
    required this.ticket,
    required this.dateLabel,
    required this.onTap,
  });

  final AiTicket ticket;
  final String dateLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = isDarkOf(context);
    final positive = positiveColorOf(context);
    final badgeBg = ticket.isClosed
        ? (isDark ? MiudoColors.positiveBgDark : positive.withValues(alpha: 0.12))
        : (isDark ? MiudoColors.inputDark : MiudoColors.primarySoftLight);
    final badgeFg = ticket.isClosed
        ? (isDark ? MiudoColors.positiveDark : positive)
        : (isDark ? MiudoColors.emeraldBright : MiudoColors.emerald);

    return Container(
      decoration: BoxDecoration(
        color: isDark ? MiudoColors.cardDark : MiudoColors.cardLight,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: borderOf(context)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: isDark
                      ? MiudoColors.inputDark
                      : MiudoColors.primarySoftLight,
                  border: Border.all(color: borderOf(context)),
                ),
                child: ClipOval(
                  child: Image.asset(
                    'assets/miudo_assistant.png',
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => const Icon(
                      Icons.auto_awesome_rounded,
                      color: MiudoColors.violetGlow,
                      size: 20,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            ticket.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: badgeBg,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            ticket.isClosed ? 'Concluído' : 'Em aberto',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: badgeFg,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (ticket.lastMessagePreview != null) ...[
                      const SizedBox(height: 5),
                      Text(
                        ticket.lastMessagePreview!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.6,
                          height: 1.35,
                          color: mutedOf(context),
                        ),
                      ),
                    ],
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          dateLabel,
                          style: TextStyle(
                            fontSize: 11.2,
                            color: mutedOf(context),
                          ),
                        ),
                        if (ticket.protocol != null)
                          Text(
                            ticket.protocol!,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: isDark
                                  ? MiudoColors.positiveDark
                                  : positive,
                              fontFeatures: kTabularFigures,
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyTicketsView extends StatelessWidget {
  const _EmptyTicketsView({
    required this.showClosed,
    required this.onSelectSuggestion,
  });

  final bool showClosed;
  final ValueChanged<String> onSelectSuggestion;

  static const _suggestions = <String>[
    'Como está meu planejamento este mês?',
    'Resumo do planejamento da família',
    'Quais contas vencem logo?',
  ];

  @override
  Widget build(BuildContext context) {
    final isDark = isDarkOf(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 32, 24, 96),
      children: [
        Center(
          child: Container(
            width: 78,
            height: 78,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color:
                  isDark ? MiudoColors.inputDark : MiudoColors.primarySoftLight,
              border: Border.all(
                color: MiudoColors.violetGlow.withValues(alpha: 0.45),
              ),
            ),
            child: ClipOval(
              child: Image.asset(
                'assets/miudo_assistant.png',
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => const Icon(
                  Icons.auto_awesome_rounded,
                  color: MiudoColors.violetGlow,
                  size: 32,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),
        Text(
          showClosed
              ? 'Nenhuma conversa concluída'
              : 'Comece uma conversa com o Miu',
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 6),
        Text(
          showClosed
              ? 'Quando você finalizar um atendimento, ele ficará salvo aqui com o número do protocolo.'
              : 'Pergunte sobre qualquer mês, contas, metas ou o planejamento da sua família.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 13.5, color: mutedOf(context)),
        ),
        if (!showClosed) ...[
          const SizedBox(height: 22),
          for (final s in _suggestions) ...[
            InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => onSelectSuggestion(s),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  color: isDark ? MiudoColors.cardDark : MiudoColors.cardLight,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: borderOf(context)),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.auto_awesome_rounded,
                      size: 16,
                      color: MiudoColors.violetGlow,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        s,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 18,
                      color: mutedOf(context),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
          ],
        ],
      ],
    );
  }
}

class _NewTicketSheet extends StatefulWidget {
  const _NewTicketSheet();

  @override
  State<_NewTicketSheet> createState() => _NewTicketSheetState();
}

class _NewTicketSheetState extends State<_NewTicketSheet> {
  final TextEditingController _controller = TextEditingController();

  static const _quickPrompts = <String>[
    'Como está meu mês?',
    'Como está o mês que vem?',
    'Resumo da família',
    'Posso parcelar uma compra?',
  ];

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit([String? text]) {
    final value = (text ?? _controller.text).trim();
    if (value.isEmpty) return;
    Navigator.of(context).pop(value);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = isDarkOf(context);
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Container(
      padding: EdgeInsets.fromLTRB(20, 14, 20, 20 + bottomInset),
      decoration: BoxDecoration(
        color: isDark ? MiudoColors.cardDark : MiudoColors.cardLight,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        border: Border.all(color: borderOf(context)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 38,
              height: 4,
              decoration: BoxDecoration(
                color: borderOf(context),
                borderRadius: BorderRadius.circular(999),
              ),
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'Nova conversa com o Miu',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          Text(
            'Pergunte sobre seu mês, metas ou o planejamento da família.',
            style: TextStyle(fontSize: 13, color: mutedOf(context)),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _quickPrompts
                .map(
                  (p) => ActionChip(
                    label: Text(
                      p,
                      style: const TextStyle(
                        fontSize: 12.2,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    backgroundColor: isDark
                        ? MiudoColors.inputDark
                        : MiudoColors.primarySoftLight,
                    side: BorderSide(color: borderOf(context)),
                    onPressed: () => _submit(p),
                  ),
                )
                .toList(),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _controller,
            autofocus: true,
            maxLines: 3,
            minLines: 1,
            textInputAction: TextInputAction.send,
            onSubmitted: (_) => _submit(),
            decoration: InputDecoration(
              hintText: 'Escreva sua pergunta...',
              filled: true,
              fillColor:
                  isDark ? MiudoColors.inputDark : MiudoColors.inputLight,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide(color: borderOf(context)),
              ),
            ),
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: MiudoColors.emerald,
                foregroundColor: Colors.white,
                minimumSize: const Size.fromHeight(48),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(MiudoRadii.pill),
                ),
              ),
              onPressed: _submit,
              child: const Text(
                'Iniciar conversa',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
