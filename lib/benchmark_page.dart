part of 'main.dart';

class BenchmarkPage extends StatefulWidget {
  const BenchmarkPage({super.key, required this.model});
  final AppModel model;
  @override
  State<BenchmarkPage> createState() => _BenchmarkPageState();
}

class _BenchmarkPageState extends State<BenchmarkPage> {
  Future<void> _confirmRun() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Starta 180 API-anrop?'),
        content: const Text(
          'Detta kör de två fasta uppgifterna 15 gånger för vardera av tre '
          'korrelerade inställningar och båda modellerna. Varje körning gör '
          'exakt ett API-anrop, utan output-token-gräns.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Avbryt'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Starta testet'),
          ),
        ],
      ),
    );
    if (confirmed == true) await widget.model.startBenchmark();
  }

  @override
  Widget build(BuildContext context) {
    final model = widget.model;
    return PageBody(
      title: 'Automatiskt modelltest',
      child: ListView(
        children: [
          _ConnectionStatus(model: model),
          const SizedBox(height: 18),
          const _DesignSummary(),
          const SizedBox(height: 18),
          Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Tre korrelerade determinismnivåer',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Temperaturen används direkt för GPT-4.1. GPT-5.6 Sol '
                    'använder den korrelerade reasoning-nivån; kontrollerna '
                    'är inte en exakt parameteröversättning.',
                  ),
                  const SizedBox(height: 18),
                  const Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      Chip(label: Text('GPT-4.1: temperatur 0.2 · Sol: low')),
                      Chip(
                        label: Text('GPT-4.1: temperatur 0.8 · Sol: medium'),
                      ),
                      Chip(label: Text('GPT-4.1: temperatur 1.5 · Sol: high')),
                    ],
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Kalibrering: 0.2 → low (light) · 0.8 → medium · '
                    '1.5 → high. '
                    'Ingen output-token-gräns används.',
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),
          _StudyStatus(model: model),
          const SizedBox(height: 16),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              FilledButton.icon(
                onPressed:
                    model.connected && !model.sending && model.apiKeyConfigured
                    ? _confirmRun
                    : null,
                icon: const Icon(Icons.play_arrow),
                label: const Text('Starta 180 körningar'),
              ),
            ],
          ),
          if (model.connected && !model.apiKeyConfigured) ...[
            const SizedBox(height: 10),
            const Text(
              'Backend saknar GPT_KEY.txt. Lägg till '
              'nyckeln och anslut igen för att starta betalda anrop.',
            ),
          ],
          if (model.error case final error?) ...[
            const SizedBox(height: 12),
            Text(
              error,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ],
        ],
      ),
    );
  }
}

class _DesignSummary extends StatelessWidget {
  const _DesignSummary();

  @override
  Widget build(BuildContext context) {
    const items = [
      (
        Icons.description_outlined,
        '2 fasta uppgifter',
        'Konvertering + limiter',
      ),
      (Icons.smart_toy_outlined, '2 modeller', 'GPT-4.1 + GPT-5.6 Sol'),
      (Icons.repeat, '15 repetitioner', 'Per uppgift, modell och nivå'),
      (Icons.functions, '180 körningar', '2 × 3 × 2 × 15'),
      (
        Icons.all_inclusive,
        'Ingen output-token-gräns',
        'Modellens egen gräns gäller',
      ),
      (
        Icons.looks_one_outlined,
        '1 API-anrop per körning',
        'Inga automatiska omförsök',
      ),
    ];
    return LayoutBuilder(
      builder: (context, constraints) => Wrap(
        spacing: 10,
        runSpacing: 10,
        children: items
            .map(
              (item) => Container(
                width: constraints.maxWidth < 720
                    ? (constraints.maxWidth - 10) / 2
                    : (constraints.maxWidth - 20) / 3,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: Theme.of(context).colorScheme.outlineVariant,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(item.$1),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.$2,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          Text(
                            item.$3,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            )
            .toList(),
      ),
    );
  }
}

class _ConnectionStatus extends StatelessWidget {
  const _ConnectionStatus({required this.model});
  final AppModel model;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
    decoration: BoxDecoration(
      color: model.connected
          ? Colors.green.withValues(alpha: .12)
          : Theme.of(context).colorScheme.errorContainer,
      borderRadius: BorderRadius.circular(10),
    ),
    child: Row(
      children: [
        Icon(
          model.connected ? Icons.check_circle : Icons.error_outline,
          color: model.connected
              ? Colors.green.shade700
              : Theme.of(context).colorScheme.error,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            model.connected
                ? 'Backend ansluten · fast testpaket laddat'
                : 'Backend eller testpaket saknas',
          ),
        ),
        TextButton(
          onPressed: model.checkConnection,
          child: const Text('Testa igen'),
        ),
      ],
    ),
  );
}

class _StudyStatus extends StatelessWidget {
  const _StudyStatus({required this.model});
  final AppModel model;

  @override
  Widget build(BuildContext context) {
    final study = model.study;
    if (study == null && !model.sending) return const SizedBox.shrink();
    final status = model.sending ? 'validerar' : '${study?['status'] ?? '—'}';
    final planned = (study?['planned_runs'] as num?)?.toInt() ?? totalRuns;
    final completed = (study?['completed_runs'] as num?)?.toInt() ?? 0;
    final progress = planned == 0 ? 0.0 : completed / planned;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (model.sending || status == 'running') ...[
                  const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  const SizedBox(width: 10),
                ] else
                  const Icon(Icons.task_alt),
                Text(
                  'Status: $status',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const Spacer(),
                Text('$completed / $planned'),
              ],
            ),
            if (status == 'running') ...[
              const SizedBox(height: 12),
              LinearProgressIndicator(value: progress.clamp(0, 1)),
            ],
          ],
        ),
      ),
    );
  }
}
