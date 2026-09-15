import 'dart:math';

import 'package:ai_project_shaper/v2/models/v2_json.dart';

/// Micro Shaper v2.1: a blocker task — the one runtime concept the workspace
/// layer adds. A task is a reason plus an editable shell command (or a set of
/// seed files, or a plain manual note), the directory it runs in, a status and
/// the tail of its log. Tasks come from workspace bootstrap, a blueprint
/// import, plan- and WP-level dependency declarations, a review or by hand and
/// live per workspace in `<meta>/<anchor>/blockers.json` (see BlockerStore).
///
/// Immutable; every mutation returns a copy with a fresh `updatedAt`.

/// What a task does when it runs.
enum BlockerKind { command, seed, manual }

extension BlockerKindX on BlockerKind {
  /// Human label for chips and lists.
  String get label {
    switch (this) {
      case BlockerKind.command:
        return 'command';
      case BlockerKind.seed:
        return 'seed files';
      case BlockerKind.manual:
        return 'manual';
    }
  }
}

/// Lifecycle of a task: `open` and `failed` block a run, `done` and `skipped`
/// are terminal, `running` is transient.
enum BlockerStatus { open, running, done, failed, skipped }

extension BlockerStatusX on BlockerStatus {
  /// Human label for chips and lists.
  String get label {
    switch (this) {
      case BlockerStatus.open:
        return 'open';
      case BlockerStatus.running:
        return 'running';
      case BlockerStatus.done:
        return 'done';
      case BlockerStatus.failed:
        return 'failed';
      case BlockerStatus.skipped:
        return 'skipped';
    }
  }

  /// Blocks a run (open or failed).
  bool get isOpen => this == BlockerStatus.open || this == BlockerStatus.failed;

  /// Nothing left to do (done or skipped).
  bool get isTerminal => this == BlockerStatus.done || this == BlockerStatus.skipped;
}

/// Where a task came from.
enum BlockerOrigin { bootstrap, blueprint, plan, wp, review, manual }

extension BlockerOriginX on BlockerOrigin {
  /// Human label for chips and lists.
  String get label {
    switch (this) {
      case BlockerOrigin.bootstrap:
        return 'bootstrap';
      case BlockerOrigin.blueprint:
        return 'blueprint';
      case BlockerOrigin.plan:
        return 'plan';
      case BlockerOrigin.wp:
        return 'WP';
      case BlockerOrigin.review:
        return 'review';
      case BlockerOrigin.manual:
        return 'manual';
    }
  }
}

/// The auto-run safety allowlist (assumption a3): a command may run without a
/// click only when every `&&`-segment starts with one of
/// [kAllowedFirstTokens], `git` is limited to [kGitSubcommands] and none of
/// the [kForbidden] fragments appears anywhere. Deliberately conservative —
/// a false negative costs one click, a false positive costs a repo.
class BlockerCommandPolicy {
  BlockerCommandPolicy._();

  static const Set<String> kAllowedFirstTokens = {'dart', 'flutter', 'npm', 'npx', 'git', 'mkdir'};
  static const Set<String> kGitSubcommands = {'init', 'add', 'commit', 'status'};
  static const List<String> kForbidden = ['rm ', 'sudo', 'curl', 'wget', '|', '>', ';', '\$(', '`'];

  static final RegExp _whitespace = RegExp(r'\s+');

  /// Null when [command] is safe to auto-run, otherwise why it is not (empty
  /// command, forbidden fragment, unknown first token, git subcommand).
  static String? reason(String command) {
    final cmd = command.trim();
    if (cmd.isEmpty) return 'empty command';

    for (final f in kForbidden) {
      if (cmd.contains(f)) return 'forbidden fragment "${f.trim()}"';
    }

    final segments = cmd.split('&&').map((s) => s.trim()).toList(growable: false);
    for (final seg in segments) {
      if (seg.isEmpty) return 'empty command segment around "&&"';
      final tokens = seg.split(_whitespace);
      final first = tokens.first;
      if (!kAllowedFirstTokens.contains(first)) return 'unknown first token "$first"';
      if (first == 'git') {
        final sub = tokens.length > 1 ? tokens[1] : '';
        if (!kGitSubcommands.contains(sub)) {
          return 'git subcommand "${sub.isEmpty ? '(none)' : sub}" is not allowed (only ${kGitSubcommands.join(', ')})';
        }
      }
    }

    return null;
  }

  /// True when [reason] is null.
  static bool isSafe(String command) => reason(command) == null;
}

/// One blocker task. `projectName` is the folder basename the task belongs to
/// (the project may not exist yet), `projectRoot` its absolute path, `cwd` the
/// directory the command runs in (the workspace root for scaffold commands).
class BlockerTask {
  final String id;
  final BlockerOrigin origin;
  final BlockerKind kind;

  /// Plan the task belongs to; null = blocks every run of the workspace.
  final String? planId;
  final int? wpIndex;
  final String projectName;
  final String projectRoot;
  final String cwd;
  final String title;
  final String reason;

