import 'package:ai_project_shaper/modules/code_assistant_page/utils/project_config.dart';
import 'package:flutter_test/flutter_test.dart';

ProjectConfigFolderPolicy _policy(
  String rel, {
  bool readOnly = false,
  Set<String>? exts,
  String owner = '/ws/project_d',
}) {
  return ProjectConfigFolderPolicy(
    configName: 'test',
    configFilePath: '/ws/project_d/.ai_shaper.json',
    projectRootPath: '/ws/project_d',
    ownerProjectRootPath: owner,
    folderRelPath: rel,
    folderAbsPath: '/ws/$rel',
    isReadOnly: readOnly,
    effectiveAllowedFileExtensions: exts ?? {'.dart'},
    effectiveAdditionalAiInstructions: '',
    additionalAiInstructionsSourcePath: '/ws/project_d/.ai_shaper.json',
    allowedFileExtensionsSourcePath: '/ws/project_d/.ai_shaper.json',
  );
}

ProjectConfigSnapshot _workspaceSnapshot() {
  return ProjectConfigSnapshot(
    configName: 'fullstack',
    configFilePath: '/ws/project_d/.ai_shaper_fullstack.json',
    projectRootPath: '/ws/project_d',
    effectiveRootPath: '/ws',
    folderPolicies: [
      _policy('project_d/lib'),
      _policy('project_c', readOnly: true, owner: '/ws/project_c', exts: {'.dart', '.yaml'}),
    ],
  );
}

void main() {
  group('workspace snapshot invariants', () {
    test('isWorkspaceMode is true when effective root differs from anchor', () {
      expect(_workspaceSnapshot().isWorkspaceMode, isTrue);
    });

    test('write/read-only policy splits', () {
      final s = _workspaceSnapshot();
      expect(s.writeFolderPolicies.map((p) => p.folderRelPath), ['project_d/lib']);
      expect(s.readOnlyFolderPolicies.map((p) => p.folderRelPath), ['project_c']);
      expect(s.activeWriteFolderAbsPaths, ['/ws/project_d/lib']);
      expect(s.activeFolderAbsPaths.length, 2);
    });

    test('union extensions aggregates all policies', () {
      expect(_workspaceSnapshot().unionAllowedExtensions, ['.dart', '.yaml']);
    });

    test('relative matching resolves to correct policy', () {
      final s = _workspaceSnapshot();
      expect(s.matchingFolderPolicyForRelativePath('project_d/lib/main.dart')?.isReadOnly, isFalse);
      expect(s.matchingFolderPolicyForRelativePath('project_c/lib/api.dart')?.isReadOnly, isTrue);
      expect(s.matchingFolderPolicyForRelativePath('project_b/lib/x.dart'), isNull);
    });

    test('absolute matching is anchored at effective root', () {
      final s = _workspaceSnapshot();
      expect(s.matchingFolderPolicyForAbsolutePath('/ws/project_c/lib/a.dart')?.isReadOnly, isTrue);
      expect(s.matchingFolderPolicyForAbsolutePath('/other/x.dart'), isNull);
    });
  });

  group('legacy snapshot equivalence', () {
    test('legacy config: effective root equals anchor and rel paths stay short', () {
      final s = ProjectConfigSnapshot(
        configName: 'default',
        configFilePath: '/p/.ai_shaper.json',
        projectRootPath: '/p',
        effectiveRootPath: '/p',
        folderPolicies: [
          ProjectConfigFolderPolicy(
            configName: 'default',
            configFilePath: '/p/.ai_shaper.json',
            projectRootPath: '/p',
            ownerProjectRootPath: '/p',
            folderRelPath: 'lib',
            folderAbsPath: '/p/lib',
            isReadOnly: false,
            effectiveAllowedFileExtensions: {'.dart'},
            effectiveAdditionalAiInstructions: '',
            additionalAiInstructionsSourcePath: '/p/.ai_shaper.json',
            allowedFileExtensionsSourcePath: '/p/.ai_shaper.json',
          ),
        ],
      );

      expect(s.isWorkspaceMode, isFalse);
      expect(s.matchingFolderPolicyForRelativePath('lib/main.dart'), isNotNull);
      expect(s.activeWriteFolderAbsPaths, ['/p/lib']);
    });

    test('longest-match wins for nested scopes', () {
      final s = ProjectConfigSnapshot(
        configName: 'default',
        configFilePath: '/p/.ai_shaper.json',
        projectRootPath: '/p',
        effectiveRootPath: '/p',
        folderPolicies: [
          _policy('lib', owner: '/p'),
          _policy('lib/module_1', owner: '/p', readOnly: true),
        ],
      );

      expect(s.matchingFolderPolicyForRelativePath('lib/module_1/a.dart')?.isReadOnly, isTrue);
      expect(s.matchingFolderPolicyForRelativePath('lib/other/a.dart')?.isReadOnly, isFalse);
    });
  });
}
