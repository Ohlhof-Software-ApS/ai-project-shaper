import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:ai_project_shaper/constants.dart';

class ScreenshotMover {
  static void moveBackIfScreenshot(String filePath) {
    try {
      final file = File(filePath);
      final screenshotFolder = Directory(kScreenshotFolderPath).absolute.path.replaceAll('\\', '/');
      final normalizedPath = file.absolute.path.replaceAll('\\', '/');

      if (normalizedPath.startsWith(screenshotFolder) && normalizedPath.contains('/old_')) {
        final name = normalizedPath.split('/').last;
        final newPath = '$kScreenshotFolderPath/$name';
        file.renameSync(newPath);
      }
    } catch (e) {
      print('Error moving back screenshot: $e');
    }
  }
}

class LatestScreenshotButton extends StatefulWidget {
  final ValueChanged<String> onImagePicked;
  const LatestScreenshotButton({super.key, required this.onImagePicked});

  @override
  State<LatestScreenshotButton> createState() => _LatestScreenshotButtonState();
}

class _LatestScreenshotButtonState extends State<LatestScreenshotButton> {
  Timer? _timer;
  File? _latestScreenshot;

  @override
  void initState() {
    super.initState();
    _scanForLatest();
    _timer = Timer.periodic(const Duration(seconds: 2), (_) => _scanForLatest());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _scanForLatest() {
    try {
      final dir = Directory(kScreenshotFolderPath);
      if (!dir.existsSync()) return;

      File? newestFile;
      DateTime? newestTime;

      for (final entity in dir.listSync(followLinks: false)) {
        if (entity is File) {
          final name = entity.path.toLowerCase();
          if (name.endsWith('.png') || name.endsWith('.jpg') || name.endsWith('.jpeg') || name.endsWith('.webp')) {
            final stat = entity.statSync();
            if (newestTime == null || stat.modified.isAfter(newestTime)) {
              newestTime = stat.modified;
              newestFile = entity as File;
            }
          }
        }
      }

      if (_latestScreenshot?.path != newestFile?.path) {
        setState(() {
          _latestScreenshot = newestFile;
        });
      }
    } catch (e) {
      // Ignore errors
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_latestScreenshot == null) {
      return const SizedBox.shrink();
    }

    return Tooltip(
      message: 'Quick add latest screenshot',
      child: InkWell(
        onTap: () {
          try {
            final months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
            final monthStr = months[DateTime.now().month - 1];
            final oldDir = Directory('$kScreenshotFolderPath/old_$monthStr');
            if (!oldDir.existsSync()) {
              oldDir.createSync(recursive: true);
            }
            final name = _latestScreenshot!.path.split(Platform.pathSeparator).last;
            final newPath = '${oldDir.path}/$name';
            final movedFile = _latestScreenshot!.renameSync(newPath);
            widget.onImagePicked(movedFile.path);
            _scanForLatest();
          } catch (e) {
            print('Error moving screenshot: $e');
          }
        },
        child: Container(
          margin: const EdgeInsets.only(right: 8),
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(4),
            border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
            image: DecorationImage(
              image: FileImage(_latestScreenshot!),
              fit: BoxFit.cover,
            ),
          ),
          child: const Align(
            alignment: Alignment.bottomRight,
            child: Icon(Icons.add_circle, size: 14, color: Colors.white),
          ),
        ),
      ),
    );
  }
}
