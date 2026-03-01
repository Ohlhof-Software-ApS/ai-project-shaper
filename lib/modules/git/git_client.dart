import 'dart:io';

class GitResult {
  final int exitCode;
  final String stdout;
  final String stderr;

  const GitResult({
    required this.exitCode,
    required this.stdout,
    required this.stderr,
  });

  bool get isSuccess => exitCode == 0;
}

class GitClient {
  /// Optional: let the user choose a custom git binary (e.g. /opt/homebrew/bin/git)
  final String gitExecutable;

  const GitClient({this.gitExecutable = 'git'});

  Future<GitResult> run(
    List<String> args, {
    required String workingDirectory,
    Map<String, String>? environment,
  }) async {
    final result = await Process.run(
      gitExecutable,
      args,
      workingDirectory: workingDirectory,
      environment: environment,
    );

    return GitResult(
      exitCode: result.exitCode,
      stdout: (result.stdout ?? '').toString(),
      stderr: (result.stderr ?? '').toString(),
    );
  }
}
