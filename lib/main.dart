import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() => runApp(const GyarbApp());

class Api {
  Api(this.url);
  String url;
  Uri _uri(String path) =>
      Uri.parse('${url.replaceFirst(RegExp(r'/$'), '')}$path');
  Future<dynamic> get(String path) => _send(http.get(_uri(path)));
  Future<dynamic> post(String path, Map<String, dynamic> data) => _send(
    http.post(
      _uri(path),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode(data),
    ),
  );
  Future<http.Response> download(String path) => http.get(_uri(path));
  Future<dynamic> _send(Future<http.Response> request) async {
    try {
      final response = await request.timeout(const Duration(seconds: 60));
      final data = jsonDecode(response.body);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw ApiException(
          data is Map
              ? '${data['error'] ?? 'HTTP-fel'}'
              : 'HTTP-fel ${response.statusCode}',
        );
      }
      return data;
    } on SocketException {
      throw ApiException('Kunde inte nå backend på $url.');
    } on TimeoutException {
      throw ApiException('Anropet tog för lång tid.');
    }
  }
}

class ApiException implements Exception {
  const ApiException(this.message);
  final String message;
  @override
  String toString() => message;
}

class AppModel extends ChangeNotifier {
  AppModel() : api = Api('http://localhost:8080');
  final Api api;
  static const temperatureModel = 'gpt-4.1';
  static const reasoningModel = 'gpt-5.6-sol';
  static const studyModels = [temperatureModel, reasoningModel];
  List<String> availableBackendModels = [];
  String selectedModel = temperatureModel;
  double temperature = 0.7;
  String reasoningEffort = 'medium';
  bool connected = false;
  bool sending = false;
  String? error;
  String output = '';
  Map<String, dynamic>? metering;
  Map<String, dynamic>? study;
  Timer? studyTimer;
  String? exportPath;

  Future<void> initialise() async {
    api.url =
        (await SharedPreferences.getInstance()).getString('backend_url') ??
        api.url;
    await checkConnection();
  }

  Future<void> saveUrl(String value) async {
    api.url = value.trim();
    await (await SharedPreferences.getInstance()).setString(
      'backend_url',
      api.url,
    );
    await checkConnection();
  }

  Future<void> checkConnection() async {
    try {
      await api.get('/health');
      final result = await api.get('/v1/models');
      availableBackendModels =
          ((result['data'] as List?) ?? [])
              .map((item) => '${item['id']}')
              .toList()
            ..sort();
      connected = true;
      error = null;
    } catch (e) {
      connected = false;
      availableBackendModels = [];
      error = '$e';
    }
    notifyListeners();
  }

  void selectModel(String? value) {
    if (value != null && studyModels.contains(value)) selectedModel = value;
    notifyListeners();
  }

  Future<void> runPrompt(String prompt) async {
    if (!connected || prompt.trim().isEmpty) return;
    sending = true;
    output = '';
    error = null;
    notifyListeners();
    try {
      final request = <String, dynamic>{
        'model': selectedModel,
        'input': prompt.trim(),
        'store': false,
      };
      if (selectedModel == temperatureModel)
        request['temperature'] = temperature;
      if (selectedModel == reasoningModel)
        request['reasoning'] = {'effort': reasoningEffort};
      final result = Map<String, dynamic>.from(
        await api.post('/v1/responses', request),
      );
      metering = result['metering'] is Map
          ? Map<String, dynamic>.from(result['metering'])
          : null;
      output =
          _outputText(result['response']) ??
          'Backend returnerade inget synligt outputfält.';
    } catch (e) {
      error = '$e';
    }
    sending = false;
    notifyListeners();
  }

