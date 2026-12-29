import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:ai_project_shaper/modules/code_assistant_page/utils/meta_store.dart';
import 'package:ai_project_shaper/v2/models/v2_json.dart';
import 'package:flutter/foundation.dart';

/// Micro Shaper v2: run configuration — the per-owner-project gate commands
/// (key = project folder basename, value = shell command run in that project
/// root), the fix-loop cap, the context budget, the checkpoint toggle, the
/// gate timeout and (v2.1) the blocker settings: auto-run of safe blockers,
/// the PATH entries prepended for blocker shells and the blocker timeout.
/// Persisted in `<workspace meta root>/v2_config.json`:
///
/// ```json
/// {
///   "projects": { "ohlhof_homepage_v2": { "verifyCommand": "npm run build" } },
///   "fixLoopCap": 2,
///   "contextBudgetTokens": 150000,
///   "checkpointAfterSpec": true,
///   "gateTimeoutSeconds": 600,
///   "autoRunSafeBlockers": false,
///   "shellPathPrepend": ["/opt/homebrew/bin", "/usr/local/bin", "$HOME/.pub-cache/bin"],
///   "blockerTimeoutSeconds": 900
/// }
/// ```
class V2Config {
  final Map<String, String> verifyCommands;
  final int fixLoopCap;
  final int contextBudgetTokens;
  final bool checkpointAfterSpec;
  final int gateTimeoutSeconds;

  /// Assumption a3: run bootstrap and dependency blockers that pass
  /// [BlockerCommandPolicy] without a click. Off by default.
  final bool autoRunSafeBlockers;

  /// PATH entries prepended for blocker shells; `$HOME` is expanded at use
  /// time, entries that are not directories are skipped (assumption a2).
  final List<String> shellPathPrepend;

  /// Timeout of one blocker command (SIGTERM → SIGKILL after it).
  final int blockerTimeoutSeconds;

  const V2Config({
    this.verifyCommands = const <String, String>{},
    this.fixLoopCap = 2,
    this.contextBudgetTokens = 150000,
    this.checkpointAfterSpec = true,
    this.gateTimeoutSeconds = 600,
    this.autoRunSafeBlockers = false,
    this.shellPathPrepend = kDefaultShellPathPrepend,
    this.blockerTimeoutSeconds = 900,
  });

  static const V2Config defaults = V2Config();

  /// The house default of [shellPathPrepend]: Homebrew, /usr/local, the pub
  /// cache, fvm and a plain `~/flutter` checkout.
  static const List<String> kDefaultShellPathPrepend = <String>[
    '/opt/homebrew/bin',
    '/usr/local/bin',
    '\$HOME/.pub-cache/bin',
    '\$HOME/fvm/default/bin',
    '\$HOME/flutter/bin',
  ];

  /// Tolerant parse: `projects: {name: {verifyCommand}}` (concept-doc shape),
  /// `projects: {name: "cmd"}` and a flat `verifyCommands: {name: cmd}` are
  /// all accepted; `budgetTokens` is an alias of `contextBudgetTokens`. The
  /// blocker fields fall back to their defaults when absent.
  factory V2Config.fromJson(Map<String, dynamic> json) {
    final cmds = <String, String>{};

    void take(String rawName, dynamic rawCmd) {
      final name = v2Str(rawName);
      if (name.isEmpty) return;
      final cmd = rawCmd is Map ? v2Str(rawCmd['verifyCommand'] ?? rawCmd['command']) : v2Str(rawCmd);
      if (cmd.isEmpty) return;
      cmds[name] = cmd;
    }

    final projects = json['projects'];
    if (projects is Map) projects.forEach((k, v) => take(k.toString(), v));

    final flat = json['verifyCommands'];
    if (flat is Map) flat.forEach((k, v) => take(k.toString(), v));

    final List<String> prepend = json.containsKey('shellPathPrepend')
        ? List.unmodifiable(v2StringList(json['shellPathPrepend']))
        : defaults.shellPathPrepend;

    return V2Config(
      verifyCommands: Map.unmodifiable(cmds),
      fixLoopCap: math.max(0, v2IntOf(json['fixLoopCap'], defaults.fixLoopCap)),
      contextBudgetTokens: math.max(
          1000, v2IntOf(json['contextBudgetTokens'] ?? json['budgetTokens'], defaults.contextBudgetTokens)),
      checkpointAfterSpec: v2Bool(json['checkpointAfterSpec'], defaults.checkpointAfterSpec),
      gateTimeoutSeconds: math.max(1, v2IntOf(json['gateTimeoutSeconds'], defaults.gateTimeoutSeconds)),
      autoRunSafeBlockers: v2Bool(json['autoRunSafeBlockers'], defaults.autoRunSafeBlockers),
      shellPathPrepend: prepend,
      blockerTimeoutSeconds:
          math.max(1, v2IntOf(json['blockerTimeoutSeconds'], defaults.blockerTimeoutSeconds)),
    );
  }

