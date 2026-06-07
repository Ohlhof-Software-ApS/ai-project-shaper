import 'dart:convert';
import 'package:ai_project_shaper/local_server/remote_control_client/client_models/local_api_payload.dart';
import 'package:ai_project_shaper/local_server/remote_control_client/data/local_server_data_source.dart';
import 'package:ai_project_shaper/local_server/remote_control_client/ui/remote_file_picker.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

class AssistantTab extends StatefulWidget {
  final LocalServerDataSource? dataSource;
  final bool isConnected;

  const AssistantTab({super.key, required this.dataSource, required this.isConnected});

  @override
  State<AssistantTab> createState() => _AssistantTabState();
}

class _AssistantTabState extends State<AssistantTab> {
  final TextEditingController _promptController = TextEditingController();
  final List<RemoteContextImage> _attachedImages = [];
  final ImagePicker _picker = ImagePicker();

  String? _scopeFolderPath;
  bool _useGoogleSearch = false;
  bool _alwaysAutoRun = true;
  bool _visualReviewEnabled = false;

  String _imageAspectRatio = '1:1';
  String _imageResolution = '1K';
  int _imagesPerScene = 1;
  int _numberOfScenes = 1;

  Future<void> _pickMobileImage() async {
    final XFile? image = await _picker.pickImage(source: ImageSource.gallery);
    if (image != null) {
      final bytes = await image.readAsBytes();
      final base64Str = base64Encode(bytes);
      setState(() {
        _attachedImages.add(RemoteContextImage(
            base64: base64Str,
            mimeType: 'image/jpeg',
            description: 'Mobile upload'));
      });
    }
  }

  Future<void> _pickMacImage() async {
    if (widget.dataSource == null) return;
    final path = await RemoteFilePicker.show(
      context,
      dataSource: widget.dataSource!,
      imagesOnly: true,
    );
    if (path != null) {
      setState(() {
        _attachedImages.add(RemoteContextImage(
            macFilePath: path,
            mimeType: 'image/png',
            description: 'Mac Image'));
      });
    }
  }

  Future<void> _pickScopeFolder() async {
    if (widget.dataSource == null) return;
    final path = await RemoteFilePicker.show(
      context,
      dataSource: widget.dataSource!,
      pickDirectory: true,
    );
    if (path != null) {
      setState(() {
        _scopeFolderPath = path;
      });
    }
  }

