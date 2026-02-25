import 'package:ai_project_shaper/modules/code_assistant_page/models/project_snapshot_context.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/structured_payload_context_builder.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Gemini/OpenAI shared structured builder includes optional sections as independent entries', () {
    final built = StructuredPayloadContextBuilder.build(
      projectSnapshotContext: const ProjectSnapshotContext(
        testsSnapshot: 'tests',
        assetsSnapshot: 'assets',
        note: 'note',
      ),
      allowConversationHistory: false,
    );

    expect(built.projectFiles, isNull);
    expect(built.contextSections, isNotNull);
    expect(built.contextSections!.length, equals(3));
  });
}
