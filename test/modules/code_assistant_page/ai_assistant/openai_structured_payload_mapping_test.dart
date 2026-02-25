import 'package:ai_project_shaper/modules/code_assistant_page/models/project_snapshot_context.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/structured_payload_context_builder.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Structured context helper provides OpenAI-ready project files/sections for mapping', () {
    final built = StructuredPayloadContextBuilder.build(
      projectSnapshotContext: const ProjectSnapshotContext(
        coreFiles: [ProjectFile(filePath: 'lib/a.dart', content: 'class A {}')],
        testsSnapshot: 'tests',
        assetsSnapshot: 'assets',
        note: 'note',
      ),
      allowConversationHistory: false,
    );

    expect(built.projectFiles, isNotNull);
    expect(built.projectFiles!.length, equals(1));
    expect(built.contextSections, isNotNull);
    expect(built.contextSections!.length, equals(3));
  });
}