  /// Editable shell command; '' for seed and manual tasks.
  final String command;

  /// Seed kind: project-relative path → file content.
  final Map<String, String> seedFiles;
  final BlockerStatus status;
  final int? exitCode;

  /// Tail of the last run's combined output.
  final String log;

  /// Tool notes (e.g. 're-opened: postgres still missing').
  final String note;
  final DateTime createdAt;
  final DateTime updatedAt;

  const BlockerTask({
    required this.id,
    required this.origin,
    required this.kind,
    this.planId,
    this.wpIndex,
    this.projectName = '',
    this.projectRoot = '',
    this.cwd = '',
    required this.title,
    this.reason = '',
    this.command = '',
    this.seedFiles = const <String, String>{},
    this.status = BlockerStatus.open,
    this.exitCode,
    this.log = '',
    this.note = '',
    required this.createdAt,
    required this.updatedAt,
  });

  /// A new open task with a fresh id and timestamps.
  factory BlockerTask.create({
    required BlockerOrigin origin,
    required BlockerKind kind,
    required String title,
    String? planId,
    int? wpIndex,
    String projectName = '',
    String projectRoot = '',
    String cwd = '',
    String reason = '',
    String command = '',
    Map<String, String> seedFiles = const <String, String>{},
    String note = '',
  }) {
    final now = DateTime.now();
    return BlockerTask(
      id: newId(),
      origin: origin,
      kind: kind,
      planId: (planId ?? '').trim().isEmpty ? null : planId!.trim(),
      wpIndex: wpIndex,
      projectName: projectName.trim(),
      projectRoot: _normPath(projectRoot),
      cwd: _normPath(cwd),
      title: title.trim(),
      reason: reason.trim(),
      command: command.trim(),
      seedFiles: Map.unmodifiable(seedFiles),
      note: note.trim(),
      createdAt: now,
      updatedAt: now,
    );
  }

  static const int kLogTailLines = 200;
  static const int kLogTailChars = 16000;
  static const String _base36 = '0123456789abcdefghijklmnopqrstuvwxyz';
  static final Random _random = Random();

  /// `blk_<microsecondsSinceEpoch><4 random base36 chars>`.
  static String newId() {
    final sb = StringBuffer('blk_${DateTime.now().microsecondsSinceEpoch}');
    for (var i = 0; i < 4; i++) {
      sb.write(_base36[_random.nextInt(_base36.length)]);
    }
    return sb.toString();
  }

  /// Last [kLogTailLines] lines / [kLogTailChars] chars of [log].
  static String tailOf(String log) {
    final clean = log.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    final lines = clean.split('\n');
    final start = lines.length > kLogTailLines ? lines.length - kLogTailLines : 0;
    var tail = lines.sublist(start).join('\n').trimRight();
    if (tail.length > kLogTailChars) tail = tail.substring(tail.length - kLogTailChars);
    return tail;
  }

  factory BlockerTask.fromJson(Map<String, dynamic> json) {
    final now = DateTime.now();
    final planId = v2Str(json['planId']);
    final command = (json['command'] ?? '').toString().trim();
    final seedFiles = _seedFilesOf(json['seedFiles']);

    final BlockerKind kind;
    if (json['kind'] == null) {
      kind = command.isNotEmpty
          ? BlockerKind.command
          : (seedFiles.isNotEmpty ? BlockerKind.seed : BlockerKind.manual);
    } else {
      kind = v2EnumByName(BlockerKind.values, json['kind'], BlockerKind.manual);
    }

    final id = v2Str(json['id']);
    return BlockerTask(
      id: id.isEmpty ? newId() : id,
      origin: v2EnumByName(BlockerOrigin.values, json['origin'], BlockerOrigin.manual),
      kind: kind,
      planId: planId.isEmpty ? null : planId,
      wpIndex: json['wpIndex'] == null ? null : v2IntOf(json['wpIndex'], 0),
      projectName: v2Str(json['projectName'] ?? json['project']),
      projectRoot: _normPath(v2Str(json['projectRoot'])),
      cwd: _normPath(v2Str(json['cwd'])),
      title: v2Str(json['title']),
      reason: (json['reason'] ?? '').toString().trim(),
      command: command,
      seedFiles: seedFiles,
      status: v2EnumByName(BlockerStatus.values, json['status'], BlockerStatus.open),
      exitCode: json['exitCode'] == null ? null : v2IntOf(json['exitCode'], 0),
      log: (json['log'] ?? '').toString(),
      note: (json['note'] ?? '').toString().trim(),
      createdAt: v2DateOf(json['createdAt']) ?? now,
      updatedAt: v2DateOf(json['updatedAt']) ?? now,
    );
  }

  static Map<String, String> _seedFilesOf(dynamic raw) {
    if (raw is! Map) return const <String, String>{};
    final out = <String, String>{};
    raw.forEach((k, v) {
      final rel = v2NormRel(k.toString());
      if (rel.isEmpty) return;
      out[rel] = (v ?? '').toString();
    });
    return Map.unmodifiable(out);
  }