  void _triggerWorkflow(Future<void> Function() apiCall) async {
    if (widget.dataSource == null || !widget.isConnected) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Not connected!')));
      return;
    }
    if (_promptController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Prompt cannot be empty')));
      return;
    }
    try {
      await apiCall();
      _promptController.clear();
      setState(() => _attachedImages.clear());
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Job Dispatched!')));
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Prompt Input
          TextField(
            controller: _promptController,
            maxLines: 6,
            minLines: 3,
            decoration: InputDecoration(
              hintText: 'Enter your prompt...',
              border: const OutlineInputBorder(),
              suffixIcon: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    icon: const Icon(Icons.add_photo_alternate),
                    onPressed: _pickMobileImage,
                    tooltip: 'Attach photo from phone',
                  ),
                  IconButton(
                    icon: const Icon(Icons.desktop_mac),
                    onPressed: _pickMacImage,
                    tooltip: 'Attach photo from Mac',
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Image Attachments
          if (_attachedImages.isNotEmpty)
            SizedBox(
              height: 140,
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                itemCount: _attachedImages.length,
                itemBuilder: (context, i) {
                  final img = _attachedImages[i];
                  return Container(
                    margin: const EdgeInsets.only(right: 8),
                    width: 100,
                    child: Column(
                      children: [
                        Stack(
                          children: [
                            Container(
                              height: 80,
                              decoration: BoxDecoration(
                                image: img.base64 != null
                                    ? DecorationImage(
                                        image: MemoryImage(base64Decode(img.base64!)),
                                        fit: BoxFit.cover,
                                      )
                                    : null,
                                color: img.base64 == null ? Colors.grey : null,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: img.base64 == null
                                  ? const Center(child: Icon(Icons.image))
                                  : null,
                            ),
                            Positioned(
                              right: 0,
                              top: 0,
                              child: IconButton(
                                icon: const Icon(Icons.cancel, color: Colors.red),
                                onPressed: () => setState(() => _attachedImages.removeAt(i)),
                              ),
                            )
                          ],
                        ),
                        const SizedBox(height: 4),
                        TextField(
                          controller: TextEditingController(text: img.description),
                          onChanged: (v) => img.description = v,
                          style: const TextStyle(fontSize: 10),
                          decoration: const InputDecoration(
                            isDense: true,
                            contentPadding: EdgeInsets.all(4),
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),

          if (_attachedImages.isNotEmpty) const SizedBox(height: 16),

          ExpansionTile(
            title: const Text('Settings & Configuration'),
            children: [
              ListTile(
                title: const Text('Scope Folder'),
                subtitle: Text(_scopeFolderPath ?? 'Not selected'),
                trailing: IconButton(
                  icon: const Icon(Icons.folder),
                  onPressed: _pickScopeFolder,
                ),
              ),
              if (_scopeFolderPath != null)
                TextButton(
                  onPressed: () => setState(() => _scopeFolderPath = null),
                  child: const Text('Clear Scope'),
                ),
              CheckboxListTile(
                title: const Text('Use Google Search'),
                value: _useGoogleSearch,
                onChanged: (v) => setState(() => _useGoogleSearch = v ?? false),
              ),
              CheckboxListTile(
                title: const Text('Always Auto Run'),
                value: _alwaysAutoRun,
                onChanged: (v) => setState(() => _alwaysAutoRun = v ?? false),
              ),
              CheckboxListTile(
                title: const Text('Visual Review Enabled'),
                value: _visualReviewEnabled,
                onChanged: (v) => setState(() => _visualReviewEnabled = v ?? false),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16.0),
                child: Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        decoration: const InputDecoration(labelText: 'Aspect Ratio', isDense: true),
                        value: _imageAspectRatio,
                        items: ['1:1', '16:9', '9:16', '4:3', '3:4']
                            .map((e) => DropdownMenuItem(value: e, child: Text(e)))
                            .toList(),
                        onChanged: (v) => setState(() => _imageAspectRatio = v!),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        decoration: const InputDecoration(labelText: 'Resolution', isDense: true),
                        value: _imageResolution,
                        items: ['1K', '2K', '4K']
                            .map((e) => DropdownMenuItem(value: e, child: Text(e)))
                            .toList(),
                        onChanged: (v) => setState(() => _imageResolution = v!),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16.0),
                child: Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<int>(
                        decoration: const InputDecoration(labelText: 'Images / Scene', isDense: true),
                        value: _imagesPerScene,
                        items: [1, 2, 3, 4]
                            .map((e) => DropdownMenuItem(value: e, child: Text(e.toString())))
                            .toList(),
                        onChanged: (v) => setState(() => _imagesPerScene = v!),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: DropdownButtonFormField<int>(
                        decoration: const InputDecoration(labelText: 'Scenes', isDense: true),
                        value: _numberOfScenes,
                        items: [1, 2, 3, 4, 5, 10]
                            .map((e) => DropdownMenuItem(value: e, child: Text(e.toString())))
                            .toList(),
                        onChanged: (v) => setState(() => _numberOfScenes = v!),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
            ],
          ),

          const SizedBox(height: 16),

          // Action Buttons
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: [
              ElevatedButton.icon(
                icon: const Icon(Icons.chat_bubble_outline),
                label: const Text('Generic'),
                onPressed: () => _triggerWorkflow(() => widget.dataSource!.askGenericAssistant(
                      prompt: _promptController.text,
                      contextImages: _attachedImages,
                      scopeFolderPath: _scopeFolderPath,
                      useGoogleSearch: _useGoogleSearch,
                    )),
              ),
              ElevatedButton.icon(
                icon: const Icon(Icons.code),
                label: const Text('Project Discussion'),
                onPressed: () => _triggerWorkflow(() => widget.dataSource!.projectDiscussion(
                      prompt: _promptController.text,
                      contextImages: _attachedImages,
                      scopeFolderPath: _scopeFolderPath,
                      useGoogleSearch: _useGoogleSearch,
                    )),
              ),
              ElevatedButton.icon(
                icon: const Icon(Icons.architecture),
                label: const Text('Plan Implementation'),
                onPressed: () => _triggerWorkflow(() => widget.dataSource!.startPlanWorkflow(
                      prompt: _promptController.text,
                      contextImages: _attachedImages,
                      scopeFolderPath: _scopeFolderPath,
                      alwaysAutoRun: _alwaysAutoRun,
                      visualReviewEnabled: _visualReviewEnabled,
                    )),
              ),
              ElevatedButton.icon(
                icon: const Icon(Icons.brush),
                label: const Text('Artwork Pipeline'),
                onPressed: () => _triggerWorkflow(() => widget.dataSource!.runArtworkPipeline(
                      prompt: _promptController.text,
                      contextImages: _attachedImages,
                      aspectRatio: _imageAspectRatio,
                      resolution: _imageResolution,
                      imagesPerScene: _imagesPerScene,
                      numberOfScenes: _numberOfScenes,
                    )),
              ),
            ],
          )
        ],
      ),
    );
  }
}
//TODO Refactor the image attachments list inside `AssistantTab` to use a separate `StatefulWidget` for each image item. This new widget must instantiate its own `TextEditingController` within `initState` and clean it up inside `dispose` rather than creating a new `TextEditingController` directly inline inside the `ListView.builder`'s `build` method. This will prevent memory leaks and cursor position loss when parent rebuilds occur.
