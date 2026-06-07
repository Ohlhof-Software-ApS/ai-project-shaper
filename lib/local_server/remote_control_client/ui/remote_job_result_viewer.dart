import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/widgets/markdown_util.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/widgets/code_text_view.dart';

class RemoteJobResultViewer extends StatefulWidget {
  final Map<String, dynamic> result;

  const RemoteJobResultViewer({super.key, required this.result});

  static Future<void> show(BuildContext context, Map<String, dynamic> result) {
    return showDialog(
      context: context,
      builder: (_) => Dialog.fullscreen(
        child: RemoteJobResultViewer(result: result),
      ),
    );
  }

  @override
  State<RemoteJobResultViewer> createState() => _RemoteJobResultViewerState();
}

class _RemoteJobResultViewerState extends State<RemoteJobResultViewer> {
  String? _selectedFile;
  
  @override
  Widget build(BuildContext context) {
    final type = widget.result['type']?.toString() ?? '';
    
    Widget content;
    if (type.contains('SimpleTextResult') || type.contains('CodePlanResult')) {
      String mdContent = '';
      if (type.contains('SimpleTextResult')) {
        mdContent = widget.result['content'] ?? '';
      } else {
        mdContent = widget.result['result'] ?? '';
        if (widget.result['tasks'] != null) {
          mdContent += '\n\n## Tasks\n' + (widget.result['tasks'] as List).join('\n');
        }
      }
      content = SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: MarkdownRender(markdown: mdContent),
      );
    } else if (type.contains('CodeUpdateResult')) {
      final files = widget.result['files'] as List? ?? [];
      if (files.isEmpty) {
        content = const Center(child: Text('No files'));
      } else {
        _selectedFile ??= files.first['fileName'];
        final selectedCode = files.firstWhere((f) => f['fileName'] == _selectedFile, orElse: () => {'code': ''})['code'];
        
        content = Row(
          children: [
            SizedBox(
              width: 120, // Small width for mobile
              child: ListView.builder(
                itemCount: files.length,
                itemBuilder: (ctx, i) {
                  final f = files[i]['fileName'];
                  return ListTile(
                    title: Text(f, style: const TextStyle(fontSize: 12)),
                    selected: f == _selectedFile,
                    onTap: () => setState(() => _selectedFile = f),
                  );
                },
              ),
            ),
            const VerticalDivider(width: 1),
            Expanded(
              child: CodeTextView(text: selectedCode, showScrollbar: true),
            ),
          ],
        );
      }
    } else if (type.contains('ImageResult')) {
      final b64List = widget.result['imagesBase64'] as List? ?? [];
      content = GridView.builder(
        padding: const EdgeInsets.all(8),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          crossAxisSpacing: 8,
          mainAxisSpacing: 8,
        ),
        itemCount: b64List.length,
        itemBuilder: (ctx, i) {
          return Image.memory(base64Decode(b64List[i]), fit: BoxFit.cover);
        },
      );
    } else {
      content = SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: SelectableText(const JsonEncoder.withIndent('  ').convert(widget.result)),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Result Viewer'),
        leading: IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(context)),
      ),
      body: content,
    );
  }
}
