// import 'dart:io';

// class CodeResult {
//   final String code;
//   final String reprompt;

//   CodeResult({
//     required this.code,
//     required this.reprompt,
//   });

//   factory CodeResult.fromJson(Map<String, dynamic> json) {
//     print(json['code']);
//     print(json['reprompt']);
//     return CodeResult(
//       code: json['code'] as String,
//       reprompt: json['reprompt'] as String,
//     );
//   }

//   Map<String, dynamic> toJson() => {
//         'code': code,
//         'reprompt': reprompt,
//       };
// }

// class CodeRefactoringResult {
//   final String code;
//   final List<String> classes; // each entry = file contents
//   final List<String> fileNames; // each entry = corresponding file name

//   CodeRefactoringResult({
//     required this.code,
//     required this.classes,
//     required this.fileNames,
//   });

//   factory CodeRefactoringResult.fromJson(Map<String, dynamic> json) {
//     return CodeRefactoringResult(
//       code: json['code'] as String,
//       classes: (json['classes'] as List?)?.map((e) => e.toString()).toList() ?? const [],
//       fileNames: (json['fileNames'] as List?)?.map((e) => e.toString()).toList() ?? const [],
//     );
//   }

//   Map<String, dynamic> toJson() => {
//         'code': code,
//         'classes': classes,
//         'fileNames': fileNames,
//       };

//   /// Saves each `classes[i]` to a `.dart` file named by `fileNames[i]` in a
//   /// timestamped folder under:
//   /// /Users/frankohlhof/Development/internal/ai_project_shaper/lib/ai_output/
//   ///
//   /// Folder timestamp format: yyyyMMddHHmm (MM = month, mm = minutes).
//   /// Returns the absolute output directory path.
//   Future<String> saveToDisk() async {
//     if (classes.length != fileNames.length) {
//       throw StateError('classes and fileNames length mismatch: '
//           '${classes.length} vs ${fileNames.length}');
//     }

//     final baseDir = Directory(
//       '/Users/frankohlhof/Development/internal/ai_project_shaper/lib/ai_output',
//     );

//     final ts = _timestampYYYYMMddHHmm(DateTime.now());
//     final outDir = Directory('${baseDir.path}/$ts');
//     await outDir.create(recursive: true);

//     for (var i = 0; i < classes.length; i++) {
//       final rawName = fileNames[i].trim();
//       final fileName = rawName.toLowerCase().endsWith('.dart') ? rawName : '$rawName.dart';
//       final file = File('${outDir.path}/$fileName');
//       await file.writeAsString(classes[i]);
//       print('saved: ${file.path}');
//     }

//     final updatedInputFile = File('${outDir.path}/original_updated.dart');
//     await updatedInputFile.writeAsString(code);

//     print('output dir: ${outDir.path}');
//     return outDir.path;
//   }

//   static String _two(int n) => n.toString().padLeft(2, '0');

//   static String _timestampYYYYMMddHHmm(DateTime dt) => '${dt.year.toString().padLeft(4, '0')}'
//       '${_two(dt.month)}'
//       '${_two(dt.day)}'
//       '${_two(dt.hour)}'
//       '${_two(dt.minute)}';
// }
