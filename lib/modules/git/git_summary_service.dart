import 'package:ai_project_shaper/modules/git/git_client.dart';
import 'package:ai_project_shaper/modules/git/git_summary_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistant_file_helper.dart';

class GitSummaryService {
  GitSummaryService._();

  static Future<GitSummaryResult> build({
    required String projectRoot,
    required GitClient git,
    required String? baseBranch,
    required String? baseCommit,
    int? iteration,
  }) async {
    try {
      // Check repo
      final inside = await git.run(['rev-parse', '--is-inside-work-tree'], workingDirectory: projectRoot);
      if (!inside.isSuccess) {
        return GitSummaryResult(
          markdown: _mdHeader('Not a git repository at $projectRoot'),
          fileName: _fileName(iteration),
        );
      }

      final currentBranchRes = await git.run(['rev-parse', '--abbrev-ref', 'HEAD'], workingDirectory: projectRoot);
      final currentBranch = currentBranchRes.isSuccess ? currentBranchRes.stdout.trim() : '(unknown)';

      if ((baseCommit ?? '').trim().isEmpty) {
        return GitSummaryResult(
          markdown: _mdHeader('Missing base commit information') +
              '\n\nCould not compute summary because no base commit was recorded.\n\n' +
              _mdContext(baseBranch, baseCommit, currentBranch),
          fileName: _fileName(iteration),
        );
      }

      final base = baseCommit!.trim();
      // commit count
      final cntRes = await git.run(['rev-list', '--count', '$base..HEAD'], workingDirectory: projectRoot);
      final commitCount = cntRes.isSuccess ? cntRes.stdout.trim() : '0';

      // oneline log
      final logRes = await git.run(['log', '--oneline', '$base..HEAD'], workingDirectory: projectRoot);
      final oneline = logRes.isSuccess ? logRes.stdout.trim() : '';

      // name-status
      final nsRes = await git.run(['diff', '--name-status', '$base..HEAD'], workingDirectory: projectRoot);
      final nameStatus = nsRes.isSuccess ? nsRes.stdout.trim() : '';

      // per-file diffs
      final files = <String>[];
      if (nameStatus.isNotEmpty) {
        for (final line in nameStatus.split('\n')) {
          if (line.trim().isEmpty) continue;
          // format: "A\tpath" or "M\tpath"
          final parts = line.split(RegExp(r'\s+'));
          if (parts.length >= 2) {
            files.add(parts[1]);
          }
        }
      }

      final diffs = <String>[];
      for (final f in files) {
        final dRes = await git.run(['diff', '$base..HEAD', '--', f], workingDirectory: projectRoot);
        final d = dRes.isSuccess ? dRes.stdout : '';
        diffs.add('### $f\n```diff\n${d.trim()}\n```');
      }

      final md = StringBuffer()
        ..writeln('# Git Summary')
        ..writeln()
        ..writeln(_mdContext(baseBranch, baseCommit, currentBranch))
        ..writeln()
        ..writeln('## Commits since base')
        ..writeln(commitCount)
        ..writeln()
        ..writeln('## Commit log (oneline)')
        ..writeln(oneline.isEmpty ? '(no commits)' : oneline)
        ..writeln()
        ..writeln('## Changed files (name-status)')
        ..writeln(nameStatus.isEmpty ? '(no changes)' : nameStatus)
        ..writeln()
        ..writeln('## Diffs per file')
        ..writeln(diffs.isEmpty ? '(no changes to diff)' : diffs.join('\n\n'));

      return GitSummaryResult(markdown: md.toString(), fileName: _fileName(iteration));
    } catch (e) {
      return GitSummaryResult(
        markdown: _mdHeader('Git summary failed') + '\n\n$e',
        fileName: _fileName(iteration),
      );
    }
  }

  static String _mdHeader(String title) => '# Git Summary\n\n$title';

  static String _mdContext(String? baseBranch, String? baseCommit, String currentBranch) {
    final b = (baseBranch ?? '(unknown)');
    final c = (baseCommit ?? '(unknown)');
    return '- Base branch: $b\n- Base commit: $c\n- Current branch: $currentBranch';
  }

  static String _fileName(int? iteration) {
    final ts = PersistantFileHelper.timestampYYYYMMddHHmmsss(DateTime.now());
    final iter = (iteration == null || iteration <= 0) ? 'final' : 'iter_$iteration';
    return 'ai_git_summary_${iter}_$ts.md';
  }
}
//TODO Tighten GitSummaryService text to match acceptance phrasing for edge cases: - If repo is missing: return markdown that includes advice, e.g., "This folder is not a git repository. Initialize git (git init) and create a branch first, then run the plan summary again.". - If base commit is missing: state that base commit wasn’t recorded and advise to create an ai/ branch first from the Plan flow, then re-run, e.g., "No recorded base commit. Create an ai/ branch from the Plan button to record base and run changes; then re-run summary.". - When commitCount == 0: under the 'Commits since base' section, print `0` (current behavior) and additionally add a line like "No commits since base" so it’s explicit. - Keep existing sections for oneline log, name-status, and per-file diffs; they already show '(no commits)' / '(no changes)' / '(no changes to diff)' when empty. - Keep file naming with iteration/final suffix via _fileName().