  Map<String, dynamic> toJson() {
    final names = verifyCommands.keys.toList()..sort();
    return {
      'projects': {for (final n in names) n: {'verifyCommand': verifyCommands[n]}},
      'fixLoopCap': fixLoopCap,
      'contextBudgetTokens': contextBudgetTokens,
      'checkpointAfterSpec': checkpointAfterSpec,
      'gateTimeoutSeconds': gateTimeoutSeconds,
      'autoRunSafeBlockers': autoRunSafeBlockers,
      'shellPathPrepend': shellPathPrepend,
      'blockerTimeoutSeconds': blockerTimeoutSeconds,
    };
  }

  String toPrettyJson() => v2Pretty.convert(toJson());

  Duration get gateTimeout => Duration(seconds: gateTimeoutSeconds);

  Duration get blockerTimeout => Duration(seconds: blockerTimeoutSeconds);

  /// Gate command for the project whose root folder is [absProjectRoot]
  /// (basename lookup, exact first, then case-insensitive); null when none.
  String? commandForProjectRoot(String absProjectRoot) => commandForProjectName(_basename(absProjectRoot));

  /// Gate command by project folder name; null when none or empty.
  String? commandForProjectName(String projectName) {
    final name = projectName.trim();
    if (name.isEmpty) return null;

    final exact = (verifyCommands[name] ?? '').trim();
    if (exact.isNotEmpty) return exact;

    final lower = name.toLowerCase();
    for (final e in verifyCommands.entries) {
      if (e.key.trim().toLowerCase() == lower && e.value.trim().isNotEmpty) return e.value.trim();
    }
    return null;
  }

  /// [shellPathPrepend] with `$HOME` / `~` expanded from the environment,
  /// normalized, deduped and limited to entries that exist as directories.
  List<String> expandedShellPathPrepend() {
    final home = _normalizePath(Platform.environment['HOME'] ?? '');
    final out = <String>[];
    for (final raw in shellPathPrepend) {
      var p = raw.trim();
      if (p.isEmpty) continue;
      final needsHome = p.contains('\$HOME') || p.contains('\${HOME}') || p.startsWith('~');
      if (needsHome && home.isEmpty) continue;
      p = p.replaceAll('\${HOME}', home).replaceAll('\$HOME', home);
      if (p.startsWith('~')) p = '$home${p.substring(1)}';
      p = _normalizePath(p);
      if (p.isEmpty || out.contains(p)) continue;
      try {
        if (!Directory(p).existsSync()) continue;
      } catch (_) {
        continue;
      }
      out.add(p);
    }
    return out;
  }

  /// The environment of a blocker shell: `Platform.environment` with the
  /// expanded [shellPathPrepend] entries in front of PATH, `CI=true` and
  /// `npm_config_yes=true` so CLIs never wait for a prompt (assumption a2).
  Map<String, String> blockerEnvironment() {
    final env = Map<String, String>.from(Platform.environment);
    final pathKey = env.keys.firstWhere((k) => k.toUpperCase() == 'PATH', orElse: () => 'PATH');
    final current = (env[pathKey] ?? '').split(':').where((s) => s.trim().isNotEmpty).toList();
    final prepend = expandedShellPathPrepend();
    final merged = <String>[...prepend, ...current.where((c) => !prepend.contains(c))];
    env[pathKey] = merged.join(':');
    env['CI'] = 'true';
    env['npm_config_yes'] = 'true';
    return env;
  }

