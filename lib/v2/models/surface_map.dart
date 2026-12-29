import 'package:ai_project_shaper/v2/models/v2_json.dart';

/// Micro Shaper v2: the surface map — signatures, doc comments and imports of
/// the scoped files that are NOT attached in full. Generated at call time from
/// the snapshot (see SurfaceExtractor), cached by content hash in the meta
/// store, never written into a repository.
enum SurfaceMemberKind {
  klass,
  enumeration,
  function,
  method,
  getter,
  constant,
  interface,
  typeAlias,
  component,
  export,
  other,
}

extension SurfaceMemberKindX on SurfaceMemberKind {
  /// Wire/prompt label (`class`, `enum`, `type`, `const`, …).
  String get label {
    switch (this) {
      case SurfaceMemberKind.klass:
        return 'class';
      case SurfaceMemberKind.enumeration:
        return 'enum';
      case SurfaceMemberKind.function:
        return 'function';
      case SurfaceMemberKind.method:
        return 'method';
      case SurfaceMemberKind.getter:
        return 'getter';
      case SurfaceMemberKind.constant:
        return 'const';
      case SurfaceMemberKind.interface:
        return 'interface';
      case SurfaceMemberKind.typeAlias:
        return 'type';
      case SurfaceMemberKind.component:
        return 'component';
      case SurfaceMemberKind.export:
        return 'export';
      case SurfaceMemberKind.other:
        return 'other';
    }
  }
}

/// Label or enum name → kind, `other` when unknown.
SurfaceMemberKind surfaceMemberKindOf(dynamic raw) {
  final s = v2Str(raw).toLowerCase();
  for (final k in SurfaceMemberKind.values) {
    if (k.label == s || k.name.toLowerCase() == s) return k;
  }
  return SurfaceMemberKind.other;
}

String _collapse(String s) => s.replaceAll(RegExp(r'\s+'), ' ').trim();

/// One public member of a file: its signature (declaration up to the body)
/// and the doc comment right above it.
class SurfaceMember {
  final SurfaceMemberKind kind;
  final String signature;
  final String doc;

  /// TS/JS: false for module-private top-level members. Dart: always true.
  final bool isExported;

  const SurfaceMember({
    required this.kind,
    required this.signature,
    this.doc = '',
    this.isExported = true,
  });

  factory SurfaceMember.fromJson(Map<String, dynamic> json) => SurfaceMember(
        kind: surfaceMemberKindOf(json['kind']),
        signature: _collapse(v2Str(json['signature'])),
        doc: _collapse(v2Str(json['doc'])),
        isExported: v2Bool(json['isExported'], true),
      );

  Map<String, dynamic> toJson() => {
        'kind': kind.label,
        'signature': signature,
        'doc': doc,
        'isExported': isExported,
      };

  /// One prompt line: `- doc — signature` (doc collapsed and capped), with a
  /// `(not exported)` marker for module-private TS members.
  String toLine({int maxDocChars = 240}) {
    var d = _collapse(doc);
    if (d.length > maxDocChars) d = '${d.substring(0, maxDocChars)}…';
    final marker = isExported ? '' : ' (not exported)';
    if (d.isEmpty) return '- $signature$marker';
    return '- $d — $signature$marker';
  }
}

/// The surface of one file.
class SurfaceEntry {
  /// Effective-root relative path (as delivered by ProjectSnapshotBuilder).
  final String path;

  /// `dart`, `ts` (ts/tsx/js/jsx/mjs), otherwise the extension (`yaml`, `md`, …).
  final String language;

  /// Raw import specifiers (`package:…`, `../x.dart`, `@/lib/api`, `react`).
  final List<String> imports;
  final List<SurfaceMember> members;
  final int lineCount;

  /// `'${content.length}-${content.hashCode}'` — cache key only, not a digest.
  final String contentHash;
  final bool isReadOnly;

  /// File-level preview for non-code files (first non-empty lines).
  final String doc;

  const SurfaceEntry({
    required this.path,
    required this.language,
    this.imports = const <String>[],
    this.members = const <SurfaceMember>[],
    required this.lineCount,
    required this.contentHash,
    this.isReadOnly = false,
    this.doc = '',
  });

