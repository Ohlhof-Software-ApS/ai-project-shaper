import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'client_models/local_api_responses.dart';
import 'data/local_server_data_source.dart';

class MobilePage extends StatefulWidget {
  const MobilePage({super.key});

  @override
  State<MobilePage> createState() => _MobilePageState();
}

class _MobilePageState extends State<MobilePage> {
  final TextEditingController _ipController = TextEditingController(text: '192.168.1.100:8090');

  LocalServerDataSource? _dataSource;
  WebSocketChannel? _channel;
  List<RemoteJob> _jobs = [];
  bool _connected = false;

  void _connect() {
    final ip = _ipController.text.trim();
    if (ip.isEmpty) return;

    // Initialize the new pristine data source
    _dataSource = LocalServerDataSource(ipAddress: ip);

    // Setup the websocket
    _channel?.sink.close();
    _channel = _dataSource!.streamJobs();

    _channel!.stream.listen((data) {
      if (mounted) {
        setState(() {
          _jobs = (jsonDecode(data) as List).map((j) => RemoteJob.fromJson(j)).toList();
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

  Future<void> _safeCall(Future<void> Function() apiCall) async {
    if (_dataSource == null) return;
    try {
      await apiCall();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
    }
  }

  Future<void> _pickFileAndSavePlan() async {
    if (_dataSource == null) return;
    String? targetPath;
    try {
      final nodes = await _dataSource!.getFsList();
      if (nodes.isNotEmpty) {
        targetPath = nodes.firstWhere((n) => !n.isDirectory).path;
      }
    } catch (_) {}

    if (targetPath != null) {
      await _safeCall(() => _dataSource!.savePlan(targetPath: targetPath!, prompt: 'Plan from remote'));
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
                            const InputDecoration(labelText: 'IP Address (e.g. 192.168.1.100:8090)'))),
                const SizedBox(width: 8),
                ElevatedButton(onPressed: _connect, child: Text(_connected ? 'Reconnect' : 'Connect')),
              ],
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              children: [
                ElevatedButton(
                    onPressed: () =>
                        _safeCall(() => _dataSource!.askGenericAssistant(prompt: 'Hello from remote')),
                    child: const Text('Generic')),
                ElevatedButton(
                    onPressed: () =>
                        _safeCall(() => _dataSource!.projectDiscussion(prompt: 'Explain my architecture')),
                    child: const Text('Project Discussion')),
                ElevatedButton(
                    onPressed: () =>
                        _safeCall(() => _dataSource!.startPlanWorkflow(prompt: 'Build a feature')),
                    child: const Text('Plan')),
                ElevatedButton(
                    onPressed: () => _safeCall(() => _dataSource!.runArtworkPipeline(prompt: 'Draw a cat')),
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
                  final isWaiting = job.status == 'waiting';
                  return ListTile(
                    title: Text('${job.type} - ${job.status}'),
                    subtitle: Text(job.prompt, maxLines: 2),
                    trailing: isWaiting
                        ? ElevatedButton(
                            onPressed: () => _safeCall(() => _dataSource!.resolveHumanReview(job.id, [])),
                            child: const Text('Resolve'))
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
