import 'package:ai_project_shaper/constants.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/meta_store.dart';
import 'package:ai_project_shaper/modules/git/git_repo_resolver.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('MetaStore path math (pure, no FS writes)', () {
    test('projectKeyFor uses root folder name and tolerates trailing slash', () {
      expect(MetaStore.projectKeyFor('/x/y/project_a'), 'project_a');
      expect(MetaStore.projectKeyFor('/x/y/project_a/'), 'project_a');
    });

    test('metaRootFor is anchored inside the workspace meta folder', () {
      final root = MetaStore.metaRootFor('/x/y/project_a');
      expect(root, endsWith('/$kPlanningMetaDir/project_a'));
      expect(root, startsWith(kAiProjectsFolderPath));
    });

    test('stripPlanningMetaPrefix removes only the meta prefix', () {
      expect(MetaStore.stripPlanningMetaPrefix('$kPlanningMetaDir/conv/a.md'), 'conv/a.md');
      expect(MetaStore.stripPlanningMetaPrefix(kPlanningMetaDir), '');
      expect(MetaStore.stripPlanningMetaPrefix('foo/bar.md'), 'foo/bar.md');
    });

    test('sanitizeMetaRelativePath rejects traversal and cleans segments', () {
      expect(() => MetaStore.sanitizeMetaRelativePath('a/../b'), throwsA(isA<StateError>()));
      expect(MetaStore.sanitizeMetaRelativePath('./a//b'), 'a/b');
      expect(MetaStore.sanitizeMetaRelativePath('a:b/c'), 'a_b/c');
    });
  });

  group('GitRepoResolver.repoRootContaining', () {
    test('returns longest matching repo root', () {
      expect(
        GitRepoResolver.repoRootContaining('/ws/a/lib/x.dart', ['/ws', '/ws/a']),
        '/ws/a',
      );
    });

    test('returns null when path is outside all repos', () {
      expect(GitRepoResolver.repoRootContaining('/other/x', ['/ws/a', '/ws/b']), isNull);
    });

    test('exact repo root matches itself', () {
      expect(GitRepoResolver.repoRootContaining('/ws/a', ['/ws/a']), '/ws/a');
    });
  });
}
