import 'package:flutter/material.dart';

import 'app_model.dart';

part 'benchmark_page.dart';
part 'line_chart.dart';

void main() => runApp(const GyarbApp());

const repetitionsPerSetting = 15;
const totalRuns = 180;

class GyarbApp extends StatefulWidget {
  const GyarbApp({super.key});
  @override
  State<GyarbApp> createState() => _GyarbAppState();
}

class _GyarbAppState extends State<GyarbApp> {
  final model = AppModel();
  bool dark = false;

  @override
  void initState() {
    super.initState();
    model.initialise();
  }

  @override
  void dispose() {
    model.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: model,
    builder: (_, _) => MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'GYARB model benchmark',
      theme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: const Color(0xff4555c7),
        brightness: dark ? Brightness.dark : Brightness.light,
        inputDecorationTheme: const InputDecorationTheme(
          border: OutlineInputBorder(),
        ),
      ),
      home: Shell(model: model, onTheme: () => setState(() => dark = !dark)),
    ),
  );
}

class Shell extends StatefulWidget {
  const Shell({super.key, required this.model, required this.onTheme});
  final AppModel model;
  final VoidCallback onTheme;
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int index = 0;
  String? previousStudyStatus;

  @override
  void initState() {
    super.initState();
    previousStudyStatus = widget.model.study?['status'] as String?;
    widget.model.addListener(_showCompletedReport);
  }

  void _showCompletedReport() {
    final status = widget.model.study?['status'] as String?;
    if (status == 'completed' &&
        previousStudyStatus != 'completed' &&
        mounted) {
      setState(() => index = 1);
    }
    previousStudyStatus = status;
  }

  @override
  void dispose() {
    widget.model.removeListener(_showCompletedReport);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      BenchmarkPage(model: widget.model),
      ResultsPage(model: widget.model),
    ];
    return Scaffold(
      appBar: AppBar(
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('GYARB', style: TextStyle(fontWeight: FontWeight.w700)),
            Text('GPT-4.1 vs GPT-5.6 Sol', style: TextStyle(fontSize: 12)),
          ],
        ),
        actions: [
          IconButton(
            onPressed: widget.onTheme,
            tooltip: 'Byt tema',
            icon: const Icon(Icons.dark_mode_outlined),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Row(
        children: [
          NavigationRail(
            selectedIndex: index,
            onDestinationSelected: (value) => setState(() => index = value),
            labelType: NavigationRailLabelType.all,
            destinations: const [
              NavigationRailDestination(
                icon: Icon(Icons.science_outlined),
                selectedIcon: Icon(Icons.science),
                label: Text('Test'),
              ),
              NavigationRailDestination(
                icon: Icon(Icons.analytics_outlined),
                selectedIcon: Icon(Icons.analytics),
                label: Text('Resultat'),
              ),
            ],
          ),
          const VerticalDivider(width: 1),
          Expanded(child: pages[index]),
        ],
      ),
    );
  }
}

class PageBody extends StatelessWidget {
  const PageBody({super.key, required this.title, required this.child});
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(28, 24, 28, 28),
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1080),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: Theme.of(
                context,
              ).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 20),
            Expanded(child: child),
          ],
        ),
      ),
    ),
  );
}

class ResultsPage extends StatelessWidget {
  const ResultsPage({super.key, required this.model});
  final AppModel model;

