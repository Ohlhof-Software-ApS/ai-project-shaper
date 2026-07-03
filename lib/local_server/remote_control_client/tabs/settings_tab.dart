import 'package:ai_project_shaper/local_server/remote_control_client/client_models/local_api_responses.dart';
import 'package:ai_project_shaper/local_server/remote_control_client/data/local_server_data_source.dart';
import 'package:flutter/material.dart';

class SettingsTab extends StatefulWidget {
  final LocalServerDataSource? dataSource;
  final bool isConnected;
  final Function(String ip) onConnect;

  const SettingsTab({
    super.key,
    required this.dataSource,
    required this.isConnected,
    required this.onConnect,
  });

  @override
  State<SettingsTab> createState() => _SettingsTabState();
}

class _SettingsTabState extends State<SettingsTab> {
  final TextEditingController _ipController =
      TextEditingController(text: '192.168.1.100:8090'); // Adjust default
  List<RemoteProject> _projects = [];
  bool _isLoadingProjects = false;
  String? _selectedProjectPath;
  String? _generalProvider;
  String? _imageProvider;

  @override
  void initState() {
    super.initState();
    if (widget.isConnected) {
      _loadProjects();
      _loadProviders();
    }
  }

  @override
  void didUpdateWidget(SettingsTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isConnected && !oldWidget.isConnected) {
      _loadProjects();
      _loadProviders();
    }
  }

  Future<void> _loadProjects() async {
    if (!mounted) return;
    setState(() => _isLoadingProjects = true);
    try {
      final projs = await widget.dataSource!.getProjects();
      if (mounted) setState(() => _projects = projs);
    } catch (_) {
    } finally {
      if (mounted) setState(() => _isLoadingProjects = false);
    }
  }
  
  Future<void> _loadProviders() async {
    try {
      final providers = await widget.dataSource!.getProviders();
      if (mounted) {
        setState(() {
          _generalProvider = providers['general'];
          _imageProvider = providers['image'];
        });
      }
    } catch (_) {}
  }

  void _selectProject(String path) async {
    try {
      await widget.dataSource!.selectProject(path);
      setState(() => _selectedProjectPath = path);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Project updated on Mac')));
      }
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed: $e')));
    }
  }
  
  void _setGeneralProvider(String? val) async {
    if (val == null) return;
    try {
      await widget.dataSource!.setProviders(general: val);
      setState(() => _generalProvider = val);
    } catch (_) {}
  }

  void _setImageProvider(String? val) async {
    if (val == null) return;
    try {
      await widget.dataSource!.setProviders(image: val);
      setState(() => _imageProvider = val);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Server Connection', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _ipController,
                          decoration: const InputDecoration(
                            labelText: 'Mac IP Address',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton(
                        onPressed: () => widget.onConnect(_ipController.text),
                        child: Text(widget.isConnected ? 'Reconnect' : 'Connect'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Active Workspace', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 16),
                  if (!widget.isConnected)
                    const Text('Connect to server to load projects.')
                  else if (_isLoadingProjects)
                    const Center(child: CircularProgressIndicator())
                  else if (_projects.isEmpty)
                    const Text('No projects found.')
                  else
                    DropdownButtonFormField<String>(
                      value: _selectedProjectPath,
                      hint: const Text('Select Project'),
                      decoration: const InputDecoration(border: OutlineInputBorder(), isDense: true),
                      items: _projects
                          .map((p) => DropdownMenuItem(
                                value: p.path,
                                child: Text(p.name),
                              ))
                          .toList(),
                      onChanged: (val) {
                        if (val != null) _selectProject(val);
                      },
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('AI Providers', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 16),
                  if (!widget.isConnected)
                    const Text('Connect to server to configure providers.')
                  else
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            value: _generalProvider,
                            hint: const Text('General AI'),
                            decoration: const InputDecoration(labelText: 'General AI', border: OutlineInputBorder(), isDense: true),
                            items: ['gemini', 'openai']
                                .map((p) => DropdownMenuItem(value: p, child: Text(p.toUpperCase())))
                                .toList(),
                            onChanged: _setGeneralProvider,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            value: _imageProvider,
                            hint: const Text('Image AI'),
                            decoration: const InputDecoration(labelText: 'Image AI', border: OutlineInputBorder(), isDense: true),
                            items: ['gemini', 'openai']
                                .map((p) => DropdownMenuItem(value: p, child: Text(p.toUpperCase())))
                                .toList(),
                            onChanged: _setImageProvider,
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
//TODO If remote config endpoints are implemented, add config selection to the mobile Settings/Workspace tab: after project selection, load available configs, show active config in a dropdown, allow selecting another config, and optionally create a new config by name. This replaces old scope picking for remote-triggered workflows. Ensure project switching reloads config choices and defaults cleanly.