  V2Config copyWith({
    Map<String, String>? verifyCommands,
    int? fixLoopCap,
    int? contextBudgetTokens,
    bool? checkpointAfterSpec,
    int? gateTimeoutSeconds,
    bool? autoRunSafeBlockers,
    List<String>? shellPathPrepend,
    int? blockerTimeoutSeconds,
  }) {
    return V2Config(
      verifyCommands: verifyCommands == null ? this.verifyCommands : Map.unmodifiable(verifyCommands),
      fixLoopCap: fixLoopCap ?? this.fixLoopCap,
      contextBudgetTokens: contextBudgetTokens ?? this.contextBudgetTokens,
      checkpointAfterSpec: checkpointAfterSpec ?? this.checkpointAfterSpec,
      gateTimeoutSeconds: gateTimeoutSeconds ?? this.gateTimeoutSeconds,
      autoRunSafeBlockers: autoRunSafeBlockers ?? this.autoRunSafeBlockers,
      shellPathPrepend: shellPathPrepend == null ? this.shellPathPrepend : List.unmodifiable(shellPathPrepend),
      blockerTimeoutSeconds: blockerTimeoutSeconds ?? this.blockerTimeoutSeconds,
    );
  }

  /// Sets (or with an empty/null [command] removes) one project's gate.
  V2Config withCommand(String projectName, String? command) {
    final name = projectName.trim();
    if (name.isEmpty) return this;
    final next = Map<String, String>.from(verifyCommands);
    final cmd = (command ?? '').trim();
    if (cmd.isEmpty) {
      next.remove(name);
    } else {
      next[name] = cmd;
    }
    return copyWith(verifyCommands: next);
  }

  static String _basename(String path) {
    final p = _normalizePath(path);
    final idx = p.lastIndexOf('/');
    return idx == -1 ? p : p.substring(idx + 1);
  }

  static String _normalizePath(String path) {
    var p = path.replaceAll('\\', '/').trim();
    while (p.endsWith('/') && p.length > 1) {
      p = p.substring(0, p.length - 1);
    }
    return p;
  }
}

/// Load/save of [V2Config] at `<workspace meta root>/v2_config.json`;
/// defaults are written when the file is absent. [configNotifier] carries the
/// last loaded/saved config for the UI.
class V2ConfigStore {
  V2ConfigStore._();

  static const String fileName = 'v2_config.json';

  static final ValueNotifier<V2Config> configNotifier = ValueNotifier<V2Config>(V2Config.defaults);

  static String filePath() => '${MetaStore.workspaceMetaRoot()}/$fileName';

  /// Reads the config file; writes the defaults when absent. A broken file is
  /// left untouched and the defaults are used.
  static Future<V2Config> load() async {
    final file = File(filePath());
    var config = V2Config.defaults;
    try {
      if (!await file.exists()) {
        await _write(config);
      } else {
        final decoded = jsonDecode(await file.readAsString());
        if (decoded is Map) {
          config = V2Config.fromJson(Map<String, dynamic>.from(decoded));
        } else {
          print('V2ConfigStore: ${file.path} is not a JSON object — using defaults.');
        }
      }
    } catch (e) {
      print('V2ConfigStore: failed to read ${file.path} ($e) — using defaults.');
    }
    configNotifier.value = config;
    return config;
  }

  static Future<V2Config> save(V2Config config) async {
    await _write(config);
    configNotifier.value = config;
    return config;
  }

  static Future<void> _write(V2Config config) async {
    final file = File(filePath());
    await file.parent.create(recursive: true);
    await file.writeAsString('${config.toPrettyJson()}\n');
  }
}
