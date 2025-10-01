import 'persistable_result.dart';
import 'persistant_file_helper.dart';

class CodeResult extends PersistableResult {
  final String code;
  final String reprompt;

  CodeResult({
    required this.code,
    required this.reprompt,
  });

  factory CodeResult.fromJson(Map<String, dynamic> json) {
    return CodeResult(
      code: json['code'] as String,
      reprompt: json['reprompt'] as String,
    );
  }

  Map<String, dynamic> toJson() => {
        'code': code,
        'reprompt': reprompt,
      };

  // Convenience forwarder; base class already implements the logic.
  @override
  Future<String> saveToDisk({String? basePath}) => super.saveToDisk(basePath: basePath);

  @override
  Map<String, String> filesToPersist() {
    return {
      // Always write code and reprompt with fixed names as requested
      'code.dart': code,
      'reprompt.txt': reprompt,
    };
  }
}

class CodeRefactoringResult extends PersistableResult {
  final String code;
  final List<String> classes; // each entry = file contents
  final List<String> fileNames; // each entry = corresponding file name

  CodeRefactoringResult({
    required this.code,
    required this.classes,
    required this.fileNames,
  });

  factory CodeRefactoringResult.fromJson(Map<String, dynamic> json) {
    return CodeRefactoringResult(
      code: json['code'] as String,
      classes: (json['classes'] as List?)?.map((e) => e.toString()).toList() ?? const [],
      fileNames: (json['fileNames'] as List?)?.map((e) => e.toString()).toList() ?? const [],
    );
  }

  Map<String, dynamic> toJson() => {
        'code': code,
        'classes': classes,
        'fileNames': fileNames,
      };

  // Convenience forwarder; base class already implements the logic.
  @override
  Future<String> saveToDisk({String? basePath}) => super.saveToDisk(basePath: basePath);

  @override
  Map<String, String> filesToPersist() {
    if (classes.length != fileNames.length) {
      throw StateError(
        'classes and fileNames length mismatch: ${classes.length} vs ${fileNames.length}',
      );
    }

    final Map<String, String> files = {};

    // Always include the updated initial file as code.dart
    files['code.dart'] = code;

    // Write each extra class file, ensuring a .dart extension and sanitizing names
    for (var i = 0; i < classes.length; i++) {
      final rawName = fileNames[i].trim();
      final sanitized = PersistantFileHelper.sanitizeFileName(rawName);
      final fileName = PersistantFileHelper.ensureDartExtension(sanitized);
      files[fileName] = classes[i];
    }

    return files;
  }
}
