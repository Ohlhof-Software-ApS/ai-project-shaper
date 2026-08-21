import 'package:ai_project_shaper/modules/code_assistant_page/utils/project_config.dart';
import 'package:ai_project_shaper/modules/editor_browser/data/utils/plan_host_scope_guard.dart';
import 'package:flutter_test/flutter_test.dart';

ProjectConfigSnapshot _snapshot() {
  ProjectConfigFolderPolicy p(String rel, {bool ro = false, Set<String>? exts}) {
    return ProjectConfigFolderPolicy(
      configName: 'fullstack',
      configFilePath: '/ws/project_d/.ai_shaper_fullstack.json',
      projectRootPath: '/ws/project_d',
      ownerProjectRootPath: '/ws/${rel.split('/').first}',
      folderRelPath: rel,
      folderAbsPath: '/ws/$rel',
      isReadOnly: ro,
      effectiveAllowedFileExtensions: exts ?? {'.dart'},
      effectiveAdditionalAiInstructions: '',
      additionalAiInstructionsSourcePath: '',
      allowedFileExtensionsSourcePath: '',
    );
  }

  return ProjectConfigSnapshot(
    configName: 'fullstack',
    configFilePath: '/ws/project_d/.ai_shaper_fullstack.json',
    projectRootPath: '/ws/project_d',
    effectiveRootPath: '/ws',
    folderPolicies: [
      p('project_d/lib'),
      p('project_c', ro: true),
    ],
  );
}

void main() {
  final snap = _snapshot();

  group('inspectTargetPath (write scopes default from snapshot)', () {
    test('allows target inside writable scope with allowed extension', () async {
      final d = await PlanHostScopeGuard.inspectTargetPath(
        'project_d/lib/main.dart',
        projectRoot: '/ws',
        configSnapshot: snap,
      );
      expect(d.isBlocked, isFalse);
      expect(d.normalizedRelativePath, 'project_d/lib/main.dart');
    });

    test('blocks read-only scope target with explicit READ-ONLY hint', () async {
      final d = await PlanHostScopeGuard.inspectTargetPath(
        'project_c/api.dart',
        projectRoot: '/ws',
        configSnapshot: snap,
      );
      expect(d.isBlocked, isTrue);
      expect(d.reason, contains('READ-ONLY'));
    });

    test('blocks disallowed extension in writable scope', () async {
      final d = await PlanHostScopeGuard.inspectTargetPath(
        'project_d/lib/readme.txt',
        projectRoot: '/ws',
        configSnapshot: snap,
      );
      expect(d.isBlocked, isTrue);
      expect(d.reason.toLowerCase(), contains('not allowed'));
    });

    test('blocks extensionless target', () async {
      final d = await PlanHostScopeGuard.inspectTargetPath(
        'project_d/lib/Dockerfile',
        projectRoot: '/ws',
        configSnapshot: snap,
      );
      expect(d.isBlocked, isTrue);
    });

    test('blocks empty target', () async {
      final d = await PlanHostScopeGuard.inspectTargetPath(
        '',
        projectRoot: '/ws',
        configSnapshot: snap,
      );
      expect(d.isBlocked, isTrue);
    });
  });

  group('filterPlanTasks', () {
    test('splits allowed vs blocked and keeps index alignment', () async {
      final result = await PlanHostScopeGuard.filterPlanTasks(
        tasks: ['task ok', 'task ro', 'task ext'],
        fileNames: ['project_d/lib/x.dart', 'project_c/y.dart', 'project_d/lib/z.txt'],
        projectRoot: '/ws',
        configSnapshot: snap,
      );

      expect(result.allowedTasks, ['task ok']);
      expect(result.allowedFileNames, ['project_d/lib/x.dart']);
      expect(result.blocked.length, 2);
      expect(result.blocked.first.task, 'task ro');
      expect(result.blockedAsMarkdown(), contains('Scoped write policy'));
    });
  });
}