  Map<String, dynamic> studyRequest({
    required String prompt,
    required int repetitions,
    required bool paid,
  }) {
    final isTemperature = selectedModel == temperatureModel;
    final config = <String, dynamic>{
      'id': isTemperature
          ? 'gpt-41-temperature-${temperature.toStringAsFixed(1)}'
          : 'gpt-56-sol-reasoning-$reasoningEffort',
      'label': isTemperature
          ? 'GPT-4.1 · temperatur $temperature'
          : 'GPT-5.6 Sol · reasoning $reasoningEffort',
      'system': isTemperature ? 'system_1' : 'system_2',
      'model': selectedModel,
    };
    if (isTemperature) config['temperature'] = temperature;
    if (!isTemperature) config['reasoning_effort'] = reasoningEffort;
    return {
      'name': 'Automatiskt kodtest',
      'repetitions': repetitions,
      'base_request': {
        'max_output_tokens': 2000,
        'store': false,
        'service_tier': 'default',
      },
      'test_cases': [
        {
          'id': 'code-task',
          'title': 'Codingprompt',
          'domain': 'code',
          'prompt': prompt,
          'task': {
            'id': 'custom-go-task',
            'title': 'Tillfällig rubric',
            'language': 'go',
            'prompt_profile': 'go-cs50-v1',
            'requirements': [
              {
                'id': 'one_go_block',
                'description': 'Ett Go-kodblock',
                'check': 'single_go_code_block',
              },
              {
                'id': 'valid_go',
                'description': 'Koden parsas',
                'check': 'go_parses',
              },
              {'id': 'formatted', 'description': 'gofmt', 'check': 'gofmt'},
            ],
          },
          'similarity': {
            'source': 'code',
            'tokenizer': 'go_tokens',
            'shingle_size': 1,
            'ignore_comments': true,
          },
          'execution': {
            'enabled': false,
            'runtime': 'go',
            'container_image': 'golang:1.22-alpine',
            'timeout_ms': 5000,
            'test_harness': '',
          },
        },
      ],
      'configurations': [config],
      'dry_run': !paid,
      'confirm_run': paid,
    };
  }

  Future<bool> startStudy(Map<String, dynamic> request) async {
    try {
      study = Map<String, dynamic>.from(await api.post('/v1/studies', request));
      error = null;
      if (request['confirm_run'] == true) _pollStudy();
      notifyListeners();
      return true;
    } catch (e) {
      error = '$e';
      notifyListeners();
      return false;
    }
  }

  void _pollStudy() {
    studyTimer?.cancel();
    studyTimer = Timer.periodic(const Duration(seconds: 2), (timer) async {
      try {
        study = Map<String, dynamic>.from(
          await api.get('/v1/studies/${study!['id']}'),
        );
        if (['completed', 'failed', 'cancelled'].contains(study!['status']))
          timer.cancel();
        notifyListeners();
      } catch (e) {
        error = '$e';
        notifyListeners();
      }
    });
  }

  Future<void> exportStudy() async {
    if (study == null) return;
    try {
      final directory = await getApplicationDocumentsDirectory();
      final output = Directory('${directory.path}/GYARB-resultat');
      await output.create(recursive: true);
      final id = study!['id'];
      final records = await api.get('/v1/studies/$id/records');
      final analysis = await api.get('/v1/studies/$id/analysis');
      final csv = await api.download('/v1/studies/$id/export.csv');
      await File(
        '${output.path}/$id-records.json',
      ).writeAsString(const JsonEncoder.withIndent('  ').convert(records));
      await File(
        '${output.path}/$id-analysis.json',
      ).writeAsString(const JsonEncoder.withIndent('  ').convert(analysis));
      await File('${output.path}/$id-export.csv').writeAsBytes(csv.bodyBytes);
      exportPath = output.path;
      notifyListeners();
    } catch (e) {
      error = '$e';
      notifyListeners();
    }
  }

  String? _outputText(dynamic response) {
    if (response is! Map) return null;
    if (response['output_text'] is String)
      return response['output_text'] as String;
    final output = response['output'];
    if (output is List) {
      final text = <String>[];
      for (final item in output.whereType<Map>()) {
        final content = item['content'];
        if (content is List) {
          for (final part in content.whereType<Map>()) {
            if (part['text'] is String) text.add(part['text'] as String);
          }
        }
      }
      if (text.isNotEmpty) return text.join('\n');
    }
    return null;
  }

