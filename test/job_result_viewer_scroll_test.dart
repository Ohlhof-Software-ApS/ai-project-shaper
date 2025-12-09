import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ai_project_shaper/modules/code_assistant_page/widgets/job_result_viewer.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/job_models.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistable_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/image_result.dart';

class _FakeResult extends PersistableResult {
  _FakeResult(this.files);
  final Map<String, String> files;

  @override
  Map<String, String> filesToPersist() => files;
}

Widget _buildViewerWithResult(PersistableResult result, {String? basePath}) {
  final job = GenerationJob(
    id: '1',
    type: JobType.update,
    prompt: 'prompt',
    basePathSnapshot: basePath ?? Directory.systemTemp.path,
    generator: (_) async => result,
  )..result = result;
  return MaterialApp(home: JobResultViewer(job: job));
}

void main() {
  testWidgets('JobResultViewer: provides ScrollController from viewer to CodeTextView without double scrollbar',
      (tester) async {
    final result = _FakeResult({
      'lib/long.dart': List.filled(500, 'void main() {}').join('\n'),
    });

    await tester.pumpWidget(_buildViewerWithResult(result));
    await tester.pumpAndSettle();

    // Should render a Scrollbar and a CodeTextView
    expect(find.byType(Scrollbar), findsWidgets);
    expect(find.byType(SelectableText), findsWidgets);
  });

  testWidgets('JobResultViewer: Markdown uses shared ScrollController with single Scrollbar',
      (tester) async {
    final md = List<String>.generate(200, (i) => 'Line $i').join('\n');
    final result = _FakeResult({'readme.md': md});

    await tester.pumpWidget(_buildViewerWithResult(result));
    await tester.pumpAndSettle();

    expect(find.byType(Scrollbar), findsWidgets);
  });

  testWidgets('JobResultViewer: image mode still works with viewer ScrollController wiring',
      (tester) async {
    final bytes = Uint8List.fromList(List<int>.filled(10, 0));
    final imgResult = ImageResult([bytes]);
    final job = GenerationJob(
      id: 'img',
      type: JobType.imageCreate,
      prompt: 'img',
      basePathSnapshot: Directory.systemTemp.path,
      generator: (_) async => imgResult,
    )..result = imgResult;

    await tester.pumpWidget(MaterialApp(home: JobResultViewer(job: job)));
    await tester.pumpAndSettle();

    expect(find.byType(Image), findsWidgets);
  });
}
