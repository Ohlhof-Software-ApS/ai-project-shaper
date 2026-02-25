import 'package:ai_project_shaper/modules/code_assistant_page/models/project_snapshot_context.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/structured_payload_context_builder.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('coreSnapshot-only context is emitted as PROJECT SNAPSHOT fallback section', () {
    final built = StructuredPayloadContextBuilder.build(
      projectSnapshotContext: const ProjectSnapshotContext(
        coreSnapshot: '//beginning of new file. file name: lib/main.dart\n\nvoid main() {}',
      ),
      allowConversationHistory: false,
    );

    expect(built.projectFiles, isNull);
    expect(built.contextSections, isNotNull);
    expect(built.contextSections!.single.contains('## PROJECT SNAPSHOT'), isTrue);
  });
}
