class ProjectFile {
  final String filePath;
  final String content;

  const ProjectFile({required this.filePath, required this.content});
}

class ProjectSnapshotContext {
  final String? coreSnapshot;
  final List<ProjectFile>? coreFiles;
  final String? testsSnapshot;
  final String? assetsSnapshot;
  final String? note;

  const ProjectSnapshotContext({
    this.coreSnapshot,
    this.coreFiles,
    this.testsSnapshot,
    this.assetsSnapshot,
    this.note,
  });

  bool get hasSnapshotContent {
    return (coreSnapshot ?? '').trim().isNotEmpty ||
        (testsSnapshot ?? '').trim().isNotEmpty ||
        (assetsSnapshot ?? '').trim().isNotEmpty ||
        (coreFiles != null && coreFiles!.isNotEmpty);
  }

  bool get hasNote => (note ?? '').trim().isNotEmpty;

  String toPromptText() {
    final sb = StringBuffer();
    if (hasNote) {
      sb.writeln('Project snapshot note: ${note!.trim()}');
    }

    final coreText = _coreSnapshotText();
    if (coreText.isNotEmpty) {
      sb.writeln('## PROJECT SNAPSHOT');
      sb.writeln(coreText);
    }
    if ((testsSnapshot ?? '').trim().isNotEmpty) {
      sb.writeln('## TESTS SNAPSHOT');
      sb.writeln(testsSnapshot!.trim());
    }
    if ((assetsSnapshot ?? '').trim().isNotEmpty) {
      sb.writeln('## ASSETS LIST');
      sb.writeln(assetsSnapshot!.trim());
    }
    return sb.toString().trim();
  }

  String _coreSnapshotText() {
    final snapshot = (coreSnapshot ?? '').trim();
    if (snapshot.isNotEmpty) return snapshot;

    if (coreFiles == null || coreFiles!.isEmpty) return '';
    final buffer = StringBuffer();
    for (final file in coreFiles!) {
      buffer.writeln('//beginning of new file. file name: ${file.filePath}');
      buffer.writeln();
      buffer.writeln(file.content);
      buffer.writeln();
    }
    return buffer.toString().trim();
  }
}