  @override
  void dispose() {
    studyTimer?.cancel();
    super.dispose();
  }
}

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
      theme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: Colors.indigo,
        brightness: dark ? Brightness.dark : Brightness.light,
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
  @override
  Widget build(BuildContext context) {
    final pages = [
      Workspace(model: widget.model),
      AutomatedStudy(model: widget.model),
      Metrics(model: widget.model),
      Correctness(model: widget.model),
      Settings(model: widget.model),
    ];
    return Scaffold(
      appBar: AppBar(
        title: const Text('GYARB'),
        actions: [
          IconButton(
            onPressed: widget.onTheme,
            tooltip: 'Byt tema',
            icon: const Icon(Icons.dark_mode),
          ),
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
                icon: Icon(Icons.code),
                label: Text('Kör kod'),
              ),
              NavigationRailDestination(
                icon: Icon(Icons.repeat),
                label: Text('Automatiskt test'),
              ),
              NavigationRailDestination(
                icon: Icon(Icons.compare_arrows),
                label: Text('Jaccardlikhet'),
              ),
              NavigationRailDestination(
                icon: Icon(Icons.verified_outlined),
                label: Text('Korrekthet'),
              ),
              NavigationRailDestination(
                icon: Icon(Icons.settings_outlined),
                label: Text('Inställningar'),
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
    padding: const EdgeInsets.all(28),
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1080),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Theme.of(context).textTheme.headlineMedium),
            const SizedBox(height: 20),
            Expanded(child: child),
          ],
        ),
      ),
    ),
  );
}

class ModelParameterPicker extends StatelessWidget {
  const ModelParameterPicker({super.key, required this.model});
  final AppModel model;
  @override
  Widget build(BuildContext context) {
    if (model.selectedModel == AppModel.temperatureModel) {
      return SizedBox(
        width: 220,
        child: TextFormField(
          key: ValueKey('temperature-${model.selectedModel}'),
          initialValue: '${model.temperature}',
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(
            labelText: 'Temperatur',
            helperText: 'Eget värde från 0 till 2',
          ),
          onChanged: (value) {
            final parsed = double.tryParse(value.replaceAll(',', '.'));
            if (parsed != null && parsed >= 0 && parsed <= 2)
              model.temperature = parsed;
          },
        ),
      );
    }
    return SizedBox(
      width: 220,
      child: DropdownButtonFormField<String>(
        key: ValueKey('effort-${model.selectedModel}'),
        initialValue: model.reasoningEffort,
        decoration: const InputDecoration(labelText: 'Reasoning effort'),
        items: const ['none', 'low', 'medium', 'high', 'xhigh', 'max']
            .map((value) => DropdownMenuItem(value: value, child: Text(value)))
            .toList(),
        onChanged: (value) {
          if (value != null) model.reasoningEffort = value;
        },
      ),
    );
  }
}

class Workspace extends StatefulWidget {
  const Workspace({super.key, required this.model});
  final AppModel model;
  @override
  State<Workspace> createState() => _WorkspaceState();
}

class _WorkspaceState extends State<Workspace> {
  final prompt = TextEditingController();
  @override
  void dispose() {
    prompt.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final model = widget.model;
    return PageBody(
      title: 'Kör en codingprompt',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _ConnectionStatus(model: model),
          const SizedBox(height: 20),
          DropdownButtonFormField<String>(
            key: ValueKey('workspace-model-${model.selectedModel}'),
            initialValue: model.selectedModel,
            decoration: const InputDecoration(labelText: 'Modell'),
            items: AppModel.studyModels
                .map((item) => DropdownMenuItem(value: item, child: Text(item)))
                .toList(),
            onChanged: model.connected ? model.selectModel : null,
          ),
          const SizedBox(height: 12),
          ModelParameterPicker(model: model),
          const SizedBox(height: 16),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: _Editor(
                    title: 'Din codingprompt',
                    controller: prompt,
                    readOnly: false,
                  ),
                ),
                const SizedBox(width: 18),
                Expanded(
                  child: _Output(text: model.output, loading: model.sending),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              FilledButton.icon(
                onPressed: model.connected && !model.sending
                    ? () => model.runPrompt(prompt.text)
                    : null,
                icon: const Icon(Icons.play_arrow),
                label: const Text('Kör prompt'),
              ),
              if (model.error != null) ...[
                const SizedBox(width: 16),
                Expanded(
                  child: Text(
                    model.error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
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
          ? Colors.green.withValues(alpha: .13)
          : Theme.of(context).colorScheme.errorContainer,
      borderRadius: BorderRadius.circular(8),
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
        Text(
          model.connected
              ? 'Ansluten till backend'
              : 'Inte ansluten till backend',
        ),
        const Spacer(),
        TextButton(
          onPressed: model.checkConnection,
          child: const Text('Testa igen'),
        ),
      ],
    ),
  );
}

class _Editor extends StatelessWidget {
  const _Editor({
    required this.title,
    required this.controller,
    required this.readOnly,
  });
  final String title;
  final TextEditingController controller;
  final bool readOnly;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(title, style: Theme.of(context).textTheme.titleMedium),
      const SizedBox(height: 8),
      Expanded(
        child: TextField(
          controller: controller,
          readOnly: readOnly,
          expands: true,
          maxLines: null,
          minLines: null,
          textAlignVertical: TextAlignVertical.top,
          style: const TextStyle(fontFamily: 'monospace'),
          decoration: const InputDecoration(
            border: OutlineInputBorder(),
            hintText: 'Klistra in din Go-uppgift här...',
          ),
        ),
      ),
    ],
  );
}

