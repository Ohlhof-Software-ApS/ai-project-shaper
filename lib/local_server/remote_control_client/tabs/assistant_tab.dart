import 'dart:convert';
import 'package:ai_project_shaper/local_server/remote_control_client/client_models/local_api_payload.dart';
import 'package:ai_project_shaper/local_server/remote_control_client/data/local_server_data_source.dart';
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

  Future<void> _pickMobileImage() async {
    final XFile? image = await _picker.pickImage(source: ImageSource.gallery);
    if (image != null) {
      final bytes = await image.readAsBytes();
      final base64Str = base64Encode(bytes);
      setState(() {
        _attachedImages.add(RemoteContextImage(
            base64: base64Str,
            mimeType: 'image/jpeg', // Pragmatic default for iOS camera
            description: 'Mobile upload'));
      });
    }
  }

  void _triggerWorkflow(Future<void> Function() apiCall) async {
    if (widget.dataSource == null || !widget.isConnected) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Not connected!')));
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
    return Padding(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Image Attachments
          if (_attachedImages.isNotEmpty)
            SizedBox(
              height: 80,
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                itemCount: _attachedImages.length,
                itemBuilder: (context, i) {
                  final img = _attachedImages[i];
                  return Stack(
                    children: [
                      Container(
                        margin: const EdgeInsets.only(right: 8),
                        width: 80,
                        decoration: BoxDecoration(
                          image: DecorationImage(
                            image: MemoryImage(base64Decode(img.base64!)),
                            fit: BoxFit.cover,
                          ),
                          borderRadius: BorderRadius.circular(8),
                        ),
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
                  );
                },
              ),
            ),

          const SizedBox(height: 8),

          // Prompt Input
          Expanded(
            child: TextField(
              controller: _promptController,
              maxLines: null,
              expands: true,
              textAlignVertical: TextAlignVertical.top,
              decoration: InputDecoration(
                hintText: 'Enter your prompt...',
                border: const OutlineInputBorder(),
                suffixIcon: IconButton(
                  icon: const Icon(Icons.add_photo_alternate),
                  onPressed: _pickMobileImage,
                  tooltip: 'Attach photo from phone',
                ),
              ),
            ),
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
                    )),
              ),
              ElevatedButton.icon(
                icon: const Icon(Icons.code),
                label: const Text('Project Discussion'),
                onPressed: () => _triggerWorkflow(() => widget.dataSource!.projectDiscussion(
                      prompt: _promptController.text,
                      contextImages: _attachedImages,
                    )),
              ),
              ElevatedButton.icon(
                icon: const Icon(Icons.architecture),
                label: const Text('Plan Implementation'),
                onPressed: () => _triggerWorkflow(() => widget.dataSource!.startPlanWorkflow(
                      prompt: _promptController.text,
                      contextImages: _attachedImages,
                    )),
              ),
              ElevatedButton.icon(
                icon: const Icon(Icons.brush),
                label: const Text('Artwork Pipeline'),
                onPressed: () => _triggerWorkflow(() => widget.dataSource!.runArtworkPipeline(
                      prompt: _promptController.text,
                      contextImages: _attachedImages,
                    )),
              ),
            ],
          )
        ],
      ),
    );
  }
}
//TODO Refactor `AssistantTab` layout to be scrollable or use `Expanded` efficiently. Add a guard in `_triggerWorkflow` to show an error snackbar and abort if `_promptController.text.trim().isEmpty`. Add a 'Mac Image' pick button calling `RemoteFilePicker` to attach images via `macFilePath`. Under each attached image, add a `TextField` bound to its `description` property. Add an `ExpansionTile` for 'Settings & Configuration' containing: a button to pick `scopeFolderPath` using `RemoteFilePicker` (directories only), checkboxes for `_useGoogleSearch`, `_alwaysAutoRun`, and `_visualReviewEnabled`, and dropdowns to configure artwork settings (`_imageAspectRatio`, `_imageResolution`, `_imagesPerScene`, `_numberOfScenes`).
