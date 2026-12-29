import 'package:ai_project_shaper/modules/code_assistant_page/models/project_file.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/work_plan.dart';
import 'package:ai_project_shaper/v2/context/import_resolver.dart';
import 'package:ai_project_shaper/v2/models/surface_map.dart';
import 'package:ai_project_shaper/v2/models/v2_json.dart';
import 'package:ai_project_shaper/v2/models/wp_contract.dart';

/// How much of the snapshot a v2 stage call sees.
///
/// - `full`: every scoped file attached (v1 behaviour; review mapper per project)
/// - `selected`: the WP's files + hub files + contract context + import
///   closure in full, everything else as surface map
/// - `surface`: no files, surface map of all (spec/plan craft)
/// - `none`: nothing (review reducer)
enum ContextMode { full, selected, surface, none }

/// Name → mode, `selected` when unknown.
ContextMode contextModeOf(dynamic raw) => v2EnumByName(ContextMode.values, raw, ContextMode.selected);

/// The deterministic result of a context selection — what gets attached in
/// full, the surface section for the rest, and a preflight explanation.
class ContextSelection {
  final ContextMode mode;
  final List<ProjectFile> fullFiles;
  final String surfaceSection;
  final int budgetTokens;

  /// Full files + surface section, chars ~/ 4.
  final int estimatedTokens;

  /// Paths that would have been attached in full but did not fit the budget.
  final List<String> dropped;

  /// Human-readable preflight text (mode, counts, tokens, dropped list).
  final String explanation;

  const ContextSelection({
    required this.mode,
    required this.fullFiles,
    required this.surfaceSection,
    required this.budgetTokens,
    required this.estimatedTokens,
    required this.dropped,
    required this.explanation,
  });

  List<String> get fullPaths => fullFiles.map((f) => v2NormRel(f.filePath)).toList(growable: false);

  bool get hasSurface => surfaceSection.trim().isNotEmpty;

  /// The surface section as context sections list (empty when none).
  List<String> get contextSections => hasSurface ? <String>[surfaceSection] : const <String>[];

  /// Files to hand to `executeStructured`, null when none (provider payloads
  /// treat null and empty the same, null reads cleaner in logs).
  List<ProjectFile>? get projectFilesOrNull => fullFiles.isEmpty ? null : fullFiles;
}

/// Micro Shaper v2: deterministic context selection — no AI, no randomness,
/// same input → same selection.
class ContextSelector {
  ContextSelector._();

  static const int kDefaultBudgetTokens = 150000;

  /// Rough cost of one attached file (content + path + attachment wrapper).
  static int estimateFileTokens(ProjectFile f) => (f.content.length + f.filePath.length + 120) ~/ 4;

  static ContextSelection select({
    required List<ProjectFile> snapshot,
    required SurfaceMap map,
    required ContextMode mode,
    WorkPackage? wp,
    WpContract? contract,
    List<String> extraFullPaths = const <String>[],
    int budgetTokens = kDefaultBudgetTokens,
  }) {
    switch (mode) {
      case ContextMode.full:
        return _full(snapshot, budgetTokens, label: 'full — every scoped file attached');
      case ContextMode.surface:
        final surface = map.render();
        final tokens = SurfaceMap.estimateTokensOf(surface);
        return ContextSelection(
          mode: mode,
          fullFiles: const <ProjectFile>[],
          surfaceSection: surface,
          budgetTokens: budgetTokens,
          estimatedTokens: tokens,
          dropped: const <String>[],
          explanation: 'Context preflight — mode: surface · budget ${_k(budgetTokens)} tokens\n'
              '- full files: 0\n'
              '- surface map: ${map.entries.length} file(s) (~${_k(tokens)} tokens)\n'
              '- total ≈ ${_k(tokens)} tokens',
        );
      case ContextMode.none:
        return ContextSelection(
          mode: mode,
          fullFiles: const <ProjectFile>[],
          surfaceSection: '',
          budgetTokens: budgetTokens,
          estimatedTokens: 0,
          dropped: const <String>[],
          explanation: 'Context preflight — mode: none · no files, no surface map',
        );
      case ContextMode.selected:
        return _selected(
          snapshot: snapshot,
          map: map,
          wp: wp,
          contract: contract,
          extraFullPaths: extraFullPaths,
          budgetTokens: budgetTokens,
        );
    }
  }