class _Output extends StatelessWidget {
  const _Output({required this.text, required this.loading});
  final String text;
  final bool loading;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text('Output', style: Theme.of(context).textTheme.titleMedium),
      const SizedBox(height: 8),
      Expanded(
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            border: Border.all(color: Theme.of(context).colorScheme.outline),
            borderRadius: BorderRadius.circular(4),
          ),
          child: loading
              ? const Center(child: CircularProgressIndicator())
              : SelectableText(
                  text.isEmpty ? 'Output visas här när du kör prompten.' : text,
                  style: const TextStyle(fontFamily: 'monospace'),
                ),
        ),
      ),
    ],
  );
}

class AutomatedStudy extends StatefulWidget {
  const AutomatedStudy({super.key, required this.model});
  final AppModel model;
  @override
  State<AutomatedStudy> createState() => _AutomatedStudyState();
}

class _AutomatedStudyState extends State<AutomatedStudy> {
  final prompt = TextEditingController();

  @override
  void dispose() {
    prompt.dispose();
    super.dispose();
  }

  Map<String, dynamic>? request(bool paid) {
    if (prompt.text.trim().isEmpty) return null;
    return widget.model.studyRequest(
      prompt: prompt.text,
      repetitions: 20,
      paid: paid,
    );
  }

  Future<void> dryRun() async {
    final value = request(false);
    if (value == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Skriv en prompt och välj en modell.')),
      );
      return;
    }
    await widget.model.startStudy(value);
  }

  Future<void> confirmRun() async {
    final value = request(true);
    if (value == null) return;
    await widget.model.startStudy(value);
  }

  @override
  Widget build(BuildContext context) {
    final model = widget.model;
    final state = model.study;
    final planned = (state?['planned_runs'] ?? 0) as int;
    final complete = (state?['completed_runs'] ?? 0) as int;
    final terminal = [
      'completed',
      'failed',
      'cancelled',
    ].contains(state?['status']);
    return PageBody(
      title: 'Automatiskt test',
      child: ListView(
        children: [
          const Text(
            'Kör samma codingprompt automatiskt 20 gånger. Börja alltid med torrkörning; den använder inga API-tokens.',
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<String>(
            key: ValueKey('study-model-${model.selectedModel}'),
            initialValue: model.selectedModel,
            decoration: const InputDecoration(labelText: 'Modell'),
            items: AppModel.studyModels
                .map(
                  (value) => DropdownMenuItem(value: value, child: Text(value)),
                )
                .toList(),
            onChanged: model.connected ? model.selectModel : null,
          ),
          const SizedBox(height: 12),
          ModelParameterPicker(model: model),
          const SizedBox(height: 12),
          TextField(
            controller: prompt,
            minLines: 5,
            maxLines: 8,
            style: const TextStyle(fontFamily: 'monospace'),
            decoration: const InputDecoration(
              labelText: 'Codingprompt',
              border: OutlineInputBorder(),
              hintText: 'Skriv uppgiften som ska köras 20 gånger...',
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            'Antal körningar: 20 (fast för studien). Varje körning får samma valda parameter.',
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              FilledButton.icon(
                onPressed: model.connected ? dryRun : null,
                icon: const Icon(Icons.fact_check_outlined),
                label: const Text('Torrkörning'),
              ),
              const SizedBox(width: 12),
              OutlinedButton.icon(
                onPressed: state?['status'] == 'planned'
                    ? () => showDialog(
                        context: context,
                        builder: (dialog) => AlertDialog(
                          title: const Text('Starta 20 verkliga anrop?'),
                          content: const Text(
                            'Detta använder API-tokens. Kontrollera torrkörningen först. Resultaten sparas i backend och kan exporteras som JSON och CSV.',
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(dialog),
                              child: const Text('Avbryt'),
                            ),
                            FilledButton(
                              onPressed: () {
                                Navigator.pop(dialog);
                                confirmRun();
                              },
                              child: const Text('Starta test'),
                            ),
                          ],
                        ),
                      )
                    : null,
                icon: const Icon(Icons.play_arrow),
                label: const Text('Starta test'),
              ),
            ],
          ),
          if (state != null) ...[
            const Divider(height: 36),
            Text(
              'Status: ${state['status']}',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            LinearProgressIndicator(
              value: planned == 0 ? 0 : complete / planned,
            ),
            Text(
              '$complete av $planned körningar · lyckade ${state['successful_runs'] ?? 0} · misslyckade ${state['failed_runs'] ?? 0}',
            ),
            if (!terminal)
              Text(
                'Kör just nu: ${state['current_test_case'] ?? '—'} · repetition ${state['current_repetition'] ?? '—'}',
              ),
            if (terminal) ...[
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: model.exportStudy,
                icon: const Icon(Icons.save_alt),
                label: const Text('Spara resultatfiler'),
              ),
              if (model.exportPath != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text('Sparat i: ${model.exportPath}'),
                ),
            ],
          ],
          if (model.error != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                model.error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
        ],
      ),
    );
  }
}

