import 'package:ai_project_shaper/modules/code_assistant_page/models/project_snapshot_context.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/structured_payload_context_builder.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('builder keeps PLAN REQUEST section intact even when body contains markdown headings', () {
    const note = '''
Operator note before plan section.

## PLAN REQUEST
Top-level request
## Internal Heading
- this heading belongs to the request body

## PLAN REQUEST
Second independent request
''';

    final built = StructuredPayloadContextBuilder.build(
      projectSnapshotContext: const ProjectSnapshotContext(note: note),
      allowConversationHistory: false,
    );

    final sections = built.contextSections ?? const <String>[];

    // 1 note section + 2 plan sections
    expect(sections.length, equals(3));

    final planSections = sections.where((s) => s.startsWith('## PLAN REQUEST')).toList(growable: false);
    expect(planSections.length, equals(2));
    expect(planSections.first.contains('## Internal Heading'), isTrue);
  });
}
