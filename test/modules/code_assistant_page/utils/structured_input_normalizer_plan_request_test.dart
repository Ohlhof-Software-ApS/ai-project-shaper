import 'package:ai_project_shaper/modules/code_assistant_page/models/project_snapshot_context.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/structured_input_normalizer.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('PLAN REQUEST keeps multiline plain-text body including internal headings', () {
    const input = '''
## PLAN REQUEST
Implement the feature in multiple steps.
## Architecture Notes
- keep this heading as part of the user request
- preserve multiline content
### Deep section
Do not collapse this content.
''';

    final result = StructuredInputNormalizer.normalize(
      input: input,
      projectSnapshotContext: const ProjectSnapshotContext(
        coreFiles: [
          ProjectFile(filePath: 'lib/main.dart', content: 'void main() {}'),
        ],
      ),
    );

    expect(result.input, equals('Use attached project context and PLAN REQUEST section.'));

    final note = result.projectSnapshotContext?.note ?? '';
    expect(note.contains('## PLAN REQUEST'), isTrue);
    expect(note.contains('## Architecture Notes'), isTrue);
    expect(note.contains('### Deep section'), isTrue);

    // Ensure the heading-containing body was not split back into free input text.
    expect(result.input.contains('Architecture Notes'), isFalse);
  });
}