  @override
  Widget build(BuildContext context) {
    final study = model.study;
    final analysis = study?['analysis'];
    final groups = analysis is Map && analysis['groups'] is List
        ? (analysis['groups'] as List).whereType<Map>().toList()
        : <Map>[];
    return PageBody(
      title: 'Resultat',
      child: study == null
          ? const Center(child: Text('Kör testet för att se resultat här.'))
          : DefaultTabController(
              length: 2,
              child: Column(
                children: [
                  _ResultHeader(model: model),
                  const SizedBox(height: 14),
                  const TabBar(
                    tabs: [
                      Tab(text: 'Basomvandlare'),
                      Tab(text: 'Hastighetsbegränsare'),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Expanded(
                    child: TabBarView(
                      children: [
                        _TaskResults(
                          taskID: 'base-conversion-fixed-prompt',
                          groups: groups,
                          model: model,
                        ),
                        _TaskResults(
                          taskID: 'variable-rate-limiter-fixed-prompt',
                          groups: groups,
                          model: model,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

class _TaskResults extends StatelessWidget {
  const _TaskResults({
    required this.taskID,
    required this.groups,
    required this.model,
  });
  final String taskID;
  final List<Map> groups;
  final AppModel model;

  @override
  Widget build(BuildContext context) {
    final taskGroups = groups
        .where((group) => group['test_case_id'] == taskID)
        .toList();
    return ListView(
      children: [
        if (taskID == 'variable-rate-limiter-fixed-prompt')
          const Card(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'Tolka med försiktighet: detta var en enkel uppgift med tydlig tak-effekt. '
                'Fyra inställningar nådde 15/15 perfekta körningar. GPT-4.1 vid 0.2 och 1.5 nådde 14/15; '
                'med 15 körningar motsvarar det ungefär ±14,3 procentenheters 95 %-felmarginal. '
                'Små skillnader här kan därför bero på stickprovsvariation.',
              ),
            ),
          ),
        if (taskID == 'variable-rate-limiter-fixed-prompt')
          const SizedBox(height: 12),
        if (taskGroups.isNotEmpty) ...[
          _TaskCharts(groups: taskGroups),
          const SizedBox(height: 18),
        ],
        ...taskGroups.map((group) => _ResultCard(group: group)),
      ],
    );
  }
}

class _TaskCharts extends StatelessWidget {
  const _TaskCharts({required this.groups});
  final List<Map> groups;

  double _stat(Map group, String key, String field) {
    final value = group[key];
    return value is Map && value[field] is num
        ? (value[field] as num).toDouble()
        : 0;
  }

  @override
  Widget build(BuildContext context) {
    List<_MetricChart> chartsFor(String model) => [
      _MetricChart(
        title: 'Accuracy',
        unit: '%',
        groups: groups,
        model: model,
        value: (group) => _stat(group, 'correctness', 'average') * 100,
      ),
      _MetricChart(
        title: 'Poäng per körning',
        unit: '/ 10',
        groups: groups,
        model: model,
        value: (group) => _stat(group, 'points', 'average'),
      ),
      _MetricChart(
        title: 'Jaccard-likhet',
        unit: '',
        groups: groups,
        model: model,
        value: (group) => _stat(group, 'jaccard', 'mean'),
      ),
      _MetricChart(
        title: 'Kostnad per körning',
        unit: 'USD',
        groups: groups,
        model: model,
        value: (group) => _stat(group, 'estimated_cost', 'average'),
      ),
      _MetricChart(
        title: 'Tokens per körning',
        unit: 'tokens',
        groups: groups,
        model: model,
        value: (group) => _stat(group, 'total_tokens', 'average'),
      ),
      _MetricChart(
        title: 'Latens per körning',
        unit: 'ms',
        groups: groups,
        model: model,
        value: (group) => _stat(group, 'latency_ms', 'average'),
      ),
    ];
    Widget chartGrid(List<_MetricChart> charts) => LayoutBuilder(
      builder: (context, constraints) => Wrap(
        spacing: 14,
        runSpacing: 14,
        children: charts
            .map(
              (chart) => SizedBox(
                width: constraints.maxWidth < 760
                    ? constraints.maxWidth
                    : (constraints.maxWidth - 14) / 2,
                child: chart,
              ),
            )
            .toList(),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'GPT-4.1 — temperatur',
          style: Theme.of(
            context,
          ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        chartGrid(chartsFor('gpt-4.1')),
        const SizedBox(height: 22),
        Text(
          'GPT-5.6 Sol — reasoning effort',
          style: Theme.of(
            context,
          ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        chartGrid(chartsFor('gpt-5.6-sol')),
      ],
    );
  }
}

class _MetricChart extends StatelessWidget {
  const _MetricChart({
    required this.title,
    required this.unit,
    required this.groups,
    required this.model,
    required this.value,
  });
  final String title;
  final String unit;
  final List<Map> groups;
  final String model;
  final double Function(Map group) value;

  String _level(Map group) {
    final temperature = group['temperature'];
    if (temperature is num) return temperature.toStringAsFixed(1);
    switch (group['reasoning_effort']) {
      case 'low':
        return 'low';
      case 'medium':
        return 'medium';
      case 'high':
        return 'high';
    }
    return '—';
  }

  @override
  Widget build(BuildContext context) {
    final selected = groups.where((group) => group['model'] == model).toList();
    final labels = selected.map(_level).toList();
    final values = [selected.map(value).toList()];
    final scheme = Theme.of(context).colorScheme;
    final color = model == 'gpt-4.1' ? scheme.primary : scheme.tertiary;
    return Card(
      color: scheme.surfaceContainerLowest,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: Theme.of(
                context,
              ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 3),
            Row(
              children: [
                _LegendDot(
                  color: color,
                  label: model == 'gpt-4.1' ? 'Temperatur' : 'Reasoning effort',
                ),
              ],
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 180,
              width: double.infinity,
              child: CustomPaint(
                painter: _LineChartPainter(
                  labels: labels,
                  values: values,
                  unit: unit,
                  primary: color,
                  secondary: color,
                  grid: scheme.outlineVariant,
                  text: scheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ResultHeader extends StatelessWidget {
  const _ResultHeader({required this.model});
  final AppModel model;

  @override
  Widget build(BuildContext context) {
    final study = model.study!;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Wrap(
          spacing: 28,
          runSpacing: 12,
          children: [
            _Metric(label: 'Status', value: '${study['status']}'),
            _Metric(label: 'Planerade', value: '${study['planned_runs']}'),
            _Metric(label: 'Klart', value: '${study['completed_runs']}'),
            _Metric(label: 'Lyckade', value: '${study['successful_runs']}'),
          ],
        ),
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: Theme.of(context).textTheme.labelMedium),
      Text(
        value,
        style: Theme.of(
          context,
        ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
      ),
    ],
  );
}

class _ResultCard extends StatelessWidget {
  const _ResultCard({required this.group});
  final Map group;

  String _average(String key) {
    final stats = group[key];
    final value = stats is Map && stats['average'] is num
        ? (stats['average'] as num).toDouble()
        : 0;
    return value.toStringAsFixed(1);
  }

  double _stat(String key, String field) {
    final stats = group[key];
    return stats is Map && stats[field] is num
        ? (stats[field] as num).toDouble()
        : 0;
  }

  String _money(double value) => 'USD ${value.toStringAsFixed(4)}';

  String _points() {
    final correctness = group['correctness'];
    final average = correctness is Map && correctness['average'] is num
        ? (correctness['average'] as num).toDouble()
        : 0;
    return '${(average * 10).toStringAsFixed(1)} / 10';
  }

  @override
  Widget build(BuildContext context) {
    final jaccard = group['jaccard'];
    final similarity = jaccard is Map && jaccard['mean'] is num
        ? (jaccard['mean'] as num).toDouble()
        : 0;
    final pricing = group['token_pricing'];
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${group['configuration_label']}',
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 28,
              runSpacing: 12,
              children: [
                _Metric(label: 'Körningar', value: '${group['runs']}'),
                _Metric(label: 'Snittpoäng', value: _points()),
                _Metric(label: 'Jaccard', value: similarity.toStringAsFixed(3)),
                _Metric(label: 'Snitt tokens', value: _average('total_tokens')),
                _Metric(
                  label: 'Kostnad / körning',
                  value: _money(_stat('estimated_cost', 'average')),
                ),
                _Metric(
                  label: 'Kostnad / block',
                  value: _money(_stat('estimated_cost', 'sum')),
                ),
                _Metric(
                  label: 'Snitt latens ms',
                  value: _average('latency_ms'),
                ),
              ],
            ),
            if (pricing is Map) ...[
              const SizedBox(height: 14),
              Text(
                'Prissättning som användes (per 1M tokens): input ${_money((pricing['input_per_million_tokens'] as num?)?.toDouble() ?? 0)} · output ${_money((pricing['output_per_million_tokens'] as num?)?.toDouble() ?? 0)}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