  factory SurfaceEntry.fromJson(Map<String, dynamic> json) {
    final rawMembers = json['members'];
    final members = <SurfaceMember>[];
    if (rawMembers is List) {
      for (final m in rawMembers) {
        if (m is Map) members.add(SurfaceMember.fromJson(Map<String, dynamic>.from(m)));
      }
    }
    return SurfaceEntry(
      path: v2NormRel(v2Str(json['path'])),
      language: v2Str(json['language']).isEmpty ? 'other' : v2Str(json['language']),
      imports: v2StringList(json['imports']),
      members: List.unmodifiable(members),
      lineCount: v2IntOf(json['lineCount'], 0),
      contentHash: v2Str(json['contentHash']),
      isReadOnly: v2Bool(json['isReadOnly'], false),
      doc: (json['doc'] ?? '').toString(),
    );
  }

  Map<String, dynamic> toJson() => {
        'path': path,
        'language': language,
        'imports': imports,
        'members': members.map((m) => m.toJson()).toList(growable: false),
        'lineCount': lineCount,
        'contentHash': contentHash,
        'isReadOnly': isReadOnly,
        'doc': doc,
      };

  SurfaceEntry copyWith({
    String? path,
    String? language,
    List<String>? imports,
    List<SurfaceMember>? members,
    int? lineCount,
    String? contentHash,
    bool? isReadOnly,
    String? doc,
  }) {
    return SurfaceEntry(
      path: path ?? this.path,
      language: language ?? this.language,
      imports: imports ?? this.imports,
      members: members ?? this.members,
      lineCount: lineCount ?? this.lineCount,
      contentHash: contentHash ?? this.contentHash,
      isReadOnly: isReadOnly ?? this.isReadOnly,
      doc: doc ?? this.doc,
    );
  }
}

/// All surface entries of a snapshot plus the prompt renderer.
class SurfaceMap {
  static const String header =
      '### SURFACE MAP — signatures, doc comments and imports of scoped files that are NOT attached in full (use exact paths; ask nothing about them, they exist as shown) ###';
  static const String footer = '### END SURFACE MAP ###';

  final List<SurfaceEntry> entries;

  const SurfaceMap(this.entries);

  const SurfaceMap.empty() : entries = const <SurfaceEntry>[];

  factory SurfaceMap.fromJson(Map<String, dynamic> json) {
    final raw = json['entries'];
    final out = <SurfaceEntry>[];
    if (raw is List) {
      for (final e in raw) {
        if (e is Map) out.add(SurfaceEntry.fromJson(Map<String, dynamic>.from(e)));
      }
    } else if (raw is Map) {
      for (final e in raw.values) {
        if (e is Map) out.add(SurfaceEntry.fromJson(Map<String, dynamic>.from(e)));
      }
    }
    return SurfaceMap(List.unmodifiable(out));
  }

  Map<String, dynamic> toJson() => {
        'entries': entries.map((e) => e.toJson()).toList(growable: false),
      };

  Set<String> get paths => entries.map((e) => v2NormRel(e.path)).toSet();

  SurfaceEntry? entryFor(String path) {
    final p = v2NormRel(path);
    for (final e in entries) {
      if (v2NormRel(e.path) == p) return e;
    }
    return null;
  }

  /// The prompt section. Files in [excludePaths] (attached in full) are left
  /// out; empty string when nothing remains.
  String render({Set<String> excludePaths = const <String>{}, int maxMembersPerFile = 40}) {
    final excluded = excludePaths.map(v2NormRel).toSet();
    final visible = entries.where((e) => !excluded.contains(v2NormRel(e.path))).toList()
      ..sort((a, b) => a.path.compareTo(b.path));
    if (visible.isEmpty) return '';

    final sb = StringBuffer()
      ..writeln(header)
      ..writeln();

    for (final e in visible) {
      sb.writeln('## ${e.path} (${e.lineCount} lines${e.isReadOnly ? ', RO' : ''})');
      if (e.imports.isNotEmpty) sb.writeln('imports: ${e.imports.join(', ')}');
      if (e.doc.trim().isNotEmpty) sb.writeln('preview: ${_collapse(e.doc)}');
      final shown = maxMembersPerFile < 0 ? e.members : e.members.take(maxMembersPerFile);
      for (final m in shown) {
        sb.writeln(m.toLine());
      }
      final more = maxMembersPerFile < 0 ? 0 : e.members.length - maxMembersPerFile;
      if (more > 0) sb.writeln('- … $more more member(s)');
      sb.writeln();
    }

    sb.writeln(footer);
    return sb.toString();
  }

  /// chars ~/ 4 of the rendered section.
  int estimateTokens({Set<String> excludePaths = const <String>{}, int maxMembersPerFile = 40}) =>
      estimateTokensOf(render(excludePaths: excludePaths, maxMembersPerFile: maxMembersPerFile));

  static int estimateTokensOf(String text) => text.length ~/ 4;
}