class Metrics extends StatelessWidget {
  const Metrics({super.key, required this.model});
  final AppModel model;
  @override
  Widget build(BuildContext context) => PageBody(
    title: 'Jaccardlikhet',
    child: ListView(
      children: [
        const Text(
          'Jaccardlikhet jämför hur lika svar från flera körningar är. Kör en studie med upprepningar för att få ett värde.',
        ),
        const SizedBox(height: 20),
        MetricCard(
          label: 'Jaccardlikhet',
          value: '—',
          explanation:
              'Kräver minst två körningar av samma testfall och konfiguration.',
        ),
        MetricCard(
          label: 'Textvariation',
          value: '—',
          explanation: 'Beräknas som 1 − Jaccardlikhet.',
        ),
      ],
    ),
  );
}

class Correctness extends StatelessWidget {
  const Correctness({super.key, required this.model});
  final AppModel model;
  @override
  Widget build(BuildContext context) => PageBody(
    title: 'Korrekthetsindex',
    child: ListView(
      children: [
        const Text(
          'Korrekthetsindex räknas från en definierad Go-rubrik. Det visas efter en studie, inte för en enstaka prompt.',
        ),
        const SizedBox(height: 20),
        MetricCard(
          label: 'Korrekthet',
          value: '—',
          explanation: 'Andel godkända rubric points.',
        ),
        MetricCard(
          label: 'Go parse / gofmt',
          value: '—',
          explanation: 'Kontrolleras i backendens studieutvärdering.',
        ),
      ],
    ),
  );
}

class MetricCard extends StatelessWidget {
  const MetricCard({
    super.key,
    required this.label,
    required this.value,
    required this.explanation,
  });
  final String label, value, explanation;
  @override
  Widget build(BuildContext context) => Card(
    child: ListTile(
      title: Text(label),
      trailing: Text(value, style: Theme.of(context).textTheme.headlineSmall),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Text(explanation),
      ),
    ),
  );
}

class Settings extends StatefulWidget {
  const Settings({super.key, required this.model});
  final AppModel model;
  @override
  State<Settings> createState() => _SettingsState();
}

class _SettingsState extends State<Settings> {
  late final TextEditingController url;
  @override
  void initState() {
    super.initState();
    url = TextEditingController(text: widget.model.api.url);
  }

  @override
  void dispose() {
    url.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PageBody(
    title: 'Inställningar',
    child: ListView(
      children: [
        const Text('Backend-URL sparas endast lokalt på datorn.'),
        const SizedBox(height: 16),
        TextField(
          controller: url,
          decoration: const InputDecoration(
            labelText: 'Backend-URL',
            hintText: 'http://localhost:8080',
          ),
        ),
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton(
            onPressed: () => widget.model.saveUrl(url.text),
            child: const Text('Spara'),
          ),
        ),
      ],
    ),
  );
}
