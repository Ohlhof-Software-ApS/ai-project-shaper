import 'package:ai_project_shaper/modules/code_assistant_page/models/work_plan.dart';
import 'package:ai_project_shaper/v2/models/v2_json.dart';

/// Where a declared package goes: a regular or a dev dependency.
enum DependencyScope { main, dev }

extension DependencyScopeX on DependencyScope {
  /// Wire/prompt label (`main`, `dev`).
  String get label => name;
}

/// Micro Shaper v2.1: one package a work package needs in one project.
/// Contracts declare them, executors report `newDependencies`; the tool diffs
/// them against the read-only manifests and turns missing ones into
/// `dart pub add …` / `flutter pub add …` / `npm install …` blocker tasks —
/// the model never edits `pubspec.yaml` or `package.json`.
class WpDependency {
  /// Project folder (workspace mode); '' = the anchor / only project.
  final String project;
  final String package;
  final DependencyScope scope;
  final String reason;

  const WpDependency({
    this.project = '',
    required this.package,
    this.scope = DependencyScope.main,
    this.reason = '',
  });

  /// Tolerant: `scope` as `dev`/`main` (or anything starting with `dev`), else
  /// `dev: true | 'yes' | 1`; `project`/`folder`, `package`/`name`.
  factory WpDependency.fromJson(Map<String, dynamic> json) {
    final scopeRaw = v2Str(json['scope'] ?? json['type']).toLowerCase();
    final DependencyScope scope;
    if (scopeRaw.startsWith('dev')) {
      scope = DependencyScope.dev;
    } else if (scopeRaw.isNotEmpty) {
      scope = DependencyScope.main;
    } else {
      scope = v2Bool(json['dev'] ?? json['isDev'], false) ? DependencyScope.dev : DependencyScope.main;
    }

    return WpDependency(
      project: v2NormRel(v2Str(json['project'] ?? json['folder'])),
      package: v2Str(json['package'] ?? json['name'] ?? json['dependency']),
      scope: scope,
      reason: v2Str(json['reason'] ?? json['why']),
    );
  }

  /// List of maps, a plain string or a list of strings (package names with an
  /// empty project); empty packages dropped, duplicates (by [key]) merged.
  static List<WpDependency> parseList(dynamic raw) {
    final out = <WpDependency>[];
    final seen = <String>{};

    void add(WpDependency d) {
      if (d.package.isEmpty) return;
      if (!seen.add(d.key.toLowerCase())) return;
      out.add(d);
    }

    if (raw is String) {
      for (final s in v2StringList(raw)) {
        add(WpDependency(package: s));
      }
    } else if (raw is Map) {
      add(WpDependency.fromJson(Map<String, dynamic>.from(raw)));
    } else if (raw is List) {
      for (final item in raw) {
        if (item is Map) {
          add(WpDependency.fromJson(Map<String, dynamic>.from(item)));
        } else if (item != null) {
          add(WpDependency(package: item.toString().trim()));
        }
      }
    }

    return out;
  }

  Map<String, dynamic> toJson() => {
        'project': project,
        'package': package,
        'scope': scope.name,
        'reason': reason,
      };

  WpDependency copyWith({String? project, String? package, DependencyScope? scope, String? reason}) {
    return WpDependency(
      project: project ?? this.project,
      package: package ?? this.package,
      scope: scope ?? this.scope,
      reason: reason ?? this.reason,
    );
  }

  /// `project::package` — identity across contract, executor and manifest diff.
  String get key => '$project::$package';

  bool get isDev => scope == DependencyScope.dev;

  /// `skadedyr_api: postgres (main) — sync upsert` (no dash when no project).
  String get label {
    final sb = StringBuffer();
    if (project.isNotEmpty) sb.write('$project: ');
    sb.write('$package (${scope.name})');
    if (reason.isNotEmpty) sb.write(' — $reason');
    return sb.toString();
  }

  /// `- skadedyr_api: postgres (main) — sync upsert`
  String toPromptLine() => '- $label';
}

/// Micro Shaper v2: the contract of one work package.
///
/// Where the v1 mega call relies on one giant context to keep seams coherent,
/// v2 makes them explicit: what a WP [provides] (public members, files,
/// endpoints), what it [consumes] from other WPs, the [acceptanceCriteria]
/// the verifier checks one by one, the [contextFiles] the executor needs in
/// full beyond the files it edits, the ledger [requirementIds] it claims
/// to satisfy and the [dependencies] (packages per project) the tool turns
/// into blocker tasks. Immutable; lives in the MicroPlan sidecar keyed by
/// [wpIndex].
class WpContract {
  final int wpIndex;
  final List<String> requirementIds;
  final List<String> provides;
  final List<String> consumes;
  final List<String> acceptanceCriteria;
  final List<String> contextFiles;
  final List<WpDependency> dependencies;

  const WpContract({
    required this.wpIndex,
    this.requirementIds = const <String>[],
    this.provides = const <String>[],
    this.consumes = const <String>[],
    this.acceptanceCriteria = const <String>[],
    this.contextFiles = const <String>[],
    this.dependencies = const <WpDependency>[],
  });

