import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:ai_project_shaper/modules/code_assistant_page/utils/project_config.dart';
import 'package:ai_project_shaper/v2/models/micro_plan.dart';
import 'package:ai_project_shaper/v2/models/v2_json.dart';
import 'package:ai_project_shaper/v2/routing/v2_config.dart';

/// One gate to run: the owner project root and the command configured for it.
class GateTarget {
  final String projectRoot;
  final String command;

  const GateTarget({required this.projectRoot, required this.command});

  /// Basename of [projectRoot] (the key in `v2_config.json`).
  String get projectName {
    final idx = projectRoot.lastIndexOf('/');
    return idx == -1 ? projectRoot : projectRoot.substring(idx + 1);
  }

  @override
  String toString() => '$projectName: `$command`';
}

/// Micro Shaper v2: runs a project's `verifyCommand` (npm run build, flutter
/// analyze, dart analyze …) through `/bin/sh -c` in the project root and
/// returns a [GateResult] with the ANSI-stripped tail of the combined output.
/// Gate failures never throw — they are data for the fix loop.
class VerifyCommandRunner {
  VerifyCommandRunner._();

  static const int tailLines = 120;
  static const int tailChars = 12000;
  static const Duration defaultTimeout = Duration(minutes: 10);

  static final RegExp _ansi = RegExp(r'\x1B(?:\[[0-?]*[ -/]*[@-~]|\][^\x07\x1B]*(?:\x07|\x1B\\))');

  /// Runs [command] in [workingDirectory]; kills it after [timeout]
  /// (exit code -1, the tail notes the timeout). A command that cannot even
  /// start (missing directory, no shell) is exit code -1 with the error text.
  static Future<GateResult> run({
    required String command,
    required String workingDirectory,
    Duration timeout = defaultTimeout,
    int attempt = 1,
  }) async {
    final at = DateTime.now();
    final root = _normalizePath(workingDirectory);
    final buf = StringBuffer();

    Process process;
    try {
      process = await Process.start('/bin/sh', ['-c', command], workingDirectory: root);
    } catch (e) {
      return GateResult(
        at: at,
        attempt: attempt,
        projectRoot: root,
        command: command,
        exitCode: -1,
        tail: '[gate] failed to start `$command` in $root: $e',
      );
    }

    const decoder = Utf8Decoder(allowMalformed: true);
    final outSub = process.stdout.transform(decoder).listen(buf.write);
    final errSub = process.stderr.transform(decoder).listen(buf.write);

    var exitCode = -1;
    var timedOut = false;
    try {
      exitCode = await process.exitCode.timeout(timeout);
    } on TimeoutException {
      timedOut = true;
      process.kill(ProcessSignal.sigkill);
    }

    try {
      await Future.wait<void>([outSub.asFuture<void>(), errSub.asFuture<void>()])
          .timeout(const Duration(seconds: 3), onTimeout: () => const <void>[]);
    } catch (_) {
      // Output collection is best-effort; the exit code is what gates.
    } finally {
      await outSub.cancel();
      await errSub.cancel();
    }

    var tail = tailOf(buf.toString());
    if (timedOut) {
      final note = '[gate] `$command` timed out after ${timeout.inSeconds}s and was killed.';
      tail = tail.isEmpty ? note : '$tail\n$note';
    }

    return GateResult(
      at: at,
      attempt: attempt,
      projectRoot: root,
      command: command,
      exitCode: exitCode,
      tail: tail,
    );
  }

  /// Runs every target sequentially (a red gate does not stop the others).
  static Future<List<GateResult>> runAll(
    Iterable<GateTarget> targets, {
    Duration timeout = defaultTimeout,
    int attempt = 1,
  }) async {
    final out = <GateResult>[];
    for (final t in targets) {
      out.add(await run(command: t.command, workingDirectory: t.projectRoot, timeout: timeout, attempt: attempt));
    }
    return out;
  }

  /// Distinct (projectRoot, command) pairs for the owner projects of
  /// [writtenRelPaths] (effective-root relative) that have a configured
  /// command. Projects without a command are silently skipped; sorted by root.
  static List<GateTarget> gatesFor({
    required Iterable<String> writtenRelPaths,
    required ProjectConfigSnapshot snapshot,
    required V2Config config,
  }) {
    final byRoot = <String, GateTarget>{};

    for (final raw in writtenRelPaths) {
      final rel = v2NormRel(raw);
      if (rel.isEmpty) continue;

      final policy = snapshot.matchingFolderPolicyForRelativePath(rel);
      if (policy == null) continue;

      final root = _normalizePath(policy.ownerProjectRootPath);
      if (root.isEmpty || byRoot.containsKey(root)) continue;

      final cmd = config.commandForProjectRoot(root);
      if (cmd == null || cmd.trim().isEmpty) continue;

      byRoot[root] = GateTarget(projectRoot: root, command: cmd.trim());
    }

    final roots = byRoot.keys.toList()..sort();
    return roots.map((r) => byRoot[r]!).toList(growable: false);
  }

  /// Last [tailLines] lines / [tailChars] chars of [output], ANSI stripped.
  static String tailOf(String output) {
    final clean = stripAnsi(output).replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    final lines = clean.split('\n');
    final start = lines.length > tailLines ? lines.length - tailLines : 0;
    var tail = lines.sublist(start).join('\n').trim();
    if (tail.length > tailChars) tail = tail.substring(tail.length - tailChars);
    return tail;
  }

  static String stripAnsi(String s) => s.replaceAll(_ansi, '');

  static String _normalizePath(String path) {
    var p = path.replaceAll('\\', '/').trim();
    while (p.endsWith('/') && p.length > 1) {
      p = p.substring(0, p.length - 1);
    }
    return p;
  }
}
