import 'package:flutter/material.dart';

import 'common.dart';

class InteractiveTourStep {
  const InteractiveTourStep({
    required this.stepNumber,
    required this.expectedTabIndex,
    required this.nextTabIndex,
    required this.title,
    required this.instruction,
    required this.actionHint,
  });

  final int stepNumber;
  final int expectedTabIndex;

  /// Tab index the user must tap to advance (`null` on the final step).
  final int? nextTabIndex;
  final String title;
  final String instruction;
  final String actionHint;
}

class InteractiveTourBanner extends StatelessWidget {
  const InteractiveTourBanner({
    super.key,
    required this.stepIndex,
    required this.onDismissForLater,
    required this.onComplete,
  });

  final int stepIndex;
  final VoidCallback onDismissForLater;
  final VoidCallback onComplete;

  static const steps = <InteractiveTourStep>[
    InteractiveTourStep(
      stepNumber: 1,
      expectedTabIndex: 0,
      nextTabIndex: 1,
      title: '1/5 • Tela Inicial',
      instruction:
          'Aqui você acompanha o resumo da sua renda e sobra livre. Para continuar, toque na aba Planejamento abaixo.',
      actionHint: 'Toque em "Planejamento" na barra inferior ↓',
    ),
    InteractiveTourStep(
      stepNumber: 2,
      expectedTabIndex: 1,
      nextTabIndex: 2,
      title: '2/5 • Planejamento',
      instruction:
          'O Miúdo divide suas contas antes do vencimento e fecha a semana quando você guarda tudo. Agora toque em Contas abaixo.',
      actionHint: 'Toque em "Contas" na barra inferior ↓',
    ),
    InteractiveTourStep(
      stepNumber: 3,
      expectedTabIndex: 2,
      nextTabIndex: 3,
      title: '3/5 • Contas, Parceladas e Objetivos',
      instruction:
          'Cadastre contas fixas/variáveis, parceladas e simule Objetivos de 1 a 10 meses. Agora toque em Cartões abaixo.',
      actionHint: 'Toque em "Cartões" na barra inferior ↓',
    ),
    InteractiveTourStep(
      stepNumber: 4,
      expectedTabIndex: 3,
      nextTabIndex: 4,
      title: '4/5 • Cartões e Faturas',
      instruction:
          'Acompanhe faturas por mês, assinaturas e aumente o limite pelo banco ou por caixinha. Agora toque em Carteira abaixo.',
      actionHint: 'Toque em "Carteira" na barra inferior ↓',
    ),
    InteractiveTourStep(
      stepNumber: 5,
      expectedTabIndex: 4,
      nextTabIndex: null,
      title: '5/5 • Carteira (Caixinhas e Gastos)',
      instruction:
          'Aqui ficam suas caixinhas, reposições e o registro de gastos para ver no fim do mês com o que você gastou. Tudo pronto!',
      actionHint: 'Toque em "Concluir tutorial" para finalizar.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final step = steps[stepIndex.clamp(0, steps.length - 1)];
    final accent = accentOf(context);
    final isLast = step.nextTabIndex == null;

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
        child: Material(
          elevation: 8,
          borderRadius: BorderRadius.circular(20),
          color: Theme.of(context).colorScheme.surface,
          child: Container(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: accent, width: 1.6),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.touch_app_rounded, size: 18, color: accent),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        step.title,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          color: accent,
                        ),
                      ),
                    ),
                    TextButton(
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      onPressed: onDismissForLater,
                      child: const Text('Depois'),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  step.instruction,
                  style: const TextStyle(fontSize: 13.2, height: 1.38),
                ),
                const SizedBox(height: 10),
                if (isLast)
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      key: const ValueKey('complete_interactive_tour_button'),
                      onPressed: onComplete,
                      icon: const Icon(Icons.check_circle_rounded, size: 18),
                      label: const Text('Concluir tutorial'),
                    ),
                  )
                else
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      step.actionHint,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12.2,
                        fontWeight: FontWeight.w700,
                        color: accent,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