  /// [paths] + import closure depth 1 in full (verify stage).
  static ContextSelection forFiles(
    List<ProjectFile> snapshot,
    SurfaceMap map,
    Iterable<String> paths, {
    int budgetTokens = kDefaultBudgetTokens,
  }) {
    return _selected(
      snapshot: snapshot,
      map: map,
      wp: null,
      contract: null,
      extraFullPaths: paths.toList(growable: false),
      budgetTokens: budgetTokens,
    );
  }

  /// All files whose path starts with `projectPrefix/` in full (review
  /// mapper); an empty prefix (non-workspace mode) means all files. Never
  /// drops — the mapper is full-per-project by definition.
  static ContextSelection forProject(
    List<ProjectFile> snapshot,
    SurfaceMap map,
    String projectPrefix, {
    int budgetTokens = kDefaultBudgetTokens,
  }) {
    final prefix = v2NormRel(projectPrefix);
    final files = snapshot.where((f) {
      if (prefix.isEmpty) return true;
      final p = v2NormRel(f.filePath);
      return p == prefix || p.startsWith('$prefix/');
    }).toList()
      ..sort((a, b) => v2NormRel(a.filePath).compareTo(v2NormRel(b.filePath)));

    final fullTokens = files.fold<int>(0, (s, f) => s + estimateFileTokens(f));
    final surface = map.render(excludePaths: files.map((f) => v2NormRel(f.filePath)).toSet());
    final surfaceTokens = SurfaceMap.estimateTokensOf(surface);
    final total = fullTokens + surfaceTokens;

    final sb = StringBuffer()
      ..writeln('Context preflight — mode: full per project "${prefix.isEmpty ? '(all)' : prefix}" · budget ${_k(budgetTokens)} tokens')
      ..writeln('- full files: ${files.length} (~${_k(fullTokens)} tokens)')
      ..writeln('- surface map: ${map.entries.length - files.length < 0 ? 0 : map.entries.length - files.length} other file(s) (~${_k(surfaceTokens)} tokens)');
    if (total > budgetTokens) sb.writeln('- WARNING: total exceeds the budget; the project is larger than one call comfortably holds');
    sb.write('- total ≈ ${_k(total)} tokens');

    return ContextSelection(
      mode: ContextMode.full,
      fullFiles: List.unmodifiable(files),
      surfaceSection: surface,
      budgetTokens: budgetTokens,
      estimatedTokens: total,
      dropped: const <String>[],
      explanation: sb.toString(),
    );
  }

  // ---------------------------------------------------------------------
  // Internals
  // ---------------------------------------------------------------------

  static ContextSelection _full(List<ProjectFile> snapshot, int budgetTokens, {required String label}) {
    final files = List<ProjectFile>.from(snapshot)
      ..sort((a, b) => v2NormRel(a.filePath).compareTo(v2NormRel(b.filePath)));
    final tokens = files.fold<int>(0, (s, f) => s + estimateFileTokens(f));
    final sb = StringBuffer()
      ..writeln('Context preflight — mode: $label · budget ${_k(budgetTokens)} tokens')
      ..writeln('- full files: ${files.length} (~${_k(tokens)} tokens)')
      ..writeln('- surface map: none');
    if (tokens > budgetTokens) sb.writeln('- WARNING: total exceeds the budget');
    sb.write('- total ≈ ${_k(tokens)} tokens');
    return ContextSelection(
      mode: ContextMode.full,
      fullFiles: List.unmodifiable(files),
      surfaceSection: '',
      budgetTokens: budgetTokens,
      estimatedTokens: tokens,
      dropped: const <String>[],
      explanation: sb.toString(),
    );
  }

