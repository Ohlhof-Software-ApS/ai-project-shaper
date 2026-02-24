class ProjectSnapshotContext {
  final String? coreSnapshot;
  final String? testsSnapshot;
  final String? assetsSnapshot;
  final String? note;

  const ProjectSnapshotContext({
    this.coreSnapshot,
    this.testsSnapshot,
    this.assetsSnapshot,
    this.note,
  });

  bool get hasSnapshotContent {
    return (coreSnapshot ?? '').trim().isNotEmpty ||
        (testsSnapshot ?? '').trim().isNotEmpty ||
        (assetsSnapshot ?? '').trim().isNotEmpty;
  }

  bool get hasNote => (note ?? '').trim().isNotEmpty;

  String toPromptText() {
    final sb = StringBuffer();
    if (hasNote) {
      sb.writeln('Project snapshot note: ${note!.trim()}');
    }
    if ((coreSnapshot ?? '').trim().isNotEmpty) {
      sb.writeln('## PROJECT SNAPSHOT');
      sb.writeln(coreSnapshot!.trim());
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
}
//TODO Define `class ProjectFile { final String filePath; final String content; ProjectFile({required this.filePath, required this.content}); }`. Update `ProjectSnapshotContext` to include `final List<ProjectFile>? coreFiles;` in its fields and constructor. Update `toPromptText()` to concatenate the contents of `coreFiles` (if present and `coreSnapshot` is null) with file path headers to maintain backward compatibility.