  factory WpContract.fromJson(Map<String, dynamic> json, {int? fallbackIndex}) {
    return WpContract(
      wpIndex: v2IntOf(json['wpIndex'] ?? json['index'], fallbackIndex ?? 0),
      requirementIds: _ids(json['requirementIds'] ?? json['requirements']),
      provides: v2StringList(json['provides']),
      consumes: v2StringList(json['consumes']),
      acceptanceCriteria: v2StringList(json['acceptanceCriteria'] ?? json['criteria']),
      contextFiles: v2StringList(json['contextFiles'])
          .map(v2NormRel)
          .where((p) => p.isNotEmpty)
          .toList(growable: false),
      dependencies: List.unmodifiable(WpDependency.parseList(json['dependencies'] ?? json['newDependencies'])),
    );
  }

  /// A verifiable contract for a v1 work package that has none: criteria are
  /// the deliverable plus every bullet / numbered line of the details,
  /// context files are the hub files, provides/consumes/dependencies stay
  /// empty.
  factory WpContract.fromLegacy(WorkPackage wp) {
    final criteria = <String>[];
    final deliverable = wp.deliverable.trim();
    if (deliverable.isNotEmpty) criteria.add(deliverable);
    criteria.addAll(criteriaFromDetails(wp.details));
    return WpContract(
      wpIndex: wp.index,
      acceptanceCriteria: List.unmodifiable(criteria),
      contextFiles: List.unmodifiable(wp.hubFiles.map(v2NormRel).where((p) => p.isNotEmpty)),
    );
  }

  static final RegExp _bulletRe = RegExp(r'^\s*(?:[-*]|\d+[.)])\s+(.+?)\s*$');

  /// Every `- `, `* ` or `1. ` line of a details text, in order.
  static List<String> criteriaFromDetails(String details) {
    final out = <String>[];
    for (final line in details.split('\n')) {
      final m = _bulletRe.firstMatch(line);
      if (m == null) continue;
      final t = (m.group(1) ?? '').trim();
      if (t.isNotEmpty) out.add(t);
    }
    return out;
  }

  static List<String> _ids(dynamic raw) =>
      v2StringList(raw).map((s) => s.toUpperCase()).toList(growable: false);

  Map<String, dynamic> toJson() => {
        'wpIndex': wpIndex,
        'requirementIds': requirementIds,
        'provides': provides,
        'consumes': consumes,
        'acceptanceCriteria': acceptanceCriteria,
        'contextFiles': contextFiles,
        'dependencies': dependencies.map((d) => d.toJson()).toList(growable: false),
      };

  WpContract copyWith({
    int? wpIndex,
    List<String>? requirementIds,
    List<String>? provides,
    List<String>? consumes,
    List<String>? acceptanceCriteria,
    List<String>? contextFiles,
    List<WpDependency>? dependencies,
  }) {
    return WpContract(
      wpIndex: wpIndex ?? this.wpIndex,
      requirementIds: requirementIds ?? this.requirementIds,
      provides: provides ?? this.provides,
      consumes: consumes ?? this.consumes,
      acceptanceCriteria: acceptanceCriteria ?? this.acceptanceCriteria,
      contextFiles: contextFiles ?? this.contextFiles,
      dependencies: dependencies == null ? this.dependencies : List.unmodifiable(dependencies),
    );
  }

  bool get isEmpty =>
      requirementIds.isEmpty &&
      provides.isEmpty &&
      consumes.isEmpty &&
      acceptanceCriteria.isEmpty &&
      contextFiles.isEmpty &&
      dependencies.isEmpty;

  /// Dependencies of one project ('' = anchor / only project).
  List<WpDependency> dependenciesFor(String project) {
    final p = v2NormRel(project).toLowerCase();
    return dependencies.where((d) => d.project.toLowerCase() == p).toList(growable: false);
  }

  /// The prompt block executors and verifiers see.
  String toPromptBlock() {
    final sb = StringBuffer()
      ..writeln('### CONTRACT OF WP $wpIndex ###')
      ..writeln('Requirement ids: ${requirementIds.isEmpty ? '(none)' : requirementIds.join(', ')}');
    _list(sb, 'Provides (public members, files, endpoints this WP must deliver)', provides);
    _list(sb, 'Consumes (from other WPs — use exactly as provided, never re-implement)', consumes);
    _list(sb, 'Acceptance criteria (each one is verified separately)', acceptanceCriteria);
    _list(
      sb,
      'Dependencies (declared for this WP — the tool turns missing ones into blocker tasks; assume them installed, never edit pubspec.yaml or package.json)',
      dependencies.map((d) => d.label).toList(growable: false),
    );
    sb
      ..writeln('Context files: ${contextFiles.isEmpty ? '(none)' : contextFiles.join(', ')}')
      ..writeln('### END CONTRACT ###');
    return sb.toString();
  }

  static void _list(StringBuffer sb, String title, List<String> items) {
    sb.writeln('$title:');
    if (items.isEmpty) {
      sb.writeln('- (none)');
      return;
    }
    for (final i in items) {
      sb.writeln('- $i');
    }
  }
}