  static ContextSelection _selected({
    required List<ProjectFile> snapshot,
    required SurfaceMap map,
    required WorkPackage? wp,
    required WpContract? contract,
    required List<String> extraFullPaths,
    required int budgetTokens,
  }) {
    final byPath = <String, ProjectFile>{for (final f in snapshot) v2NormRel(f.filePath): f};

    final chosen = <String>[];
    final chosenSet = <String>{};
    final groupOf = <String, String>{};
    final newFiles = <String>[];

    void take(Iterable<String> raw, String group, {bool collectMissing = false}) {
      for (final r in raw) {
        final p = v2NormRel(r);
        if (p.isEmpty || chosenSet.contains(p)) continue;
        if (!byPath.containsKey(p)) {
          if (collectMissing && !newFiles.contains(p)) newFiles.add(p);
          continue;
        }
        chosenSet.add(p);
        chosen.add(p);
        groupOf[p] = group;
      }
    }

    take(<String>[...?wp?.files, ...extraFullPaths], 'edited', collectMissing: true);
    take(wp?.hubFiles ?? const <String>[], 'hub');
    take(contract?.contextFiles ?? const <String>[], 'contract');

    final resolver = ImportResolver(snapshot, map: map);
    final closure = resolver.closure(List<String>.from(chosen), depth: 1).toList()..sort();
    take(closure, 'closure');

    final full = <ProjectFile>[];
    final dropped = <String>[];
    final counts = <String, int>{};
    var used = 0;
    var oversized = false;

    for (final p in chosen) {
      final f = byPath[p]!;
      final t = estimateFileTokens(f);
      final g = groupOf[p]!;
      final fits = used + t <= budgetTokens;
      // Files the WP edits are always attached — without them execution is
      // impossible; the budget trims hub/contract/closure files instead.
      if (g == 'edited' || fits) {
        if (!fits) oversized = true;
        full.add(f);
        used += t;
        counts[g] = (counts[g] ?? 0) + 1;
      } else {
        dropped.add('$p (~${_k(t)} tokens)');
      }
    }

    final surface = map.render(excludePaths: full.map((f) => v2NormRel(f.filePath)).toSet());
    final surfaceTokens = SurfaceMap.estimateTokensOf(surface);
    final surfaceCount = map.entries.where((e) => !chosenSet.contains(v2NormRel(e.path)) || dropped.any((d) => d.startsWith('${v2NormRel(e.path)} ('))).length;
    final total = used + surfaceTokens;

    final sb = StringBuffer()
      ..writeln('Context preflight — mode: selected${wp == null ? '' : ' · WP ${wp.index}'} · budget ${_k(budgetTokens)} tokens')
      ..writeln('- full files: ${full.length} (~${_k(used)} tokens): '
          '(a) ${counts['edited'] ?? 0} edited, (b) ${counts['hub'] ?? 0} hub, '
          '(c) ${counts['contract'] ?? 0} contract context, (d) ${counts['closure'] ?? 0} import closure')
      ..writeln('- surface map: $surfaceCount file(s) (~${_k(surfaceTokens)} tokens)');
    if (dropped.isNotEmpty) sb.writeln('- dropped (over budget, surface only): ${dropped.join(', ')}');
    if (newFiles.isNotEmpty) sb.writeln('- new files (not in snapshot yet): ${newFiles.join(', ')}');
    if (oversized) sb.writeln('- WARNING: the edited files alone exceed the budget — attached anyway');
    sb.write('- total ≈ ${_k(total)} tokens');

    return ContextSelection(
      mode: ContextMode.selected,
      fullFiles: List.unmodifiable(full),
      surfaceSection: surface,
      budgetTokens: budgetTokens,
      estimatedTokens: total,
      dropped: List.unmodifiable(dropped),
      explanation: sb.toString(),
    );
  }

  static String _k(int n) => n >= 1000 ? '${(n / 1000).toStringAsFixed(1)}k' : '$n';
}
