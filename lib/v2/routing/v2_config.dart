import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:ai_project_shaper/modules/code_assistant_page/utils/meta_store.dart';
import 'package:ai_project_shaper/v2/models/v2_json.dart';
import 'package:flutter/foundation.dart';

/// Micro Shaper v2: run configuration — the per-owner-project gate commands
/// (key = project folder basename, value = shell command run in that project
/// root), the fix-loop cap, the context budget, the checkpoint toggle and the
/// gate timeout. Persisted in `<workspace meta root>/v2_config.json`:
///
/// ```json
/// {
///   "projects": { "ohlhof_homepage_v2": { "verifyCommand": "npm run build" } },
///   "fixLoopCap": 2,
///   "contextBudgetTokens": 150000,
///   "checkpointAfterSpec": true,
///   "gateTimeoutSeconds": 600
/// }
/// ```
class V2Config {
  final Map<String, String> verifyCommands;
  final int fixLoopCap;
  final int contextBudgetTokens;
  final bool checkpointAfterSpec;
  final int gateTimeoutSeconds;

  const V2Config({
    this.verifyCommands = const <String, String>{},
    this.fixLoopCap = 2,
    this.contextBudgetTokens = 150000,
    this.checkpointAfterSpec = true,
    this.gateTimeoutSeconds = 600,
  });

  static const V2Config defaults = V2Config();

  /// Tolerant parse: `projects: {name: {verifyCommand}}` (concept-doc shape),
  /// `projects: {name: "cmd"}` and a flat `verifyCommands: {name: cmd}` are
  /// all accepted; `budgetTokens` is an alias of `contextBudgetTokens`.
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

    return V2Config(
      verifyCommands: Map.unmodifiable(cmds),
      fixLoopCap: math.max(0, v2IntOf(json['fixLoopCap'], defaults.fixLoopCap)),
      contextBudgetTokens: math.max(
          1000, v2IntOf(json['contextBudgetTokens'] ?? json['budgetTokens'], defaults.contextBudgetTokens)),
      checkpointAfterSpec: v2Bool(json['checkpointAfterSpec'], defaults.checkpointAfterSpec),
      gateTimeoutSeconds: math.max(1, v2IntOf(json['gateTimeoutSeconds'], defaults.gateTimeoutSeconds)),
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
    };
  }

  String toPrettyJson() => v2Pretty.convert(toJson());

  Duration get gateTimeout => Duration(seconds: gateTimeoutSeconds);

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

  V2Config copyWith({
    Map<String, String>? verifyCommands,
    int? fixLoopCap,
    int? contextBudgetTokens,
    bool? checkpointAfterSpec,
    int? gateTimeoutSeconds,
  }) {
    return V2Config(
      verifyCommands: verifyCommands == null ? this.verifyCommands : Map.unmodifiable(verifyCommands),
      fixLoopCap: fixLoopCap ?? this.fixLoopCap,
      contextBudgetTokens: contextBudgetTokens ?? this.contextBudgetTokens,
      checkpointAfterSpec: checkpointAfterSpec ?? this.checkpointAfterSpec,
      gateTimeoutSeconds: gateTimeoutSeconds ?? this.gateTimeoutSeconds,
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
    var p = path.replaceAll('\\', '/').trim();
    while (p.endsWith('/') && p.length > 1) {
      p = p.substring(0, p.length - 1);
    }
    final idx = p.lastIndexOf('/');
    return idx == -1 ? p : p.substring(idx + 1);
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
