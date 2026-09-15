import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:ai_project_shaper/v2/gate/verify_command_runner.dart';
import 'package:ai_project_shaper/v2/models/blocker_task.dart';
import 'package:ai_project_shaper/v2/models/v2_json.dart';
import 'package:ai_project_shaper/v2/routing/v2_config.dart';
import 'package:ai_project_shaper/v2/store/blocker_store.dart';
import 'package:flutter/foundation.dart';

/// Micro Shaper v2.1: runs one blocker task — a shell command through
/// `/bin/sh -c` in the task's cwd (assumption a2: PATH prepended from the
/// config, `CI=true`, `npm_config_yes=true`, no PTY, SIGTERM → SIGKILL on
/// timeout) or a set of seed files written under the cwd. Manual tasks are
/// never run here; they are marked done by hand. Results are data, never
/// exceptions: a red command is a `failed` task with the log tail.
class BlockerRunner {
  BlockerRunner._();

  /// Grace between SIGTERM and SIGKILL on a timed-out command.
  static const Duration killGrace = Duration(seconds: 5);

  /// Id of the task running right now (null when idle) — for the sheet.
  static final ValueNotifier<String?> runningTaskId = ValueNotifier<String?>(null);

  /// Runs [task] and returns it as `done` or `failed`. Throws [StateError]
  /// for manual tasks. [onLog] receives every output chunk as it arrives.
  static Future<BlockerTask> run(
    BlockerTask task, {
    required V2Config config,
    void Function(String chunk)? onLog,
  }) async {
    switch (task.kind) {
      case BlockerKind.manual:
        throw StateError('manual tasks are marked done by hand');
      case BlockerKind.seed:
        return _runSeed(task, onLog);
      case BlockerKind.command:
        return _runCommand(task, config, onLog);
    }
  }

  /// Marks [task] running in the store, runs it, stores the result.
  static Future<BlockerTask> runAndStore(
    String anchorRoot,
    BlockerTask task, {
    required V2Config config,
    void Function(String chunk)? onLog,
  }) async {
    if (task.kind == BlockerKind.manual) throw StateError('manual tasks are marked done by hand');

    final store = BlockerStore.instance;
    final running = task.markRunning();
    await store.update(anchorRoot, running);
    runningTaskId.value = task.id;

    BlockerTask result;
    try {
      result = await run(running, config: config, onLog: onLog);
    } catch (e) {
      result = running.markFailed(-1, '[blocker] $e');
    } finally {
      if (runningTaskId.value == task.id) runningTaskId.value = null;
    }

    await store.update(anchorRoot, result);
    return result;
  }

  /// Runs the open, auto-runnable tasks of [tasks] one after another (in
  /// list order) via [runAndStore]; stops at the first task that does not end
  /// `done`. Returns the tasks actually run, with their results.
  static Future<List<BlockerTask>> runAllSafe(
    String anchorRoot,
    List<BlockerTask> tasks, {
    required V2Config config,
    void Function(BlockerTask task, String chunk)? onLog,
  }) async {
    final out = <BlockerTask>[];
    for (final t in tasks) {
      if (!t.isOpen || !t.isAutoRunnable) continue;
      final r = await runAndStore(
        anchorRoot,
        t,
        config: config,
        onLog: onLog == null ? null : (chunk) => onLog(t, chunk),
      );
      out.add(r);
      if (r.status != BlockerStatus.done) break;
    }
    return out;
  }

  /// Null when [rel] is a safe project-relative seed path, otherwise why not
  /// (empty, absolute, `~`, a `..` segment).
  static String? seedPathProblem(String rel) {
    final raw = rel.replaceAll('\\', '/').trim();
    if (raw.isEmpty) return 'empty path';
    if (raw.startsWith('/')) return 'absolute path';
    if (RegExp(r'^[A-Za-z]:/').hasMatch(raw)) return 'absolute path';
    if (raw.startsWith('~')) return 'home-directory shorthand';
    if (raw.split('/').any((s) => s == '..')) return '".." segment';
    if (v2NormRel(raw).isEmpty) return 'empty path';
    return null;
  }

  /// ANSI-stripped, line-ending-normalised tail of a blocker log (200 lines /
  /// 16k chars — the blocker cap of [BlockerTask.tailOf]).
  static String tailOf(String output) => BlockerTask.tailOf(VerifyCommandRunner.stripAnsi(output));

  // ---------------------------------------------------------------------
  // Seed files
  // ---------------------------------------------------------------------

