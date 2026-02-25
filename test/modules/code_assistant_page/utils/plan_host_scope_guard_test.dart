import 'package:ai_project_shaper/modules/code_assistant_page/utils/plan_host_scope_guard.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('PlanHostScopeGuard', () {
    test('blocks project-root test/ and integration_test/ targets while allowing implementation files', () {
      final result = PlanHostScopeGuard.filterPlanTasks(
        tasks: const [
          'Implement feature in lib',
          'Update widget test',
          'Adjust integration flow',
        ],
        fileNames: const [
          'lib/feature/feature_controller.dart',
          'test/feature/feature_test.dart',
          'integration_test/app_test.dart',
        ],
        projectRoot: '/tmp/project',
      );

      expect(result.allowedTasks.length, equals(1));
      expect(result.allowedFileNames.single, equals('lib/feature/feature_controller.dart'));
      expect(result.blocked.length, equals(2));

      expect(result.blocked[0].normalizedRelativePath.startsWith('test/'), isTrue);
      expect(result.blocked[1].normalizedRelativePath.startsWith('integration_test/'), isTrue);
    });

    test('inspectTargetPath blocks absolute paths resolved into root test folders', () {
      final blockedTest = PlanHostScopeGuard.inspectTargetPath(
        '/tmp/project/test/a_test.dart',
        projectRoot: '/tmp/project',
      );
      expect(blockedTest.isBlocked, isTrue);

      final blockedIntegration = PlanHostScopeGuard.inspectTargetPath(
        '/tmp/project/integration_test/a_test.dart',
        projectRoot: '/tmp/project',
      );
      expect(blockedIntegration.isBlocked, isTrue);

      final allowed = PlanHostScopeGuard.inspectTargetPath(
        '/tmp/project/lib/test_helpers/input_case.dart',
        projectRoot: '/tmp/project',
      );
      expect(allowed.isBlocked, isFalse);
    });
  });
}
