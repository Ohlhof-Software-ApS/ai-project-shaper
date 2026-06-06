import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:web_socket_channel/web_socket_channel.dart';

class MobilePage extends StatefulWidget {
  const MobilePage({super.key});

  @override
  State<MobilePage> createState() => _MobilePageState();
}

class _MobilePageState extends State<MobilePage> {
  final TextEditingController _ipController = TextEditingController(text: '192.168.1.100:8080');
  WebSocketChannel? _channel;
  List<dynamic> _jobs = [];
  bool _connected = false;

  void _connect() {
    final ip = _ipController.text.trim();
    if (ip.isEmpty) return;

    _channel?.sink.close();
    _channel = WebSocketChannel.connect(Uri.parse('ws://$ip/api/jobs/stream'));
    _channel!.stream.listen((data) {
      if (mounted) {
        setState(() {
          _jobs = jsonDecode(data);
        });
      }
    }, onError: (e) {
      setState(() => _connected = false);
    }, onDone: () {
      setState(() => _connected = false);
    });

    setState(() => _connected = true);
  }

  @override
  void dispose() {
    _channel?.sink.close();
    super.dispose();
  }

  Future<void> _triggerWorkflow(String path, Map<String, dynamic> body) async {
    final ip = _ipController.text.trim();
    try {
      await http.post(
        Uri.parse('http://$ip/api/workflows/$path'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(body),
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
    }
  }

  Future<void> _resolveJob(String id) async {
    final ip = _ipController.text.trim();
    try {
      await http.post(
        Uri.parse('http://$ip/api/jobs/$id/resolve'),
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
    }
  }

  Future<void> _pickFileAndSavePlan() async {
    final ip = _ipController.text.trim();
    String? targetPath;

    try {
      final res = await http.get(Uri.parse('http://$ip/api/fs/list'));
      final nodes = jsonDecode(res.body) as List;
      if (nodes.isNotEmpty) {
        targetPath = nodes.firstWhere((n) => !n['isDirectory'], orElse: () => null)?['path'];
      }
    } catch (_) {}

    if (targetPath != null) {
      await _triggerWorkflow('save_plan', {'targetPath': targetPath, 'prompt': 'Plan from remote'});
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Remote Control')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                    child: TextField(
                        controller: _ipController,
                        decoration:
                            const InputDecoration(labelText: 'IP Address (e.g. 192.168.1.100:8080)'))),
                const SizedBox(width: 8),
                ElevatedButton(onPressed: _connect, child: Text(_connected ? 'Reconnect' : 'Connect')),
              ],
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              children: [
                ElevatedButton(
                    onPressed: () => _triggerWorkflow('generic', {'prompt': 'Hello from remote'}),
                    child: const Text('Generic')),
                ElevatedButton(
                    onPressed: () => _triggerWorkflow('plan', {'prompt': 'Build a feature'}),
                    child: const Text('Plan')),
                ElevatedButton(
                    onPressed: () => _triggerWorkflow('artwork', {'prompt': 'Draw a cat'}),
                    child: const Text('Artwork')),
                ElevatedButton(onPressed: _pickFileAndSavePlan, child: const Text('Save Plan')),
              ],
            ),
            const Divider(),
            Expanded(
              child: ListView.builder(
                itemCount: _jobs.length,
                itemBuilder: (context, index) {
                  final job = _jobs[index];
                  final isWaiting = job['status'] == 'waiting';
                  return ListTile(
                    title: Text(job['type'] + ' - ' + job['status']),
                    subtitle: Text(job['prompt'], maxLines: 2),
                    trailing: isWaiting
                        ? ElevatedButton(
                            onPressed: () => _resolveJob(job['id']), child: const Text('Resolve'))
                        : null,
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
//TODO Refactor `_triggerWorkflow` to take a `LocalApiPayload` payload instead of a `Map<String, dynamic>` body, and call `jsonEncode(payload.toJson())`. Add specific wrapper methods: `_askGenericAssistant`, `_askPlanAssistant`, `_askArtworkAssistant`, and `_savePlan` that construct their corresponding payload classes and pass them to `_triggerWorkflow`. Update the UI buttons and `_pickFileAndSavePlan` to use these wrapper methods instead of raw maps. Finally, update the `_jobs` list to be `List<RemoteJob>`, parse the incoming JSON stream to this type, and update the `ListView.builder` to read from the typed `RemoteJob` instances.
