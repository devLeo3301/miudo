import 'package:flutter/material.dart';

import '../theme/miudo_theme.dart';
import 'common.dart';

/// Compact Tico prompt card displayed on the Home screen.
class MiudoBotHomeWidget extends StatefulWidget {
  const MiudoBotHomeWidget({
    super.key,
    required this.onSubmit,
    required this.onOpenTickets,
  });

  final ValueChanged<String> onSubmit;
  final VoidCallback onOpenTickets;

  @override
  State<MiudoBotHomeWidget> createState() => _MiudoBotHomeWidgetState();
}

class _MiudoBotHomeWidgetState extends State<MiudoBotHomeWidget> {
  final TextEditingController _controller = TextEditingController();

  static const List<String> _suggestions = <String>[
    'Quanto posso gastar hoje?',
    'Resumir meu mês',
    'Posso parcelar algo?',
  ];

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _send([String? preset]) {
    final text = (preset ?? _controller.text).trim();
    if (text.isEmpty) return;
    _controller.clear();
    widget.onSubmit(text);
  }

  @override
  Widget build(BuildContext context) {
    final accent = accentOf(context);
    final isDark = isDarkOf(context);
    final inputFill = isDark ? MiudoColors.cardDark : Colors.white;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: primarySoftOf(context),
        borderRadius: BorderRadius.circular(MiudoRadii.md),
        border: Border.all(color: borderOf(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Image.asset(
                  'assets/miudo_assistant.png',
                  width: 52,
                  height: 52,
                  fit: BoxFit.contain,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Miu',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      'Como posso te ajudar hoje?',
                      style: TextStyle(
                        fontSize: 12,
                        color: mutedOf(context),
                      ),
                    ),
                  ],
                ),
              ),
              TextButton(
                onPressed: widget.onOpenTickets,
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  foregroundColor: accent,
                ),
                child: const Text(
                  'Atendimentos',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _controller,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => _send(),
                  decoration: InputDecoration(
                    hintText: 'Ex.: quanto posso gastar hoje?',
                    filled: true,
                    fillColor: inputFill,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(MiudoRadii.md),
                      borderSide: BorderSide(color: borderOf(context)),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(MiudoRadii.md),
                      borderSide: BorderSide(color: borderOf(context)),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(
                onPressed: _send,
                tooltip: 'Enviar mensagem',
                icon: const Icon(Icons.arrow_upward_rounded, size: 20),
                style: IconButton.styleFrom(
                  backgroundColor: accent,
                  foregroundColor:
                      isDark ? MiudoColors.onEmeraldDark : Colors.white,
                  minimumSize: const Size(42, 42),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final chip in _suggestions)
                ActionChip(
                  label: Text(
                    chip,
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  visualDensity: VisualDensity.compact,
                  backgroundColor: inputFill,
                  side: BorderSide(color: borderOf(context)),
                  shape: const StadiumBorder(),
                  onPressed: () => _send(chip),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
