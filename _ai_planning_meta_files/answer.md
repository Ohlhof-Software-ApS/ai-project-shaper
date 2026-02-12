# Taking Screenshots in Flutter Integration Tests

When running automated tests on iOS (Simulator or Real Device), the file system behavior differs significantly from Android or Desktop due to iOS sandboxing. 

Here is how to handle screenshots, where they go, and how to automate the organization.

## 1. How to take Screenshots (Options)

### Option A: The Modern Standard (`integration_test`)
This is the official Google-recommended package. It is built into the Flutter SDK.

**In your test file (`integration_test/app_test.dart`):**
```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('verify login page', (WidgetTester tester) async {
    await tester.pumpWidget(MyApp());

    // Take the screenshot
    // On Android, this might need convertFlutterSurfaceToImage(), 
    // but usually not required on iOS.
    await binding.takeScreenshot('login_screen');
  });
}
```

### Option B: Golden Tests (`matchesGoldenFile`)
This is technically a screenshot comparison tool. It captures the render object and compares it to a baseline.
```dart
await expectLater(find.byType(MyApp), matchesGoldenFile('goldens/login_screen.png'));
```
*Note: This is strictly for regression testing, not generally for capturing generic screenshots for marketing or logging.* 

---

## 2. Where do they land?

This is the tricky part with iOS. 

1.  **On the Device (Simulator & Real):** The screenshots are captured into the device's volatile memory or the app's sandboxed `Documents` directory. You **cannot** simply browse to a folder on your Mac to find them immediately.
2.  **To get them to your Mac:** You must use a **Driver Entrypoint** on your host machine to listen for the screenshot bytes sent from the device and write them to your computer's disk.

### Required Setup to save files to the Host (Mac)

Create a file named `test_driver/integration_test.dart`. This runs on your computer, not the phone.

```dart
import 'dart:io';
import 'package:integration_test/integration_test_driver_extended.dart';

Future<void> main() async {
  try {
    await integrationDriver(
      onScreenshot: (String name, List<int> imageBytes, [Map<String, Object?>? args]) async {
        // Define where you want the screenshots to land on your Mac
        final Directory screenshotDir = Directory('screenshots');
        if (!await screenshotDir.exists()) {
          await screenshotDir.create(recursive: true);
        }
        
        final File image = File('${screenshotDir.path}/$name.png');
        await image.writeAsBytes(imageBytes);
        // Return true to indicate success
        return true;
      },
    );
  } catch (e) {
    print('Error occurred during screenshot extraction: $e');
  }
}
```

**To run the test:**
```bash
flutter drive \
  --driver=test_driver/integration_test.dart \
  --target=integration_test/app_test.dart \
  -d <device_id>
```

With this setup, the screenshots land in the `screenshots/` folder **on your Mac**, regardless of whether you used a Simulator or a Real iPhone.

---

## 3. Automated Dart Script to Move/Copy Screenshots

If you have a workflow where screenshots are dumped into a staging folder (like the `screenshots` folder created above) and you want a script to constantly watch that folder and move them to a final destination (e.g., a specific report folder), here is a script.

**File: `tool/screenshot_watcher.dart`**

```dart
import 'dart:io';
import 'dart:async';

// Configuration
const String sourcePath = './screenshots';
const String destinationPath = './final_report/images';

void main() async {
  final sourceDir = Directory(sourcePath);
  final destDir = Directory(destinationPath);

  // Ensure directories exist
  if (!await sourceDir.exists()) await sourceDir.create(recursive: true);
  if (!await destDir.exists()) await destDir.create(recursive: true);

  print('👀 Watching $sourcePath for new .png files...');
  print('🚚 Moving files to $destinationPath');

  // Watch for changes in the directory
  sourceDir.watch(events: FileSystemEvent.create).listen((event) async {
    if (event is FileSystemCreateEvent && event.path.endsWith('.png')) {
      await _moveFile(event.path, destDir);
    }
  });

  // Optional: Run a periodic poller in case the OS watcher misses an event
  // (iOS file systems can sometimes be finicky with watchers)
  Timer.periodic(Duration(seconds: 2), (_) async {
    await for (final entity in sourceDir.list()) {
      if (entity is File && entity.path.endsWith('.png')) {
        await _moveFile(entity.path, destDir);
      }
    }
  });
}

Future<void> _moveFile(String filePath, Directory destDir) async {
  try {
    final file = File(filePath);
    // Check if file still exists (it might have been moved by the watcher already)
    if (!await file.exists()) return;

    final fileName = file.uri.pathSegments.last;
    final newPath = '${destDir.path}/$fileName';

    // Copy and Delete (Move)
    await file.copy(newPath);
    await file.delete();
    
    print('✅ Moved: $fileName');
  } catch (e) {
    // Sometimes the file is locked while being written to. Ignore and retry next tick.
    print('⚠️  File busy, retrying later: $filePath');
  }
}
```

Run this in a separate terminal window:
```bash
dart run tool/screenshot_watcher.dart
```

---

## 4. Requirements for Real iOS Devices (iPhone/iPad)

To make `binding.takeScreenshot` work on a real device and successfully extract the file via the driver, you need the following:

1.  **Apple Developer Account:** You must have a valid team selected in Xcode.
2.  **Provisioning Profile:** Open `ios/Runner.xcworkspace` in Xcode. Go to **Signing & Capabilities** and ensure the app is signed successfully for the target physical device.
3.  **Trust the App:** On the first install, you may need to go to **Settings > General > VPN & Device Management** on the iPhone and "Trust" your developer certificate.
4.  **Unlock the Device:** Integration tests often fail to launch or take screenshots if the device screen is locked or asleep. 
5.  **Flags:** When running `flutter drive`, ensure you pass `-d <your_iphone_device_id>`.

**Note on `libimobiledevice`:**
If you were NOT using the `integration_test` driver approach and wanted to take screenshots from the *outside* (OS level, including status bars), you would need to install `libimobiledevice` (`brew install libimobiledevice`) and run `idevicescreenshot`. However, for the approach described above (internal Flutter screenshot), no extra tools are needed besides the Flutter SDK and Xcode.