  static Future<BlockerTask> _runSeed(BlockerTask task, void Function(String chunk)? onLog) async {
    final cwd = _normalizePath(task.cwd);
    if (cwd.isEmpty) return task.markFailed(-1, '[seed] task has no cwd');
    if (task.seedFiles.isEmpty) return task.markFailed(-1, '[seed] task has no seed files');

    final keys = task.seedFiles.keys.toList()..sort();
    for (final k in keys) {
      final problem = seedPathProblem(k);
      if (problem != null) {
        return task.markFailed(-1, '[seed] refused "$k": $problem — nothing written');
      }
    }

    final log = StringBuffer();
    void emit(String line) {
      log.writeln(line);
      onLog?.call('$line\n');
    }

    try {
      await Directory(cwd).create(recursive: true);
      for (final k in keys) {
        final rel = v2NormRel(k);
        final file = File('$cwd/$rel');
        final existed = await file.exists();
        await file.parent.create(recursive: true);
        await file.writeAsString(task.seedFiles[k] ?? '');
        emit('${existed ? 'replaced' : 'wrote'} $rel');
      }
    } catch (e) {
      emit('[seed] failed: $e');
      return task.markFailed(-1, log.toString());
    }

    return task.markDone(0, log.toString());
  }

  // ---------------------------------------------------------------------
  // Commands
  // ---------------------------------------------------------------------

  static Future<BlockerTask> _runCommand(
    BlockerTask task,
    V2Config config,
    void Function(String chunk)? onLog,
  ) async {
    final cwd = _normalizePath(task.cwd);
    final command = task.command.trim();
    if (command.isEmpty) return task.markFailed(-1, '[blocker] empty command');

    var cwdExists = false;
    try {
      cwdExists = cwd.isNotEmpty && await Directory(cwd).exists();
    } catch (_) {
      cwdExists = false;
    }
    if (!cwdExists) {
      return task.markFailed(-1, '[blocker] cwd does not exist: ${cwd.isEmpty ? '(empty)' : cwd}');
    }

    final buf = StringBuffer();

    Process process;
    try {
      process = await Process.start(
        '/bin/sh',
        ['-c', command],
        workingDirectory: cwd,
        environment: config.blockerEnvironment(),
      );
    } catch (e) {
      return task.markFailed(-1, '[blocker] failed to start `$command` in $cwd: $e');
    }

    const decoder = Utf8Decoder(allowMalformed: true);
    void take(String chunk) {
      buf.write(chunk);
      try {
        onLog?.call(chunk);
      } catch (_) {
        // A UI listener must never break the run.
      }
    }

    final outSub = process.stdout.transform(decoder).listen(take);
    final errSub = process.stderr.transform(decoder).listen(take);

    var exitCode = -1;
    var timedOut = false;
    var forced = false;
    try {
      exitCode = await process.exitCode.timeout(config.blockerTimeout);
    } on TimeoutException {
      timedOut = true;
      exitCode = -1;
      process.kill(ProcessSignal.sigterm);
      try {
        await process.exitCode.timeout(killGrace);
      } on TimeoutException {
        forced = true;
        process.kill(ProcessSignal.sigkill);
        try {
          await process.exitCode.timeout(const Duration(seconds: 3));
        } catch (_) {
          // The shell refused to die within the grace — reported below.
        }
      }
    }

    try {
      await Future.wait<void>([outSub.asFuture<void>(), errSub.asFuture<void>()])
          .timeout(const Duration(seconds: 3), onTimeout: () => const <void>[]);
    } catch (_) {
      // Output collection is best-effort; the exit code is what counts.
    } finally {
      await outSub.cancel();
      await errSub.cancel();
    }

    var log = tailOf(buf.toString());
    if (timedOut) {
      final note = '[blocker] `$command` timed out after ${config.blockerTimeoutSeconds}s and was terminated'
          '${forced ? ' (SIGTERM ignored, SIGKILL sent)' : ' (SIGTERM)'}. '
          'Children the shell spawned may still run — check `ps` before running it again.';
      log = log.isEmpty ? note : '$log\n$note';
      return task.markFailed(-1, log);
    }

    return exitCode == 0 ? task.markDone(0, log) : task.markFailed(exitCode, log);
  }

  static String _normalizePath(String path) {
    var p = path.replaceAll('\\', '/').trim();
    while (p.endsWith('/') && p.length > 1) {
      p = p.substring(0, p.length - 1);
    }
    return p;
  }
}
