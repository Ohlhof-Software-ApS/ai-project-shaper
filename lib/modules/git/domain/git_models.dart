class GitCommit {
  final String hash;
  final String shortHash;
  final String author;
  final String date;
  final String subject;
  final List<String> parentHashes;

  const GitCommit({
    required this.hash,
    required this.shortHash,
    required this.author,
    required this.date,
    required this.subject,
    required this.parentHashes,
  });
}

class GitBranch {
  final String name;
  final bool isCurrent;
  final bool isRemote;

  const GitBranch({
    required this.name,
    required this.isCurrent,
    required this.isRemote,
  });
}

class GitFileDiff {
  final String filePath;
  final String status; // 'A', 'M', 'D', etc.
  final String? diffContent;

  const GitFileDiff({
    required this.filePath,
    required this.status,
    this.diffContent,
  });
}