  Map<String, dynamic> toJson() {
    final keys = seedFiles.keys.toList()..sort();
    return {
      'id': id,
      'origin': origin.name,
      'kind': kind.name,
      'planId': planId,
      'wpIndex': wpIndex,
      'projectName': projectName,
      'projectRoot': projectRoot,
      'cwd': cwd,
      'title': title,
      'reason': reason,
      'command': command,
      'seedFiles': {for (final k in keys) k: seedFiles[k]},
      'status': status.name,
      'exitCode': exitCode,
      'log': log,
      'note': note,
      'createdAt': createdAt.toIso8601String(),
      'updatedAt': updatedAt.toIso8601String(),
    };
  }

  // ---------------------------------------------------------------------
  // Derived state
  // ---------------------------------------------------------------------

  /// Blocks a run (open or failed).
  bool get isOpen => status.isOpen;

  /// Done or skipped.
  bool get isTerminal => status.isTerminal;

  bool get isRunning => status == BlockerStatus.running;

  bool get hasCommand => kind == BlockerKind.command && command.trim().isNotEmpty;

  /// Seed tasks always; command tasks when [BlockerCommandPolicy] allows the
  /// command; manual tasks never.
  bool get isAutoRunnable {
    switch (kind) {
      case BlockerKind.seed:
        return true;
      case BlockerKind.command:
        return BlockerCommandPolicy.isSafe(command);
      case BlockerKind.manual:
        return false;
    }
  }

  /// Why the command may not auto-run (null when it may, or for seed tasks).
  String? get autoRunBlockReason {
    switch (kind) {
      case BlockerKind.seed:
        return null;
      case BlockerKind.command:
        return BlockerCommandPolicy.reason(command);
      case BlockerKind.manual:
        return 'manual task — only a human can mark it done';
    }
  }

  /// `bootstrap · skadedyr_api · Scaffold shelf API`
  String get label {
    final sb = StringBuffer(origin.name);
    if (projectName.trim().isNotEmpty) sb.write(' · ${projectName.trim()}');
    sb.write(' · $title');
    return sb.toString();
  }

  /// Identity of a command task for the store's dedupe (cwd + command).
  String get dedupeKey => '${cwd.trim()}::${command.trim()}';

  // ---------------------------------------------------------------------
  // Mutations (return copies)
  // ---------------------------------------------------------------------

  BlockerTask copyWith({
    BlockerOrigin? origin,
    BlockerKind? kind,
    String? planId,
    int? wpIndex,
    String? projectName,
    String? projectRoot,
    String? cwd,
    String? title,
    String? reason,
    String? command,
    Map<String, String>? seedFiles,
    BlockerStatus? status,
    int? exitCode,
    String? log,
    String? note,
    DateTime? updatedAt,
  }) {
    return BlockerTask(
      id: id,
      origin: origin ?? this.origin,
      kind: kind ?? this.kind,
      planId: planId ?? this.planId,
      wpIndex: wpIndex ?? this.wpIndex,
      projectName: projectName ?? this.projectName,
      projectRoot: projectRoot ?? this.projectRoot,
      cwd: cwd ?? this.cwd,
      title: title ?? this.title,
      reason: reason ?? this.reason,
      command: command ?? this.command,
      seedFiles: seedFiles == null ? this.seedFiles : Map.unmodifiable(seedFiles),
      status: status ?? this.status,
      exitCode: exitCode ?? this.exitCode,
      log: log ?? this.log,
      note: note ?? this.note,
      createdAt: createdAt,
      updatedAt: updatedAt ?? DateTime.now(),
    );
  }

  BlockerTask markRunning() => copyWith(status: BlockerStatus.running, log: '');

  BlockerTask markDone([int exitCode = 0, String log = '']) =>
      copyWith(status: BlockerStatus.done, exitCode: exitCode, log: tailOf(log));

  BlockerTask markFailed([int? exitCode, String log = '']) => BlockerTask(
        id: id,
        origin: origin,
        kind: kind,
        planId: planId,
        wpIndex: wpIndex,
        projectName: projectName,
        projectRoot: projectRoot,
        cwd: cwd,
        title: title,
        reason: reason,
        command: command,
        seedFiles: seedFiles,
        status: BlockerStatus.failed,
        exitCode: exitCode,
        log: tailOf(log),
        note: note,
        createdAt: createdAt,
        updatedAt: DateTime.now(),
      );

  BlockerTask markSkipped() => copyWith(status: BlockerStatus.skipped);

  /// Back to open with a tool note (e.g. a re-check found the package missing).
  BlockerTask reopen(String note) => copyWith(status: BlockerStatus.open, note: note.trim());

  /// The edited command; the task stays what it is otherwise.
  BlockerTask withCommand(String text) => copyWith(command: text.trim());

  static String _normPath(String path) {
    var p = path.replaceAll('\\', '/').trim();
    while (p.endsWith('/') && p.length > 1) {
      p = p.substring(0, p.length - 1);
    }
    return p;
  }
}
