import 'package:flutter/material.dart';

class MissingImportsDialog extends StatefulWidget {
  const MissingImportsDialog({super.key, required this.foundFiles});

  final List<String> foundFiles;

  static Future<List<String>?> askUserToConfirm({
    required BuildContext context,
    required List<String> foundFiles,
  }) async {
    if (foundFiles.isEmpty) return <String>[];
    return showDialog<List<String>>(
      context: context,
      builder: (ctx) => MissingImportsDialog(foundFiles: foundFiles),
    );
  }

  @override
  State<MissingImportsDialog> createState() => _MissingImportsDialogState();
}

class _MissingImportsDialogState extends State<MissingImportsDialog> {
  late List<bool> _checked;

  @override
  void initState() {
    super.initState();
    _checked = List<bool>.filled(widget.foundFiles.length, true);
  }

  void _setAll(bool v) {
    setState(() {
      for (var i = 0; i < _checked.length; i++) {
        _checked[i] = v;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Missing internal imports found'),
      content: SizedBox(
        width: 560,
        height: 420,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Hey, the following imports were discovered from your selection and were not yet included.\n'
              'Do you want to add them?',
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                TextButton(
                  onPressed: () => _setAll(true),
                  child: const Text('Select all'),
                ),
                const SizedBox(width: 8),
                TextButton(
                  onPressed: () => _setAll(false),
                  child: const Text('Deselect all'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Expanded(
              child: ListView.builder(
                itemCount: widget.foundFiles.length,
                itemBuilder: (context, index) {
                  final path = widget.foundFiles[index];
                  return CheckboxListTile(
                    value: _checked[index],
                    onChanged: (v) => setState(() => _checked[index] = v ?? false),
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: Text(
                      path,
                      style: const TextStyle(fontSize: 13),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
      actions: [
        ElevatedButton(
          onPressed: () {
            final selected = <String>[];
            for (var i = 0; i < widget.foundFiles.length; i++) {
              if (_checked[i]) selected.add(widget.foundFiles[i]);
            }
            Navigator.of(context).pop(selected);
          },
          child: const Text('Add selected'),
        )
      ],
    );
  }
}
